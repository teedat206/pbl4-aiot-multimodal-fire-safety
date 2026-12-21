import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:signalr_netcore/signalr_client.dart';
import '../../core/constants/app_constants.dart';
import '../data/models/alert_log_model.dart';
import '../data/models/telemetry_model.dart';
import 'fcm_service.dart';

class SignalRService extends GetxService {
  // ─── Reactive connection status & live alert logs ────────────────
  final isConnected = false.obs;
  final isReconnecting = false.obs;
  final reconnectCountdownSec = 0.obs;
  final reconnectAttemptCount = 0.obs;
  final recentAlerts = <AlertLogModel>[].obs;
  final connectionError = RxnString();
  final latestVisionConfidence = 0.0.obs;

  // ─── Broadcast stream for Telemetry data ─────────────────────────
  final _telemetryController = StreamController<TelemetryModel>.broadcast();
  Stream<TelemetryModel> get telemetryStream => _telemetryController.stream;

  final GetConnect _httpClient = GetConnect(timeout: const Duration(seconds: 4));

  // ─── Internal state ──────────────────────────────────────────────
  HubConnection? _hubConnection;
  bool _isStopping = false;
  bool _isConnecting = false;
  int _reconnectAttempt = 0;
  Timer? _reconnectTimer;
  Timer? _countdownTimer;

  /// Khởi tạo và bắt đầu kết nối SignalR Hub (chống gọi trùng lặp)
  Future<void> startConnection() async {
    if (_isConnecting || _hubConnection != null) {
      return;
    }

    _isStopping = false;
    connectionError.value = null;

    _hubConnection = HubConnectionBuilder()
        .withUrl(AppConstants.signalrUrl)
        .withAutomaticReconnect(retryDelays: AppConstants.reconnectDelays)
        .build();

    // Lắng nghe cả sự kiện Telemetry định kỳ và Alert khẩn cấp từ FireSafetyHub
    _hubConnection!.on(AppConstants.receiveMethod, _handleTelemetry);
    _hubConnection!.on(AppConstants.receiveAlertMethod, _handleAlert);

    _hubConnection!.onclose(({Exception? error}) {
      debugPrint('[SignalR] Connection closed: $error');
      isConnected.value = false;
      if (error != null) {
        connectionError.value = error.toString();
      }
      if (!_isStopping) {
        _scheduleReconnect();
      }
    });

    _hubConnection!.onreconnecting(({Exception? error}) {
      debugPrint('[SignalR] Reconnecting: $error');
      isConnected.value = false;
      isReconnecting.value = true;
    });

    _hubConnection!.onreconnected(({String? connectionId}) {
      debugPrint('[SignalR] Reconnected successfully with ID: $connectionId');
      _cancelReconnectTimers();
      isConnected.value = true;
      isReconnecting.value = false;
      connectionError.value = null;
      _reconnectAttempt = 0;
      reconnectAttemptCount.value = 0;
    });

    await _connect();
  }

  /// Nạp nhanh dữ liệu mới nhất qua REST API (nếu Backend đã mở CORS & endpoint)
  Future<List<TelemetryModel>> fetchRecentTelemetry({int count = 30}) async {
    try {
      final resp = await _httpClient.get(AppConstants.recentTelemetryUrl(count));
      if (resp.isOk && resp.body is Map) {
        final body = Map<String, dynamic>.from(resp.body as Map);
        final rawList = body['data'];
        if (rawList is List) {
          return rawList
              .whereType<Map>()
              .map((e) => TelemetryModel.fromJson(Map<String, dynamic>.from(e)))
              .toList();
        }
      }
    } catch (e) {
      debugPrint('[REST] Bỏ qua prefetch /api/telemetry/recent: $e');
    }

    try {
      final latestResp = await _httpClient.get(AppConstants.latestTelemetryUrl);
      if (latestResp.isOk && latestResp.body is Map) {
        return [
          TelemetryModel.fromJson(
            Map<String, dynamic>.from(latestResp.body as Map),
          ),
        ];
      }
    } catch (e) {
      debugPrint('[REST] Bỏ qua prefetch /api/telemetry/latest: $e');
    }

    return const [];
  }

  /// Lấy cấu hình ngưỡng chuẩn từ Backend (`GET /api/telemetry/thresholds`)
  Future<Map<String, double>?> fetchThresholds() async {
    try {
      final resp = await _httpClient.get(AppConstants.telemetryThresholdsUrl);
      if (resp.isOk && resp.body is Map) {
        final map = Map<String, dynamic>.from(resp.body as Map);
        double? pick(List<String> keys) {
          for (final k in keys) {
            final v = map[k];
            if (v is num && v.isFinite) return v.toDouble();
            if (v is String) {
              final parsed = double.tryParse(v);
              if (parsed != null && parsed.isFinite) return parsed;
            }
          }
          return null;
        }

        final result = <String, double>{};
        final gas = pick(['gasThresholdPpm', 'GasThresholdPpm']);
        final temp = pick(['tempThresholdC', 'TempThresholdC']);
        final release = pick(['tempReleaseC', 'TempReleaseC']);
        if (gas != null && gas > 0) result['gasThresholdPpm'] = gas;
        if (temp != null && temp > 0) result['tempThresholdC'] = temp;
        if (release != null && release > 0) result['tempReleaseC'] = release;
        return result.isEmpty ? null : result;
      }
    } catch (e) {
      debugPrint('[REST] Bỏ qua /api/telemetry/thresholds: $e');
    }
    return null;
  }

  /// Kiểm tra trạng thái `/health` của Backend và đo độ trễ (ms)
  Future<({bool ok, int latencyMs, String message})> checkHealth() async {
    final sw = Stopwatch()..start();
    try {
      final resp = await _httpClient.get(AppConstants.healthUrl);
      sw.stop();
      if (resp.isOk) {
        final rawText = resp.bodyString?.trim();
        final summary = (rawText != null && rawText.isNotEmpty && rawText.length <= 48)
            ? rawText
            : 'HTTP ${resp.statusCode ?? 200} Healthy';
        return (
          ok: true,
          latencyMs: sw.elapsedMilliseconds,
          message: summary,
        );
      }
      return (
        ok: false,
        latencyMs: sw.elapsedMilliseconds,
        message: 'HTTP ${resp.statusCode ?? 'ERR'} — không phản hồi Healthy',
      );
    } catch (e) {
      sw.stop();
      return (
        ok: false,
        latencyMs: sw.elapsedMilliseconds,
        message: 'Không kết nối được Backend (${e.runtimeType})',
      );
    }
  }

  /// Kết nối lại khi người dùng thay đổi URL/IP Server trong Web/App
  Future<void> reconnectWithNewUrl() async {
    await stopConnection();
    _reconnectAttempt = 0;
    reconnectAttemptCount.value = 0;
    await startConnection();
  }

  /// Hủy đếm ngược hiện tại và thử kết nối lại ngay lập tức (nút "Thử ngay").
  Future<void> retryNow() async {
    _cancelReconnectTimers();
    if (_hubConnection == null) {
      _reconnectAttempt = 0;
      reconnectAttemptCount.value = 0;
      await startConnection();
      return;
    }
    await _connect();
  }

  void _cancelReconnectTimers() {
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _countdownTimer?.cancel();
    _countdownTimer = null;
    reconnectCountdownSec.value = 0;
  }

  /// Xử lý nhận gói tin Telemetry từ Backend (`ReceiveTelemetry`)
  void _handleTelemetry(List<Object?>? args) {
    if (args == null || args.isEmpty) return;
    try {
      final raw = args[0];
      if (raw is Map) {
        final telemetry =
            TelemetryModel.fromJson(Map<String, dynamic>.from(raw));
        if (telemetry.yoloConf > 0) {
          latestVisionConfidence.value = telemetry.yoloConf;
        }
        _telemetryController.add(telemetry);
        _checkAndTriggerAlarm(telemetry);
      }
    } catch (e) {
      debugPrint('[SignalR] Error parsing telemetry payload: $e');
    }
  }

  /// Xử lý nhận cảnh báo khẩn cấp từ Backend (`ReceiveAlert`)
  void _handleAlert(List<Object?>? args) {
    if (args == null || args.isEmpty) return;
    try {
      final raw = args[0];
      if (raw is! Map) return;
      final map = Map<String, dynamic>.from(raw);

      final triggerClass = (map['triggerClass'] as num?)?.toInt() ??
          (map['TriggerClass'] as num?)?.toInt() ??
          0;
      final sensorConf = (map['sensorConfidence'] as num?)?.toDouble() ??
          (map['SensorConfidence'] as num?)?.toDouble() ??
          0.0;
      final visionConf = (map['visionConfidence'] as num?)?.toDouble() ??
          (map['VisionConfidence'] as num?)?.toDouble();
      final msg = (map['message'] as String?) ??
          (map['Message'] as String?) ??
          'Cảnh báo nguy hiểm mức $triggerClass';
      final ts = TelemetryModel.parseTimestampFromMap(map) ?? DateTime.now();

      if (visionConf != null) {
        latestVisionConfidence.value = visionConf.clamp(0.0, 1.0);
      }

      _insertAlertLog(
        AlertLogModel(
          id: ts.millisecondsSinceEpoch.toString(),
          timestamp: ts,
          alertType: visionConf != null ? 'Cảnh báo Đa phương thức' : 'Cảnh báo AI',
          severity: triggerClass >= AppConstants.aiAlarmMinClass
              ? 'DANGER'
              : 'WARNING',
          value: 'Class $triggerClass (${(sensorConf * 100).toStringAsFixed(0)}%)',
          message: msg,
          level: triggerClass.clamp(0, 4),
        ),
      );

      if (triggerClass >= AppConstants.aiAlarmMinClass) {
        FcmService.triggerAlarm();
      }
    } catch (e) {
      debugPrint('[SignalR] Error parsing ReceiveAlert payload: $e');
    }
  }

  /// Kiểm tra điều kiện cháy / quá nhiệt / rò rỉ khí gas / CO từ TelemetryModel
  /// để kích hoạt còi cảnh báo. Không tự sinh AlertLog nội bộ trùng với `applyTelemetry`
  /// (tránh race condition ghi 2 dòng T0/T2 cùng 1 timestamp trên Nhật ký cảnh báo).
  void _checkAndTriggerAlarm(TelemetryModel telemetry) {
    final bool isFireDetected = telemetry.aiClass >= AppConstants.aiAlarmMinClass;
    final bool isOverHeat = telemetry.temp > AppConstants.tempAlarmThreshold;
    final bool isGasLeak = telemetry.gas > AppConstants.gasAlarmThreshold;
    final bool isCoHazard = telemetry.co > AppConstants.coAlarmThreshold;

    if (isFireDetected || isOverHeat || isGasLeak || isCoHazard) {
      debugPrint('🚨 [SignalR] CẢNH BÁO NGUY HIỂM! Kích hoạt còi báo động khẩn cấp!');
      FcmService.triggerAlarm();
    }
  }

  void _insertAlertLog(AlertLogModel log) {
    recentAlerts.insert(0, log);
    if (recentAlerts.length > 100) {
      recentAlerts.removeLast();
    }
  }

  /// Thực hiện bắt đầu kết nối
  Future<void> _connect() async {
    if (_isConnecting || _hubConnection == null) return;
    _cancelReconnectTimers();
    _isConnecting = true;
    isReconnecting.value = true;
    try {
      debugPrint('[SignalR] Connecting to ${AppConstants.signalrUrl}...');
      await _hubConnection!.start()?.timeout(
        const Duration(seconds: 6),
        onTimeout: () {
          throw TimeoutException('SignalR connect timeout');
        },
      );
      isConnected.value = true;
      isReconnecting.value = false;
      connectionError.value = null;
      _reconnectAttempt = 0;
      reconnectAttemptCount.value = 0;
      debugPrint('[SignalR] Connected successfully!');
    } catch (e) {
      debugPrint('[SignalR] Connection failed: $e');
      isConnected.value = false;
      isReconnecting.value = false;
      connectionError.value = e.toString();
      if (!_isStopping) {
        _scheduleReconnect();
      }
    } finally {
      _isConnecting = false;
    }
  }

  /// Thuật toán Exponential Backoff có đếm ngược từng giây: 3s -> 5s -> 10s -> 15s (D2)
  void _scheduleReconnect() {
    _cancelReconnectTimers();
    const delays = [3, 5, 10, 15];
    final delaySec = delays[
        _reconnectAttempt >= delays.length ? delays.length - 1 : _reconnectAttempt];
    _reconnectAttempt++;
    reconnectAttemptCount.value = _reconnectAttempt;
    reconnectCountdownSec.value = delaySec;

    debugPrint(
        '[SignalR] Reconnecting attempt #$_reconnectAttempt in ${delaySec}s...');

    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_isStopping) {
        timer.cancel();
        reconnectCountdownSec.value = 0;
        return;
      }
      final next = reconnectCountdownSec.value - 1;
      if (next <= 0) {
        timer.cancel();
        _countdownTimer = null;
        reconnectCountdownSec.value = 0;
        _connect();
      } else {
        reconnectCountdownSec.value = next;
      }
    });
  }

  /// Ngắt kết nối an toàn khi đóng ứng dụng
  Future<void> stopConnection() async {
    _isStopping = true;
    _cancelReconnectTimers();
    isReconnecting.value = false;
    try {
      await _hubConnection?.stop();
    } catch (_) {}
    _hubConnection = null;
    isConnected.value = false;
  }

  @override
  void onClose() {
    stopConnection();
    _telemetryController.close();
    super.onClose();
  }
}
