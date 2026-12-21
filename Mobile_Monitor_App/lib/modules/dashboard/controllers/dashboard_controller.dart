import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show ThemeMode;
import 'package:get/get.dart';
import '../../../app/data/models/alert_log_model.dart';
import '../../../app/data/models/telemetry_model.dart';
import '../../../app/services/fcm_service.dart';
import '../../../app/services/signalr_service.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/services/app_settings_storage.dart';
import '../../../core/services/browser_alert_manager.dart';
import '../../../core/services/browser_bridge.dart';
import '../../../services/alert_log_processor.dart';
import '../../../services/freshness_and_escalation.dart';
import '../../../services/rate_of_rise_calculator.dart';

enum MetricType { all, temp, gas, smoke, co }

enum AiSensitivityMode { high, standard, cooking }

enum DashboardNavTab { overview, snapshots, settings }

class DashboardEventItem {
  final String id;
  final DateTime timestamp;
  final String title;
  final String source;
  final int level;
  final bool hasSnapshot;
  final String? snapshotId;
  final String? snapshotUrl;
  final Uint8List? snapshotBytes;

  const DashboardEventItem({
    required this.id,
    required this.timestamp,
    required this.title,
    required this.source,
    required this.level,
    this.hasSnapshot = false,
    this.snapshotId,
    this.snapshotUrl,
    this.snapshotBytes,
  });

  /// Quy tắc Figma: Ẩn/chặn nút "Xem ảnh" trên T0 nếu không có ảnh chụp thật.
  bool get canViewSnapshot {
    if (level == 0) {
      return (snapshotBytes != null && snapshotBytes!.isNotEmpty) ||
          (snapshotUrl != null && snapshotUrl!.isNotEmpty);
    }
    return hasSnapshot ||
        (snapshotBytes != null && snapshotBytes!.isNotEmpty) ||
        (snapshotUrl != null && snapshotUrl!.isNotEmpty);
  }
}

class SnapshotItem {
  final String id;
  final DateTime timestamp;
  final String source;
  final int level;
  final String note;
  final String? snapshotUrl;
  final Uint8List? snapshotBytes;

  const SnapshotItem({
    required this.id,
    required this.timestamp,
    required this.source,
    required this.level,
    required this.note,
    this.snapshotUrl,
    this.snapshotBytes,
  });

  bool get hasImage =>
      (snapshotBytes != null && snapshotBytes!.isNotEmpty) ||
      (snapshotUrl != null && snapshotUrl!.isNotEmpty);
}

/// Bản ghi sự cố (T2 / T3 / T4) được ghim trực tiếp lên Biểu đồ tổng hợp để soi lại.
class IncidentRecord {
  final String id;
  final DateTime timestamp;
  final int level;
  final double temperature;
  final double humidity;
  final double gasPpm;
  final String aiVisionStatus;
  final int yoloClass;
  final double yoloConf;
  final String decision;
  final String? snapshotUrl;
  final Uint8List? snapshotBytes;

  const IncidentRecord({
    required this.id,
    required this.timestamp,
    required this.level,
    required this.temperature,
    required this.humidity,
    required this.gasPpm,
    required this.aiVisionStatus,
    required this.yoloClass,
    required this.yoloConf,
    required this.decision,
    this.snapshotUrl,
    this.snapshotBytes,
  });

  bool get hasImage =>
      level > 0 &&
      ((snapshotBytes != null && snapshotBytes!.isNotEmpty) ||
          (snapshotUrl != null && snapshotUrl!.isNotEmpty));
}

class DashboardController extends GetxController {
  DashboardController({BrowserPlatform? browserPlatform})
      : _browserPlatform = browserPlatform ?? BrowserAlertBridge() {
    _browserAlerts = BrowserAlertManager(_browserPlatform);
  }

  // ─── Service & Browser interop dependencies ──────────────────────
  final BrowserPlatform _browserPlatform;
  late final BrowserAlertManager _browserAlerts;
  void Function()? _unsubscribeFullscreen;
  bool _enteredNativeFullscreen = false;

  SignalRService? _signalRService;
  StreamSubscription<TelemetryModel>? _telemetrySubscription;
  Worker? _alertWorker;
  Worker? _connectionWorker;

  // ─── Reactive sensor & AI values ─────────────────────────────────
  final deviceId = 'esp32-s3-001'.obs;
  final temperature = 0.0.obs;
  final humidity = 0.0.obs;
  final gasLevel = 0.0.obs;
  final smokeLevel = 0.0.obs;
  final coLevel = 0.0.obs;
  final aqiLevel = 0.0.obs;

  final currentAiClass = 0.obs;
  final currentClassLabel = 'Đang chờ dữ liệu'.obs;
  final latestDecision = ''.obs;
  final yoloClass = 0.obs;
  final yoloClassLabel = 'Chờ tín hiệu camera'.obs;
  final yoloConf = 0.0.obs;
  final bboxArea = 0.0.obs;

  // ─── Ngưỡng hiển thị đồng bộ động từ Backend (.NET) ─────────────
  final gasThresholdPpm = AppConstants.gasDisplayThreshold.obs;
  final tempThresholdC = AppConstants.tempWarningThreshold.obs;

  // ─── Nguồn thời gian cập nhật thống nhất (UTC+7 / Local) ─────────
  final lastUpdatedAt = _truncateToSecond(DateTime.now()).obs;

  // ─── Live (Mặc định) vs Demo (Mô phỏng) ──────────────────────────
  final hasLiveSignal = false.obs;
  final isMockMode = false.obs;

  /// Có dữ liệu hiển thị khi đã nhận gói thật từ SignalR/REST HOẶC người dùng chủ động bật Demo
  bool get hasData => hasLiveSignal.value || isMockMode.value;

  /// Chuỗi giờ cập nhật định dạng `HH:mm:ss` dùng chung cho Top Bar & Modal chi tiết
  String get lastUpdatedText =>
      hasData ? formatHms(lastUpdatedAt.value) : '--:--:--';

  // ─── Combined chart filter chips (chỉ 3 đường cảm biến thật + Trạng thái) ─
  final showTempSeries = true.obs;
  final showHumiditySeries = true.obs;
  final showGasSeries = true.obs;
  final showStatusSeries = true.obs;

  // ─── Navigation, Theme & Motion Preferences ──────────────────────
  final activeTab = DashboardNavTab.overview.obs;
  final sidebarCollapsed = false.obs;
  final isDarkMode = AppConstants.initialDarkMode.obs;
  final reducedMotion = AppConstants.initialReducedMotion.obs;

  /// ID của dòng sự kiện mới nhất để tạo hiệu ứng lóe sáng nhẹ 1.2s khi vừa vào Nhật ký
  final latestAlertHighlightId = RxnString();

  // ─── 1. Rate-of-Rise (Velocity Indicator) ────────────────────────
  final RateOfRiseCalculator _rateCalc = RateOfRiseCalculator();
  final tempRatePer10s = RxnDouble();
  final gasRatePerSec = RxnDouble();
  final isTempRapidRise = false.obs;
  final isGasRapidRise = false.obs;

  String get tempVelocityText => hasData
      ? RateOfRiseCalculator.formatTempRate(tempRatePer10s.value)
      : '— Chờ dữ liệu';

  String get gasVelocityText => hasData
      ? RateOfRiseCalculator.formatGasRate(gasRatePerSec.value)
      : '— Chờ dữ liệu';

  int get tempVelocityDirection => hasData
      ? RateOfRiseCalculator.directionOfTemp(tempRatePer10s.value)
      : 0;

  int get gasVelocityDirection => hasData
      ? RateOfRiseCalculator.directionOfGas(gasRatePerSec.value)
      : 0;

  // ─── 3. Incident Markers & Chart Pause / Live ────────────────────
  final incidents = <IncidentRecord>[].obs;
  final isChartPaused = false.obs;
  final _pausedTempData = <FlSpot>[].obs;
  final _pausedHumidityData = <FlSpot>[].obs;
  final _pausedGasData = <FlSpot>[].obs;
  final _pausedStatusData = <FlSpot>[].obs;
  final _pausedTimestamps = <DateTime>[].obs;
  final _pausedIncidents = <IncidentRecord>[].obs;

  List<FlSpot> get displayedTempChartData =>
      isChartPaused.value ? _pausedTempData : tempChartData;
  List<FlSpot> get displayedHumidityChartData =>
      isChartPaused.value ? _pausedHumidityData : humidityChartData;
  List<FlSpot> get displayedGasChartData =>
      isChartPaused.value ? _pausedGasData : gasChartData;
  List<FlSpot> get displayedStatusChartData =>
      isChartPaused.value ? _pausedStatusData : statusChartData;
  List<DateTime> get displayedTimestamps =>
      isChartPaused.value ? _pausedTimestamps : sampleTimestamps;
  List<IncidentRecord> get displayedIncidents =>
      isChartPaused.value ? _pausedIncidents : incidents;

  /// Các sự cố (T2–T4) rơi trong cửa sổ thời gian hiện tại của Biểu đồ tổng hợp.
  List<IncidentRecord> get visibleChartIncidents {
    final ts = displayedTimestamps;
    final list = displayedIncidents;
    if (ts.length < 2 || list.isEmpty) return const [];
    final start = ts.first.subtract(const Duration(seconds: 1));
    final end = ts.last.add(const Duration(seconds: 1));
    final matched = list
        .where((rec) =>
            !rec.timestamp.isBefore(start) && !rec.timestamp.isAfter(end))
        .toList()
      ..sort((a, b) => a.timestamp.compareTo(b.timestamp));
    return matched;
  }

  // ─── 4. Out-of-Tab Browser Alerts & Notifications ────────────────
  final browserNotificationsEnabled =
      AppConstants.initialBrowserNotifications.obs;
  final notificationPermission = 'unsupported'.obs;

  bool get browserNotificationsSupported =>
      _browserPlatform.supportsNotifications;

  // ─── 5. Kiosk Presentation Mode & Shortcut Toast ─────────────────
  final isKioskMode = false.obs;
  final shortcutToastText = RxnString();
  Timer? _toastTimer;

  // ─── D1: Data Freshness (Độ trễ gói tin theo giây) ───────────────
  final lastPacketReceivedAt = Rxn<DateTime>();
  final dataAgeSeconds = 0.obs;
  final isDataStale = false.obs;
  Timer? _freshnessTimer;

  /// Nhãn độ trễ hiển thị trên Topbar (`Cập nhật Xs trước` / `Dữ liệu cũ Xs trước`).
  String get dataFreshnessLabel {
    final info = DataFreshnessCalculator.evaluate(
      hasData: hasData,
      lastReceivedAt: lastPacketReceivedAt.value,
      now: lastPacketReceivedAt.value
          ?.add(Duration(seconds: dataAgeSeconds.value)),
    );
    return info.label;
  }

  // ─── B1: Escalation T3/T4 (Viền đỏ màn hình + Toast) ─────────────
  final EscalationDetector _escalationDetector = EscalationDetector();
  final activeEscalationToast = RxnString();
  final escalationTriggerCounter = 0.obs;
  Timer? _escalationToastTimer;

  // ─── A4 & B5: Lọc, Tìm kiếm, Ghim & Gộp log theo phút ────────────
  final pinnedEvents = <DashboardEventItem>[].obs;
  final alertLevelFilter = RxnInt(); // null = Tất cả, 0..4
  final alertSourceFilter = AlertSourceFilter.all.obs;
  final alertTimeRangeFilter = AlertTimeRangeFilter.all.obs;
  final alertSearchQuery = ''.obs;
  final expandedGroupKeys = <String>{}.obs;

  bool get hasActiveAlertFilters =>
      alertLevelFilter.value != null ||
      alertSourceFilter.value != AlertSourceFilter.all ||
      alertTimeRangeFilter.value != AlertTimeRangeFilter.all ||
      alertSearchQuery.value.trim().isNotEmpty;

  bool isEventPinned(String id) => pinnedEvents.any((e) => e.id == id);

  void togglePinEvent(DashboardEventItem item) {
    final idx = pinnedEvents.indexWhere((e) => e.id == item.id);
    if (idx >= 0) {
      pinnedEvents.removeAt(idx);
    } else {
      pinnedEvents.insert(0, item);
    }
  }

  void setAlertLevelFilter(int? level) => alertLevelFilter.value = level;
  void setAlertSourceFilter(AlertSourceFilter src) =>
      alertSourceFilter.value = src;
  void setAlertTimeRangeFilter(AlertTimeRangeFilter range) =>
      alertTimeRangeFilter.value = range;
  void setAlertSearchQuery(String query) => alertSearchQuery.value = query;

  void clearAlertFilters() {
    alertLevelFilter.value = null;
    alertSourceFilter.value = AlertSourceFilter.all;
    alertTimeRangeFilter.value = AlertTimeRangeFilter.all;
    alertSearchQuery.value = '';
  }

  void toggleGroupExpanded(String groupKey) {
    if (expandedGroupKeys.contains(groupKey)) {
      expandedGroupKeys.remove(groupKey);
    } else {
      expandedGroupKeys.add(groupKey);
    }
  }

  /// Danh sách sự kiện đã lọc (A4) & gộp trùng theo phút, ghim luôn ở đầu (B5).
  List<GroupedAlertLog> get filteredGroupedAlertLogs {
    final level = alertLevelFilter.value;
    final src = alertSourceFilter.value;
    final range = alertTimeRangeFilter.value;
    final query = alertSearchQuery.value;

    final filteredPinned = AlertLogProcessor.filterEvents(
      events: pinnedEvents.toList(),
      levelFilter: level,
      sourceFilter: src,
      timeRangeFilter: range,
      query: query,
    );
    final filteredRegular = AlertLogProcessor.filterEvents(
      events: eventLogs.toList(),
      levelFilter: level,
      sourceFilter: src,
      timeRangeFilter: range,
      query: query,
    );
    return AlertLogProcessor.buildGroupedLogs(
      pinnedFiltered: filteredPinned,
      regularFiltered: filteredRegular,
    );
  }

  /// Tổng số sự kiện khớp bộ lọc hiện tại (đếm cả sự kiện bên trong nhóm gộp).
  int get filteredAlertEventCount => filteredGroupedAlertLogs.fold<int>(
        0,
        (sum, group) => sum + group.count,
      );

  /// Tổng số sự kiện đang lưu (bao gồm các sự kiện đã ghim không bị trôi khỏi danh sách 50).
  int get totalStoredAlertCount {
    final ids = <String>{
      for (final e in pinnedEvents) e.id,
      for (final e in eventLogs) e.id,
    };
    return ids.length;
  }

  /// Ảnh snapshot mới nhất cho thẻ AI Vision (C1) — Backend/AI Server đã vẽ sẵn bbox trên ảnh.
  ({String? url, Uint8List? bytes, String title}) get latestVisionSnapshot {
    final liveBytes = snapshotBytes.value;
    final liveUrl = AppConstants.resolveSnapshotUrl(telemetrySnapshotUrl.value);
    if ((liveBytes != null && liveBytes.isNotEmpty) ||
        (liveUrl != null && liveUrl.isNotEmpty)) {
      return (
        url: liveUrl,
        bytes: liveBytes,
        title: 'AI Vision · $lastUpdatedText',
      );
    }
    for (final item in snapshotHistory) {
      if (item.hasImage) {
        return (
          url: AppConstants.resolveSnapshotUrl(item.snapshotUrl),
          bytes: item.snapshotBytes,
          title:
              'Snapshot ${formatHms(item.timestamp)} · ${item.source}',
        );
      }
    }
    return (url: null, bytes: null, title: 'AI Vision');
  }

  // ─── Health Check State (Cài đặt -> Kiểm tra kết nối) ────────────
  final isCheckingHealth = false.obs;
  final healthCheckResult = RxnString();
  final healthCheckOk = RxnBool();
  final healthLatencyMs = RxnInt();

  // ─── Quick controls & server settings ────────────────────────────
  final selectedMetric = MetricType.all.obs;
  final selectedAiMode = AiSensitivityMode.standard.obs;
  final isCameraRunning = true.obs;
  final cameraRefreshCounter = 0.obs;
  final snapshotBytes = Rxn<Uint8List>();
  final telemetrySnapshotUrl = RxnString();
  final serverHost = AppConstants.apiBaseUrl.obs;

  // ─── Events & Snapshot history (đồng bộ giới hạn 50 mục) ─────────
  static const int maxEventHistory = 50;
  final eventLogs = <DashboardEventItem>[].obs;
  final snapshotHistory = <SnapshotItem>[].obs;

  // ─── FIFO Queues for chart (max 60 points cho từng biến) ──────────
  static const int maxDataPoints = 60;
  final tempChartData = <FlSpot>[].obs;
  final humidityChartData = <FlSpot>[].obs;
  final gasChartData = <FlSpot>[].obs;
  final smokeChartData = <FlSpot>[].obs;
  final coChartData = <FlSpot>[].obs;
  final statusChartData = <FlSpot>[].obs;
  final sampleTimestamps = <DateTime>[].obs;

  double _timeCounter = 0;
  Timer? _mockTimer;
  bool _isDisposed = false;
  final Random _random = Random();
  final _fallbackConnected = false.obs;
  final _fallbackReconnecting = false.obs;
  final _fallbackCountdown = 0.obs;
  final _fallbackAttemptCount = 0.obs;
  final _fallbackAlerts = <AlertLogModel>[].obs;
  final _fallbackError = RxnString();

  // ─── Connection, alerts & alarm status ──────────────────────────
  RxBool get isConnected => _signalRService?.isConnected ?? _fallbackConnected;
  RxBool get isReconnecting =>
      _signalRService?.isReconnecting ?? _fallbackReconnecting;
  RxInt get reconnectCountdownSec =>
      _signalRService?.reconnectCountdownSec ?? _fallbackCountdown;
  RxInt get reconnectAttemptCount =>
      _signalRService?.reconnectAttemptCount ?? _fallbackAttemptCount;
  RxList<AlertLogModel> get recentAlerts =>
      _signalRService?.recentAlerts ?? _fallbackAlerts;
  RxnString get connectionError =>
      _signalRService?.connectionError ?? _fallbackError;
  RxBool get isAlarmPlaying => FcmService.isAlarmPlaying;
  RxBool get soundEnabled => FcmService.soundEnabled;
  RxDouble get alarmVolume => FcmService.alarmVolume;
  RxBool get audioBlockedOnWeb => FcmService.audioBlockedOnWeb;

  /// Helper chuẩn hóa duration theo công tắc Reduced Motion
  Duration motionDuration(Duration normal) =>
      reducedMotion.value ? Duration.zero : normal;

  void selectTab(DashboardNavTab tab) => activeTab.value = tab;

  void toggleSidebar() => sidebarCollapsed.toggle();

  void setDarkMode(bool dark) {
    isDarkMode.value = dark;
    AppConstants.initialDarkMode = dark;
    AppSettingsStorage.saveDarkMode(dark);
    if (!Get.testMode) {
      Get.changeThemeMode(dark ? ThemeMode.dark : ThemeMode.light);
    }
  }

  void toggleThemeMode() => setDarkMode(!isDarkMode.value);

  void setReducedMotion(bool enabled) {
    reducedMotion.value = enabled;
    AppConstants.initialReducedMotion = enabled;
    AppSettingsStorage.saveReducedMotion(enabled);
    _syncBrowserAlerts();
  }

  // ─── Chart Pause / Live ──────────────────────────────────────────
  void setChartPaused(bool paused) {
    if (paused == isChartPaused.value) return;
    if (paused) {
      _pausedTempData.assignAll(tempChartData);
      _pausedHumidityData.assignAll(humidityChartData);
      _pausedGasData.assignAll(gasChartData);
      _pausedStatusData.assignAll(statusChartData);
      _pausedTimestamps.assignAll(sampleTimestamps);
      _pausedIncidents.assignAll(incidents);
      isChartPaused.value = true;
    } else {
      isChartPaused.value = false;
      _pausedTempData.clear();
      _pausedHumidityData.clear();
      _pausedGasData.clear();
      _pausedStatusData.clear();
      _pausedTimestamps.clear();
      _pausedIncidents.clear();
    }
  }

  void toggleChartPause() => setChartPaused(!isChartPaused.value);

  // ─── Browser Notification Controls ───────────────────────────────
  void refreshNotificationPermission() {
    notificationPermission.value = _browserPlatform.notificationPermission;
  }

  /// Chỉ gọi trực tiếp trong user gesture (click / switch).
  Future<String> requestNotificationPermission() async {
    final perm = await _browserPlatform.requestNotificationPermission();
    notificationPermission.value = perm;
    return perm;
  }

  Future<void> setBrowserNotificationsEnabled(bool enabled) async {
    if (enabled &&
        browserNotificationsSupported &&
        _browserPlatform.notificationPermission == 'default') {
      await requestNotificationPermission();
    } else {
      refreshNotificationPermission();
    }
    browserNotificationsEnabled.value = enabled;
    AppConstants.initialBrowserNotifications = enabled;
    AppSettingsStorage.saveBrowserNotifications(enabled);
    _syncBrowserAlerts();
  }

  bool sendTestBrowserNotification() {
    refreshNotificationPermission();
    return _browserAlerts.sendTestNotification();
  }

  void openOrDownloadSnapshot(
    String url, {
    bool download = false,
    String? fileName,
  }) {
    _browserPlatform.openUrl(url, download: download, fileName: fileName);
  }

  // ─── Kiosk Presentation Mode & Toast ─────────────────────────────
  Future<void> setKioskMode(
    bool enabled, {
    bool syncBrowserFullscreen = true,
  }) async {
    if (enabled == isKioskMode.value) return;
    isKioskMode.value = enabled;
    if (enabled) {
      activeTab.value = DashboardNavTab.overview;
      if (syncBrowserFullscreen) {
        final ok = await _browserPlatform.requestFullscreen();
        _enteredNativeFullscreen = ok;
      }
    } else {
      final hadNative = _enteredNativeFullscreen;
      _enteredNativeFullscreen = false;
      if (syncBrowserFullscreen && (hadNative || _browserPlatform.isFullscreen)) {
        await _browserPlatform.exitFullscreen();
      }
    }
  }

  Future<void> toggleKioskMode({bool syncBrowserFullscreen = true}) =>
      setKioskMode(!isKioskMode.value,
          syncBrowserFullscreen: syncBrowserFullscreen);

  Future<void> exitKioskMode({bool syncBrowserFullscreen = true}) =>
      setKioskMode(false, syncBrowserFullscreen: syncBrowserFullscreen);

  void showShortcutToast(String message) {
    _toastTimer?.cancel();
    shortcutToastText.value = message;
    if (_isDisposed) return;
    _toastTimer = Timer(const Duration(milliseconds: 2000), () {
      if (!_isDisposed) {
        shortcutToastText.value = null;
      }
    });
  }

  void _recordRateSample(DateTime ts, double temp, double gas) {
    _rateCalc.addSample(ts, temp, gas);
    final res = _rateCalc.compute();
    tempRatePer10s.value = res.tempRatePer10s;
    gasRatePerSec.value = res.gasRatePerSec;
    isTempRapidRise.value = res.isTempRapid;
    isGasRapidRise.value = res.isGasRapid;
  }

  void _resetRateOfRise() {
    _rateCalc.reset();
    tempRatePer10s.value = null;
    gasRatePerSec.value = null;
    isTempRapidRise.value = false;
    isGasRapidRise.value = false;
  }

  void _syncBrowserAlerts({DateTime? eventTime}) {
    if (_isDisposed) return;
    _browserAlerts.update(
      hasData: hasData,
      level: currentAiClass.value,
      temp: temperature.value,
      gas: gasLevel.value,
      notificationsEnabled: browserNotificationsEnabled.value,
      eventTime: eventTime,
      reducedMotion: reducedMotion.value,
    );
  }

  Future<void> setAlarmVolume(double volume) async {
    final clamped = volume.clamp(0.0, 1.0);
    AppConstants.initialAlarmVolume = clamped;
    AppSettingsStorage.saveAlarmVolume(clamped);
    await FcmService.setVolume(clamped);
  }

  Future<void> previewAlarm() async => FcmService.previewAlarm();

  void clearTemporaryLogs() {
    eventLogs.clear();
    pinnedEvents.clear();
    snapshotHistory.clear();
    incidents.clear();
    _pausedIncidents.clear();
    expandedGroupKeys.clear();
    latestAlertHighlightId.value = null;
  }

  /// Thử kết nối lại ngay lập tức (hủy đếm ngược backoff hiện tại - D2).
  Future<void> retryConnectionNow() async {
    await _signalRService?.retryNow();
    await _fetchThresholdsFromBackend();
    await _prefetchInitialTelemetry();
  }

  void _markPacketReceived([DateTime? receivedAt]) {
    final now = receivedAt ?? DateTime.now();
    lastPacketReceivedAt.value = now;
    dataAgeSeconds.value = 0;
    isDataStale.value = false;
    _ensureFreshnessTimer();
  }

  void _ensureFreshnessTimer() {
    if (_isDisposed || _freshnessTimer != null) return;
    _freshnessTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_isDisposed) return;
      refreshDataFreshness();
    });
  }

  void _stopFreshnessTimer() {
    _freshnessTimer?.cancel();
    _freshnessTimer = null;
    lastPacketReceivedAt.value = null;
    dataAgeSeconds.value = 0;
    isDataStale.value = false;
  }

  /// Cập nhật bộ đếm độ trễ dữ liệu (D1) — có thể gọi trực tiếp từ unit test với `now` giả lập.
  void refreshDataFreshness({DateTime? now}) {
    final info = DataFreshnessCalculator.evaluate(
      hasData: hasData,
      lastReceivedAt: lastPacketReceivedAt.value,
      now: now,
    );
    dataAgeSeconds.value = info.ageSeconds;
    isDataStale.value = info.isStale;
  }

  void _evaluateEscalation({
    required int level,
    DateTime? at,
    bool suppressVisual = false,
  }) {
    final ev = _escalationDetector.evaluate(
      hasData: hasData,
      level: level,
      at: at,
    );
    if (ev == null || suppressVisual) return;
    escalationTriggerCounter.value++;
    _escalationToastTimer?.cancel();
    activeEscalationToast.value = ev.toastMessage;
    if (_isDisposed) return;
    _escalationToastTimer = Timer(const Duration(seconds: 4), () {
      if (!_isDisposed) {
        activeEscalationToast.value = null;
      }
    });
  }

  Future<void> runHealthCheck() async {
    isCheckingHealth.value = true;
    healthCheckResult.value = null;
    healthCheckOk.value = null;
    healthLatencyMs.value = null;
    try {
      final svc = _signalRService ??
          (Get.isRegistered<SignalRService>()
              ? Get.find<SignalRService>()
              : null);
      if (svc == null) {
        healthCheckOk.value = false;
        healthCheckResult.value = 'SignalRService chưa sẵn sàng';
        return;
      }
      final res = await svc.checkHealth();
      healthCheckOk.value = res.ok;
      healthLatencyMs.value = res.latencyMs;
      healthCheckResult.value = res.ok
          ? '${res.message} · ${res.latencyMs} ms'
          : '${res.message} (${res.latencyMs} ms)';
    } finally {
      isCheckingHealth.value = false;
    }
  }

  Future<void> reconnectNow() async {
    await _signalRService?.reconnectWithNewUrl();
    await _fetchThresholdsFromBackend();
    await _prefetchInitialTelemetry();
  }

  String _formatMinMax(List<FlSpot> spots, {required bool decimal}) {
    if (spots.isEmpty) return 'Min -- · Max --';
    double lo = spots.first.y;
    double hi = spots.first.y;
    for (final s in spots) {
      if (s.y < lo) lo = s.y;
      if (s.y > hi) hi = s.y;
    }
    final loStr = decimal ? formatDecimalVi(lo) : lo.toStringAsFixed(0);
    final hiStr = decimal ? formatDecimalVi(hi) : hi.toStringAsFixed(0);
    return 'Min $loStr · Max $hiStr';
  }

  String get tempMinMaxText => _formatMinMax(tempChartData, decimal: true);
  String get humidityMinMaxText =>
      _formatMinMax(humidityChartData, decimal: false);
  String get gasMinMaxText => _formatMinMax(gasChartData, decimal: false);

  String get hostDisplayLabel {
    final uri = Uri.tryParse(serverHost.value);
    if (uri != null && uri.host.isNotEmpty) {
      return uri.hasPort ? '${uri.host}:${uri.port}' : uri.host;
    }
    return AppConstants.activeHost;
  }

  String get shortHostLabel {
    final uri = Uri.tryParse(serverHost.value);
    if (uri != null && uri.host.isNotEmpty) return uri.host;
    return AppConstants.activeHost;
  }

  String get aiVisionSummaryText {
    if (!hasData) {
      return 'AI Vision · Đang chờ tín hiệu';
    }
    final label = yoloClassLabel.value.trim();
    if (label.isNotEmpty) {
      if (yoloClass.value > 0 && yoloConf.value > 0) {
        return 'AI Vision · $label (${(yoloConf.value * 100).toStringAsFixed(0)}%)';
      }
      return 'AI Vision · $label';
    }
    switch (yoloClass.value) {
      case 1:
        return 'AI Vision · Phát hiện Lửa (${(yoloConf.value * 100).toStringAsFixed(0)}%)';
      case 2:
        return 'AI Vision · Phát hiện Khói (${(yoloConf.value * 100).toStringAsFixed(0)}%)';
      default:
        return 'AI Vision · Không phát hiện lửa';
    }
  }

  String get statusDetailDescription {
    if (!hasData) {
      return isConnected.value
          ? 'Đã kết nối Backend — đang chờ gói ReceiveTelemetry đầu tiên'
          : 'Chưa kết nối Backend — nhấn Kết nối để cấu hình URL hoặc bật Demo';
    }
    if (hasLiveSignal.value && latestDecision.value.isNotEmpty) {
      return latestDecision.value;
    }
    final tempStr = formatDecimalVi(temperature.value);
    switch (currentAiClass.value) {
      case 0:
        return 'Nhiệt độ $tempStr °C · Độ ẩm ${humidity.value.toStringAsFixed(0)}% · Khí ${gasLevel.value.toStringAsFixed(0)} ppm — Môi trường ổn định';
      case 1:
        return '$tempStr °C trong nhà · vượt mốc 40 °C';
      case 2:
        return 'Khí/Khói ${gasLevel.value.toStringAsFixed(0)} ppm · $aiVisionSummaryText';
      case 3:
        return 'Nguy hiểm cao: Nhiệt $tempStr °C · Khí ${gasLevel.value.toStringAsFixed(0)} ppm';
      case 4:
      default:
        return 'BÁO ĐỘNG CHÁY: $aiVisionSummaryText · Nhiệt $tempStr °C';
    }
  }

  @override
  void onInit() {
    super.onInit();
    // Đồng bộ URL đã được hydrate sẵn từ localStorage / ?api=... (không ghi đè về mặc định)
    serverHost.value = AppConstants.apiBaseUrl;
    refreshNotificationPermission();
    _unsubscribeFullscreen = _browserPlatform.onFullscreenChange((fs) {
      if (!fs && isKioskMode.value && _enteredNativeFullscreen) {
        _enteredNativeFullscreen = false;
        isKioskMode.value = false;
      }
    });

    if (Get.isRegistered<SignalRService>()) {
      _signalRService = Get.find<SignalRService>();
      _subscribeToTelemetry();
      _fetchThresholdsFromBackend();
      _prefetchInitialTelemetry();
    }

    // Chỉ khôi phục chế độ Demo nếu người dùng chủ động bật trước khi F5
    if (AppConstants.initialDemoMode) {
      setDemoMode(true);
    }
  }

  @override
  void onClose() {
    _isDisposed = true;
    _mockTimer?.cancel();
    _mockTimer = null;
    _toastTimer?.cancel();
    _toastTimer = null;
    _freshnessTimer?.cancel();
    _freshnessTimer = null;
    _escalationToastTimer?.cancel();
    _escalationToastTimer = null;
    _unsubscribeFullscreen?.call();
    _unsubscribeFullscreen = null;
    _browserAlerts.dispose();
    _telemetrySubscription?.cancel();
    _alertWorker?.dispose();
    _connectionWorker?.dispose();
    super.onClose();
  }

  void _stopMockDataTimer() {
    _mockTimer?.cancel();
    _mockTimer = null;
    if (isMockMode.value) {
      isMockMode.value = false;
    }
    if (AppConstants.initialDemoMode) {
      AppConstants.initialDemoMode = false;
      AppSettingsStorage.saveDemoMode(false);
    }
  }

  void _switchToLiveMode() {
    _stopMockDataTimer();
    if (!hasLiveSignal.value) {
      hasLiveSignal.value = true;
      _resetSeriesForLiveData();
    }
  }

  void _subscribeToTelemetry() {
    _telemetrySubscription?.cancel();
    _telemetrySubscription =
        _signalRService!.telemetryStream.listen((telemetry) {
      _switchToLiveMode();
      applyTelemetry(telemetry);
    });

    // Tắt mock timer & đồng bộ ngưỡng từ Backend ngay khi SignalR kết nối sống;
    // reset Rate-of-Rise khi mất kết nối để tránh tính sai sau thời gian gián đoạn.
    _connectionWorker?.dispose();
    _connectionWorker = ever<bool>(_signalRService!.isConnected, (connected) {
      if (connected) {
        _stopMockDataTimer();
        _fetchThresholdsFromBackend();
      } else if (!isMockMode.value) {
        _resetRateOfRise();
      }
    });

    _alertWorker?.dispose();
    _alertWorker =
        ever<List<AlertLogModel>>(_signalRService!.recentAlerts, (alerts) {
      if (alerts.isEmpty) return;
      final latest = alerts.first;
      final eventLevel = latest.level ?? currentAiClass.value;
      _prependEvent(
        DashboardEventItem(
          id: 'alert_${latest.id}',
          timestamp: latest.timestamp,
          title: latest.message,
          source: latest.alertType,
          level: eventLevel,
          hasSnapshot: eventLevel > 0 &&
              (snapshotBytes.value != null ||
                  (telemetrySnapshotUrl.value?.isNotEmpty ?? false)),
          snapshotUrl: eventLevel > 0 ? telemetrySnapshotUrl.value : null,
          snapshotBytes: eventLevel > 0 ? snapshotBytes.value : null,
        ),
      );
    });
  }

  /// Bật/tắt chế độ Mô phỏng (Demo) từ modal Cấu hình kết nối và lưu bền vững qua F5.
  /// Khi bật: nạp chuỗi minh họa 60 điểm & chạy timer 1s/nhịp.
  /// Khi tắt: dừng timer và đưa về trạng thái Live chờ gói thật nếu chưa có tín hiệu Live.
  void setDemoMode(bool enabled) {
    AppConstants.initialDemoMode = enabled;
    AppSettingsStorage.saveDemoMode(enabled);
    setChartPaused(false);
    _resetRateOfRise();
    _browserAlerts.reset();
    if (enabled) {
      hasLiveSignal.value = false;
      isMockMode.value = true;
      _initMockData();
      _startMockDataTimer();
    } else {
      _stopMockDataTimer();
      if (!hasLiveSignal.value) {
        _resetSeriesToWaitingState();
      }
    }
  }

  void _resetSeriesToWaitingState() {
    setChartPaused(false);
    _resetRateOfRise();
    _browserAlerts.reset();
    _escalationDetector.reset();
    _escalationToastTimer?.cancel();
    activeEscalationToast.value = null;
    _stopFreshnessTimer();
    tempChartData.clear();
    humidityChartData.clear();
    gasChartData.clear();
    smokeChartData.clear();
    coChartData.clear();
    statusChartData.clear();
    sampleTimestamps.clear();
    eventLogs.clear();
    snapshotHistory.clear();
    incidents.clear();
    expandedGroupKeys.clear();
    temperature.value = 0.0;
    humidity.value = 0.0;
    gasLevel.value = 0.0;
    smokeLevel.value = 0.0;
    coLevel.value = 0.0;
    aqiLevel.value = 0.0;
    currentAiClass.value = 0;
    currentClassLabel.value = 'Đang chờ dữ liệu';
    latestDecision.value = '';
    yoloClass.value = 0;
    yoloClassLabel.value = 'Chờ tín hiệu camera';
    yoloConf.value = 0.0;
    bboxArea.value = 0.0;
    telemetrySnapshotUrl.value = null;
    snapshotBytes.value = null;
    _timeCounter = 0;
  }

  void _resetSeriesForLiveData() {
    setChartPaused(false);
    _resetRateOfRise();
    _browserAlerts.reset();
    _escalationDetector.reset();
    _escalationToastTimer?.cancel();
    activeEscalationToast.value = null;
    tempChartData.clear();
    humidityChartData.clear();
    gasChartData.clear();
    smokeChartData.clear();
    coChartData.clear();
    statusChartData.clear();
    sampleTimestamps.clear();
    eventLogs.clear();
    snapshotHistory.clear();
    incidents.clear();
    expandedGroupKeys.clear();
    _timeCounter = 0;
  }

  Future<void> _fetchThresholdsFromBackend() async {
    if (_signalRService == null) return;
    final thresholds = await _signalRService!.fetchThresholds();
    if (thresholds == null) return;
    final gas = thresholds['gasThresholdPpm'];
    final temp = thresholds['tempThresholdC'];
    if (gas != null && gas > 0) {
      gasThresholdPpm.value = gas;
    }
    if (temp != null && temp > 0) {
      tempThresholdC.value = temp;
    }
  }

  Future<void> _prefetchInitialTelemetry() async {
    if (_signalRService == null) return;
    final records = await _signalRService!.fetchRecentTelemetry(count: 30);
    if (records.isEmpty) return;

    _stopMockDataTimer();
    hasLiveSignal.value = true;
    _resetSeriesForLiveData();
    for (final item in records) {
      applyTelemetry(item, isHistoricalPrefetch: true);
    }
  }

  /// Cập nhật dữ liệu cảm biến + AI Vision và đẩy vào các hàng đợi FIFO (tối đa 60 điểm)
  /// đồng bộ hoàn toàn với `lastUpdatedAt` trong cùng một chu kỳ.
  void applyTelemetry(
    TelemetryModel telemetry, {
    bool isHistoricalPrefetch = false,
  }) {
    // Ưu tiên timestamp đã parse từ payload Backend (UTC -> local UTC+7);
    // chỉ fallback sang DateTime.now() khi payload thiếu hoặc lỗi định dạng.
    final DateTime ts = (telemetry.timestampUtc ?? DateTime.now()).toLocal();
    // Reset Rate-of-Rise nếu đổi mã thiết bị
    if (hasLiveSignal.value &&
        telemetry.deviceId.isNotEmpty &&
        telemetry.deviceId != deviceId.value) {
      _resetRateOfRise();
    }
    deviceId.value = telemetry.deviceId;
    temperature.value = telemetry.temp;
    if (telemetry.humidity > 0) {
      humidity.value = telemetry.humidity;
    }
    gasLevel.value = telemetry.gas;
    smokeLevel.value = telemetry.smoke;
    coLevel.value = telemetry.co;
    if (telemetry.aqi > 0) {
      aqiLevel.value = telemetry.aqi;
    }

    currentAiClass.value = telemetry.aiClass.clamp(0, 4);
    if (telemetry.classLabel.isNotEmpty) {
      currentClassLabel.value = telemetry.classLabel;
    }
    if (telemetry.decision.isNotEmpty) {
      latestDecision.value = telemetry.decision;
    }
    if (telemetry.gasThresholdPpm != null && telemetry.gasThresholdPpm! > 0) {
      gasThresholdPpm.value = telemetry.gasThresholdPpm!;
    }
    if (telemetry.tempThresholdC != null && telemetry.tempThresholdC! > 0) {
      tempThresholdC.value = telemetry.tempThresholdC!;
    }
    yoloClass.value = telemetry.yoloClass;
    yoloClassLabel.value = telemetry.aiVisionStatus.isNotEmpty
        ? telemetry.aiVisionStatus
        : (telemetry.yoloClass == 0
            ? 'Không phát hiện lửa'
            : (telemetry.yoloClass == 1 ? 'Phát hiện lửa' : 'Phát hiện khói'));
    yoloConf.value = telemetry.yoloConf > 0
        ? telemetry.yoloConf
        : (_signalRService?.latestVisionConfidence.value ?? 0.0);
    bboxArea.value = telemetry.bboxArea;

    Uint8List? decodedBytes;
    final String? resolvedSnapshotUrl =
        AppConstants.resolveSnapshotUrl(telemetry.snapshotUrl);
    final bool isNewSnapshotUrl = resolvedSnapshotUrl != null &&
        resolvedSnapshotUrl != telemetrySnapshotUrl.value;
    if (resolvedSnapshotUrl != null) {
      telemetrySnapshotUrl.value = resolvedSnapshotUrl;
    }
    if (telemetry.snapshotBase64 != null &&
        telemetry.snapshotBase64!.isNotEmpty) {
      try {
        final rawB64 = telemetry.snapshotBase64!.contains(',')
            ? telemetry.snapshotBase64!.split(',').last
            : telemetry.snapshotBase64!;
        decodedBytes = base64Decode(rawB64);
        snapshotBytes.value = decodedBytes;
      } catch (e) {
        debugPrint('[Snapshot] Lỗi giải mã base64 snapshot: $e');
      }
    }

    // Đồng bộ mảng biểu đồ + trục thời gian + Rate-of-Rise + đồng hồ trong cùng 1 chu kỳ cập nhật
    _appendChartPoint(
      timestamp: ts,
      temp: telemetry.temp,
      hum: humidity.value,
      gas: telemetry.gas,
      smoke: telemetry.smoke,
      co: telemetry.co,
      statusClass: currentAiClass.value.toDouble(),
    );
    _recordRateSample(ts, telemetry.temp, telemetry.gas);
    lastUpdatedAt.value = ts;
    _markPacketReceived();
    _evaluateEscalation(
      level: currentAiClass.value,
      at: ts,
      suppressVisual: isHistoricalPrefetch,
    );

    // Ghi nhận mốc sự cố T2–T4 cho Incident Markers trên biểu đồ tổng hợp
    if (currentAiClass.value >= 2) {
      final hasNewSnap =
          (decodedBytes != null && decodedBytes.isNotEmpty) || isNewSnapshotUrl;
      final shouldRecordIncident = incidents.isEmpty ||
          incidents.first.level != currentAiClass.value ||
          hasNewSnap ||
          ts.difference(incidents.first.timestamp).inSeconds.abs() >= 5;
      if (shouldRecordIncident) {
        _prependIncident(
          IncidentRecord(
            id: 'inc_${ts.millisecondsSinceEpoch}',
            timestamp: ts,
            level: currentAiClass.value,
            temperature: telemetry.temp,
            humidity: humidity.value,
            gasPpm: telemetry.gas,
            aiVisionStatus: yoloClassLabel.value,
            yoloClass: yoloClass.value,
            yoloConf: yoloConf.value,
            decision: telemetry.decision.isNotEmpty
                ? telemetry.decision
                : statusDetailDescription,
            snapshotUrl: resolvedSnapshotUrl,
            snapshotBytes: decodedBytes,
          ),
        );
      }
    }

    // Đồng bộ tiêu đề tab động + Web Notification (leo thang T3/T4)
    _syncBrowserAlerts(eventTime: ts);

    // Ghi nhận sự kiện mới vào nhật ký & lịch sử snapshot khi có ảnh mới hoặc đổi mức cảnh báo
    final hasNewBytes = decodedBytes != null && decodedBytes.isNotEmpty;
    final hasRealImg = hasNewBytes || resolvedSnapshotUrl != null;
    final prevLevel = eventLogs.isNotEmpty ? eventLogs.first.level : -1;
    if (isNewSnapshotUrl ||
        hasNewBytes ||
        prevLevel != currentAiClass.value ||
        eventLogs.isEmpty) {
      final snapId = 'snap_${ts.millisecondsSinceEpoch}';
      if (isNewSnapshotUrl || hasNewBytes || currentAiClass.value > 0) {
        _prependSnapshot(
          SnapshotItem(
            id: snapId,
            timestamp: ts,
            source: telemetry.yoloClass > 0 ? 'AI Vision' : 'Cảm biến nhiệt',
            level: currentAiClass.value,
            note: telemetry.decision.isNotEmpty
                ? telemetry.decision
                : statusDetailDescription,
            snapshotUrl: resolvedSnapshotUrl,
            snapshotBytes: decodedBytes,
          ),
        );
      }

      _prependEvent(
        DashboardEventItem(
          id: 'ev_${ts.millisecondsSinceEpoch}',
          timestamp: ts,
          title: _eventTitleForTelemetry(telemetry),
          source: telemetry.yoloClass > 0 ? 'AI Vision' : 'Cảm biến trong nhà',
          level: currentAiClass.value,
          hasSnapshot: hasRealImg,
          snapshotId: (hasRealImg || currentAiClass.value > 0) ? snapId : null,
          snapshotUrl: resolvedSnapshotUrl,
          snapshotBytes: decodedBytes,
        ),
      );
    }
  }

  String _eventTitleForTelemetry(TelemetryModel t) {
    if (t.decision.isNotEmpty) {
      return t.decision;
    }
    if (t.yoloClass == 1) {
      return 'AI Vision phát hiện lửa (${(t.yoloConf * 100).toStringAsFixed(0)}%)';
    }
    if (t.yoloClass == 2) {
      return 'AI Vision phát hiện khói (${(t.yoloConf * 100).toStringAsFixed(0)}%)';
    }
    if (t.temp >= tempThresholdC.value) {
      return 'Nhiệt độ hiện tại ${formatDecimalVi(t.temp)} °C';
    }
    if (t.gas >= gasThresholdPpm.value) {
      return 'Khí Gas/Khói tăng ${t.gas.toStringAsFixed(0)} ppm';
    }
    return 'Tín hiệu môi trường ổn định';
  }

  void _prependEvent(DashboardEventItem item) {
    // Gộp trùng theo snapshotUrl (nếu cùng ảnh mới cập nhật) hoặc trùng id
    final itemUrl = item.snapshotUrl?.trim();
    eventLogs.removeWhere((existing) =>
        existing.id == item.id ||
        (itemUrl != null &&
            itemUrl.isNotEmpty &&
            existing.snapshotUrl == itemUrl));
    eventLogs.insert(0, item);
    eventLogs.sort((a, b) => b.timestamp.compareTo(a.timestamp));
    if (eventLogs.length > maxEventHistory) {
      eventLogs.removeRange(maxEventHistory, eventLogs.length);
    }
    latestAlertHighlightId.value = item.id;
  }

  void _prependSnapshot(SnapshotItem item) {
    // Gộp trùng khi cập nhật cùng snapshotUrl hoặc trùng id, giữ bản mới nhất lên trên
    final itemUrl = item.snapshotUrl?.trim();
    snapshotHistory.removeWhere((existing) =>
        existing.id == item.id ||
        (itemUrl != null &&
            itemUrl.isNotEmpty &&
            existing.snapshotUrl == itemUrl));
    snapshotHistory.insert(0, item);
    snapshotHistory.sort((a, b) => b.timestamp.compareTo(a.timestamp));
    if (snapshotHistory.length > maxEventHistory) {
      snapshotHistory.removeRange(maxEventHistory, snapshotHistory.length);
    }
  }

  void _prependIncident(IncidentRecord item) {
    final itemUrl = item.snapshotUrl?.trim();
    incidents.removeWhere((existing) =>
        existing.id == item.id ||
        (itemUrl != null &&
            itemUrl.isNotEmpty &&
            existing.snapshotUrl == itemUrl) ||
        (existing.level == item.level &&
            existing.timestamp.difference(item.timestamp).inSeconds.abs() <=
                1));
    incidents.insert(0, item);
    incidents.sort((a, b) => b.timestamp.compareTo(a.timestamp));
    if (incidents.length > maxEventHistory) {
      incidents.removeRange(maxEventHistory, incidents.length);
    }
  }

  /// Ghi đồng bộ 1 điểm mới vào tất cả các chuỗi biểu đồ + `sampleTimestamps`
  void _appendChartPoint({
    required DateTime timestamp,
    required double temp,
    required double hum,
    required double gas,
    required double smoke,
    required double co,
    required double statusClass,
  }) {
    _timeCounter++;
    _pushToFifo(tempChartData, temp);
    _pushToFifo(humidityChartData, hum);
    _pushToFifo(gasChartData, gas);
    _pushToFifo(smokeChartData, smoke);
    _pushToFifo(coChartData, co);
    _pushToFifo(statusChartData, statusClass);
    sampleTimestamps.add(timestamp);
    if (sampleTimestamps.length > maxDataPoints) {
      sampleTimestamps.removeAt(0);
    }
  }

  /// Thuật toán FIFO: Giới hạn tối đa 60 điểm, xóa điểm cũ nhất khi đầy
  void _pushToFifo(RxList<FlSpot> queue, double value) {
    queue.add(FlSpot(_timeCounter, value));
    if (queue.length > maxDataPoints) {
      queue.removeAt(0);
    }
  }

  void setFilter(MetricType type) => selectedMetric.value = type;
  void setAiMode(AiSensitivityMode mode) => selectedAiMode.value = mode;

  void toggleOrRefreshCamera() {
    if (!isCameraRunning.value) {
      isCameraRunning.value = true;
    } else {
      cameraRefreshCounter.value++;
    }
  }

  void toggleCameraPower() {
    isCameraRunning.value = !isCameraRunning.value;
  }

  Future<void> toggleSound() async {
    final next = !FcmService.soundEnabled.value;
    FcmService.soundEnabled.value = next;
    if (!next) {
      await FcmService.stopAlarm();
    }
  }

  Future<void> testAlarm() async => FcmService.triggerAlarm();
  Future<void> stopAlarm() async => FcmService.stopAlarm();

  Future<void> updateServerHost(String newHost) async {
    final normalized = AppSettingsStorage.normalizeBaseUrl(newHost);
    AppConstants.customHost = normalized.isEmpty ? null : normalized;
    AppSettingsStorage.saveBackendUrl(AppConstants.customHost);
    serverHost.value = AppConstants.apiBaseUrl;
    _resetRateOfRise();
    cameraRefreshCounter.value++;
    await _signalRService?.reconnectWithNewUrl();
    await _fetchThresholdsFromBackend();
    await _prefetchInitialTelemetry();
  }

  // ─── Formatters UTC+7 / Giờ địa phương ───────────────────────────
  static DateTime _truncateToSecond(DateTime dt) {
    final local = dt.toLocal();
    return DateTime(
      local.year,
      local.month,
      local.day,
      local.hour,
      local.minute,
      local.second,
    );
  }

  static String formatDecimalVi(double v, {int digits = 1}) {
    return v.toStringAsFixed(digits).replaceAll('.', ',');
  }

  static String formatHms(DateTime dt) {
    final local = dt.toLocal();
    final h = local.hour.toString().padLeft(2, '0');
    final m = local.minute.toString().padLeft(2, '0');
    final s = local.second.toString().padLeft(2, '0');
    return '$h:$m:$s';
  }

  static String formatHm(DateTime dt) {
    final local = dt.toLocal();
    final h = local.hour.toString().padLeft(2, '0');
    final m = local.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  bool _useSecondsOn(List<DateTime> ts) {
    if (ts.length < 2) return true;
    return ts.last.difference(ts.first).inSeconds.abs() <= 180;
  }

  bool get _useSecondsOnAxis => _useSecondsOn(sampleTimestamps);

  /// Định dạng nhãn trục X: tự hiện `HH:mm:ss` khi cửa sổ <= 3 phút (nhịp 1s), `HH:mm` khi dài hơn
  String formatAxisTime(DateTime dt, {bool? useSeconds}) =>
      (useSeconds ?? _useSecondsOnAxis) ? formatHms(dt) : formatHm(dt);

  String _formatWindowRange(List<DateTime> ts) {
    if (ts.isEmpty) return '60 giây gần nhất · UTC+7';
    final fmt = _useSecondsOn(ts) ? formatHms : formatHm;
    return '${fmt(ts.first)}–${fmt(ts.last)} · UTC+7';
  }

  String _formatWindowBadge(List<DateTime> ts) {
    if (ts.length < 2) return '60 giây gần nhất';
    final spanSec = ts.last.difference(ts.first).inSeconds.abs();
    if (spanSec < 120) {
      return '${spanSec == 0 ? 1 : spanSec} giây gần nhất';
    }
    return '${(spanSec / 60).round()} phút gần nhất';
  }

  String get timeWindowRangeText => _formatWindowRange(sampleTimestamps);

  String get chartWindowBadgeText => _formatWindowBadge(sampleTimestamps);

  String get displayedTimeWindowRangeText =>
      _formatWindowRange(displayedTimestamps);

  String get displayedChartWindowBadgeText =>
      _formatWindowBadge(displayedTimestamps);

  // ─── DỮ LIỆU MINH HỌA (Chỉ chạy khi người dùng bật công tắc Demo) ─
  void _initMockData() {
    final now = _truncateToSecond(DateTime.now());
    lastUpdatedAt.value = now;

    // 60 điểm liên tục (1 điểm/giây = 60 giây gần nhất) để cửa sổ X cố định ngay từ đầu
    const int count = maxDataPoints;
    final mockTemps = <double>[];
    final mockHums = <double>[];
    final mockGas = <double>[];
    final mockStatus = <double>[];

    for (int i = 0; i < count; i++) {
      final double t = i / (count - 1); // 0.0 -> 1.0
      final double wave = sin(i * 0.35);
      final double wave2 = cos(i * 0.28);

      final double temp =
          (32.4 + (10.2 * t) + wave * 0.22).clamp(30.0, 44.0);
      final double hum =
          (66.0 - (8.0 * t) + wave2 * 0.35).clamp(50.0, 75.0);
      final double gas =
          (92.0 + (26.0 * t) + wave * 2.8 + wave2 * 1.4).clamp(80.0, 160.0);
      final double st = temp >= 40.0 ? 1.0 : 0.0;

      mockTemps.add(double.parse(temp.toStringAsFixed(2)));
      mockHums.add(double.parse(hum.toStringAsFixed(1)));
      mockGas.add(double.parse(gas.toStringAsFixed(1)));
      mockStatus.add(st);
    }
    // Điểm cuối cùng giữ đúng giá trị hiển thị sắc nét
    mockTemps[count - 1] = 42.6;
    mockHums[count - 1] = 58.0;
    mockGas[count - 1] = 118.0;
    mockStatus[count - 1] = 1.0;

    temperature.value = 42.6;
    humidity.value = 58.0;
    gasLevel.value = 118.0;
    smokeLevel.value = 47.2;
    coLevel.value = 12.4;
    currentAiClass.value = 1;
    currentClassLabel.value = 'Nhiệt cao (≥40°C)';
    latestDecision.value = '42,6 °C trong nhà · vượt mốc 40 °C';
    yoloClass.value = 0;
    yoloClassLabel.value = 'Không phát hiện lửa';
    yoloConf.value = 0.0;
    bboxArea.value = 0.0;

    _timeCounter = count.toDouble();
    tempChartData.assignAll(
      List.generate(count, (i) => FlSpot(i.toDouble(), mockTemps[i])),
    );
    humidityChartData.assignAll(
      List.generate(count, (i) => FlSpot(i.toDouble(), mockHums[i])),
    );
    gasChartData.assignAll(
      List.generate(count, (i) => FlSpot(i.toDouble(), mockGas[i])),
    );
    smokeChartData.assignAll(
      List.generate(count, (i) => FlSpot(i.toDouble(), mockGas[i] * 0.4)),
    );
    coChartData.assignAll(
      List.generate(count, (i) => FlSpot(i.toDouble(), 10.0 + i * 0.05)),
    );
    statusChartData.assignAll(
      List.generate(count, (i) => FlSpot(i.toDouble(), mockStatus[i])),
    );
    sampleTimestamps.assignAll(
      List.generate(
        count,
        (i) => now.subtract(Duration(seconds: count - 1 - i)),
      ),
    );

    // Nạp 10 giây cuối vào RateOfRiseCalculator để Demo hiển thị ngay chỉ báo tốc độ tăng
    _resetRateOfRise();
    for (int i = count - 10; i < count; i++) {
      _recordRateSample(sampleTimestamps[i], mockTemps[i], mockGas[i]);
    }

    // Ghim 2 mốc sự cố minh họa trong cửa sổ 60s để trình diễn Incident Markers & Evidence Modal
    final incT2Time = sampleTimestamps[24];
    final incT3Time = sampleTimestamps[44];
    statusChartData[24] = FlSpot(24.0, 2.0);
    statusChartData[44] = FlSpot(44.0, 3.0);
    incidents.assignAll([
      IncidentRecord(
        id: 'mock_inc_t3',
        timestamp: incT3Time,
        level: 3,
        temperature: mockTemps[44],
        humidity: mockHums[44],
        gasPpm: 420.0,
        aiVisionStatus: 'Phát hiện khói (78%)',
        yoloClass: 2,
        yoloConf: 0.78,
        decision: 'Cảnh báo khói & nhiệt tăng nhanh tại vùng giám sát (minh họa)',
      ),
      IncidentRecord(
        id: 'mock_inc_t2',
        timestamp: incT2Time,
        level: 2,
        temperature: mockTemps[24],
        humidity: mockHums[24],
        gasPpm: 285.0,
        aiVisionStatus: 'Không phát hiện lửa',
        yoloClass: 0,
        yoloConf: 0.0,
        decision: 'Khí/khói tăng đột biến ngắn hạn trong phòng (minh họa)',
      ),
    ]);
    _syncBrowserAlerts(eventTime: now);
    _markPacketReceived(now);
    _evaluateEscalation(
      level: currentAiClass.value,
      at: now,
      suppressVisual: true,
    );

    final tSnap1 = now.subtract(const Duration(minutes: 2, seconds: 22));
    final tSnap2 = now.subtract(const Duration(minutes: 9, seconds: 49));
    final tSnap3 = now.subtract(const Duration(minutes: 14, seconds: 10));

    snapshotHistory.assignAll([
      SnapshotItem(
        id: 'mock_snap_1',
        timestamp: tSnap1,
        source: 'AI Vision',
        level: 1,
        note: 'Kiểm tra khung hình vùng giám sát (Nhiệt cao ≥40°C)',
      ),
      SnapshotItem(
        id: 'mock_snap_2',
        timestamp: tSnap2,
        source: 'Cảm biến trong nhà',
        level: 0,
        note: 'Mốc kiểm tra định kỳ — Môi trường ổn định',
      ),
      SnapshotItem(
        id: 'mock_snap_3',
        timestamp: tSnap3,
        source: 'AI Vision',
        level: 2,
        note: 'Cảnh báo sớm khí/khói (mốc minh họa)',
      ),
    ]);

    eventLogs.assignAll([
      DashboardEventItem(
        id: 'mock_ev_1',
        timestamp: now,
        title: 'Nhiệt độ hiện tại 42,6 °C',
        source: 'Cảm biến nhiệt',
        level: 1,
        hasSnapshot: false,
      ),
      DashboardEventItem(
        id: 'mock_ev_2',
        timestamp: tSnap1,
        title: 'Kiểm tra khung hình vùng giám sát',
        source: 'AI Vision',
        level: 1,
        hasSnapshot: true,
        snapshotId: 'mock_snap_1',
      ),
      DashboardEventItem(
        id: 'mock_ev_3',
        timestamp: now.subtract(const Duration(minutes: 4, seconds: 7)),
        title: 'Nhiệt độ chạm mốc 40 °C',
        source: 'Cảm biến nhiệt',
        level: 1,
        hasSnapshot: false,
      ),
      DashboardEventItem(
        id: 'mock_ev_4',
        timestamp: tSnap2,
        title: 'Tín hiệu môi trường ổn định',
        source: 'Cảm biến trong nhà',
        level: 0,
        hasSnapshot: false, // T0 không có ảnh -> ẩn nút Xem ảnh
      ),
    ]);
  }

  /// Bộ đếm mô phỏng chuẩn ĐÚNG 1 giây/nhịp (khớp nhịp MQTT), tự căn chỉnh vào
  /// đầu giây kế tiếp (+20ms safety margin) sau mỗi lần chạy để khử hoàn toàn timer drift
  /// trên Flutter Web và đảm bảo đồng hồ tăng đều đặn :54 -> :55 -> :56 -> :57.
  void _startMockDataTimer() {
    _mockTimer?.cancel();
    _mockTimer = null;
    if (_isDisposed ||
        !isMockMode.value ||
        hasLiveSignal.value ||
        isConnected.value) {
      return;
    }
    _scheduleNextMockTick();
  }

  void _scheduleNextMockTick() {
    _mockTimer?.cancel();
    if (_isDisposed ||
        !isMockMode.value ||
        hasLiveSignal.value ||
        isConnected.value) {
      _mockTimer = null;
      return;
    }

    final now = DateTime.now();
    // Căn chỉnh vào mốc +20ms sau đầu giây kế tiếp -> tự bù trễ, không tích lũy drift
    final int delayMs = (1000 - now.millisecond) + 20;
    _mockTimer = Timer(Duration(milliseconds: delayMs), _onMockTick);
  }

  void _onMockTick() {
    if (_isDisposed ||
        !isMockMode.value ||
        hasLiveSignal.value ||
        isConnected.value) {
      _stopMockDataTimer();
      return;
    }

    final rawNow = DateTime.now();
    final tickTime = _truncateToSecond(rawNow);

    // Chống trường hợp trình duyệt đánh thức sớm vài ms (vẫn nằm trong cùng giây cũ)
    if (!tickTime.isAfter(lastUpdatedAt.value)) {
      final int retryMs = (1000 - rawNow.millisecond) + 25;
      _mockTimer = Timer(Duration(milliseconds: retryMs), _onMockTick);
      return;
    }

    // Dao động biên độ nhỏ liên tục kéo nhẹ về vùng trung tâm
    final double nextTemp = (temperature.value +
            (_random.nextDouble() - 0.5) * 0.22 +
            (42.6 - temperature.value) * 0.10)
        .clamp(41.2, 43.8);
    final double nextHum = (humidity.value +
            (_random.nextDouble() - 0.5) * 0.6 +
            (58.0 - humidity.value) * 0.10)
        .clamp(54.0, 62.0);
    final double nextGas = (gasLevel.value +
            (_random.nextDouble() - 0.5) * 3.0 +
            (118.0 - gasLevel.value) * 0.10)
        .clamp(108.0, 130.0);

    // Cập nhật đồng bộ số liệu + mảng biểu đồ + đồng hồ trong cùng 1 chu kỳ
    temperature.value = double.parse(nextTemp.toStringAsFixed(2));
    humidity.value = double.parse(nextHum.toStringAsFixed(1));
    gasLevel.value = double.parse(nextGas.toStringAsFixed(1));
    currentAiClass.value = nextTemp >= 40.0 ? 1 : 0;

    _appendChartPoint(
      timestamp: tickTime,
      temp: temperature.value,
      hum: humidity.value,
      gas: gasLevel.value,
      smoke: gasLevel.value * 0.4,
      co: 12.2 + (_random.nextDouble() - 0.5) * 0.4,
      statusClass: currentAiClass.value.toDouble(),
    );
    _recordRateSample(tickTime, temperature.value, gasLevel.value);
    lastUpdatedAt.value = tickTime;
    _markPacketReceived();
    _evaluateEscalation(level: currentAiClass.value, at: tickTime);
    _syncBrowserAlerts(eventTime: tickTime);

    _scheduleNextMockTick();
  }
}
