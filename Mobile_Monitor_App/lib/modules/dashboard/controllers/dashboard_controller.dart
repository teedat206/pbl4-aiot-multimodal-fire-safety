import 'dart:async';
import 'dart:math';
import 'package:fl_chart/fl_chart.dart';
import 'package:get/get.dart';
import '../../../app/data/models/telemetry_model.dart';
import '../../../app/services/fcm_service.dart';
import '../../../app/services/signalr_service.dart';
import '../../../core/constants/app_constants.dart';

enum MetricType { all, temp, gas, smoke, co }

enum AiSensitivityMode { high, standard, cooking }

class DashboardController extends GetxController {
  // ─── Service dependency ──────────────────────────────────────────
  SignalRService? _signalRService;
  StreamSubscription<TelemetryModel>? _telemetrySubscription;

  // ─── Reactive sensor values ──────────────────────────────────────
  final temperature = 28.5.obs;
  final humidity = 68.0.obs;
  final gasLevel = 120.0.obs;
  final smokeLevel = 45.0.obs;
  final coLevel = 12.4.obs;
  final currentAiClass = 0.obs;

  // ─── Quick controls & server settings ────────────────────────────
  final selectedMetric = MetricType.all.obs;
  final selectedAiMode = AiSensitivityMode.standard.obs;
  final isCameraRunning = true.obs;
  final cameraRefreshCounter = 0.obs;
  final serverHost = AppConstants.activeHost.obs;

  // ─── FIFO Queues for chart (max 60 points cho từng biến) ──────────
  static const int maxDataPoints = 60;
  final tempChartData = <FlSpot>[].obs;
  final gasChartData = <FlSpot>[].obs;
  final smokeChartData = <FlSpot>[].obs;
  final coChartData = <FlSpot>[].obs;

  double _timeCounter = 0;
  Timer? _mockTimer;
  final Random _random = Random();
  final _fallbackConnected = false.obs;

  // ─── Connection & alarm status ───────────────────────────────────
  RxBool get isConnected => _signalRService?.isConnected ?? _fallbackConnected;
  RxBool get isAlarmPlaying => FcmService.isAlarmPlaying;

  String get cameraUrl {
    final base = AppConstants.cameraStreamUrl;
    final rev = cameraRefreshCounter.value;
    return rev == 0 ? base : '$base?r=$rev';
  }

  @override
  void onInit() {
    super.onInit();
    _initMockChartData();

    if (Get.isRegistered<SignalRService>()) {
      _signalRService = Get.find<SignalRService>();
      _subscribeToTelemetry();
    }

    _startMockDataTimer();
  }

  @override
  void onClose() {
    _mockTimer?.cancel();
    _telemetrySubscription?.cancel();
    super.onClose();
  }

  void _subscribeToTelemetry() {
    _telemetrySubscription?.cancel();
    _telemetrySubscription = _signalRService!.telemetryStream.listen((telemetry) {
      _mockTimer?.cancel();
      applyTelemetry(telemetry);
    });
  }

  /// Cập nhật dữ liệu cảm biến và đẩy vào 4 hàng đợi FIFO (tối đa 60 điểm)
  void applyTelemetry(TelemetryModel telemetry) {
    temperature.value = telemetry.temp;
    gasLevel.value = telemetry.gas;
    smokeLevel.value = telemetry.smoke;
    coLevel.value = telemetry.co;
    currentAiClass.value = telemetry.aiClass;

    _timeCounter++;
    _pushToFifo(tempChartData, telemetry.temp);
    _pushToFifo(gasChartData, telemetry.gas);
    _pushToFifo(smokeChartData, telemetry.smoke);
    _pushToFifo(coChartData, telemetry.co);
  }

  /// Thuật toán FIFO: Giới hạn tối đa 60 điểm, xóa điểm cũ nhất khi đầy
  void _pushToFifo(RxList<FlSpot> queue, double value) {
    queue.add(FlSpot(_timeCounter, value));
    if (queue.length > maxDataPoints) {
      queue.removeAt(0);
    }
  }

  void setFilter(MetricType type) {
    selectedMetric.value = type;
  }

  void setAiMode(AiSensitivityMode mode) {
    selectedAiMode.value = mode;
  }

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

  Future<void> testAlarm() async {
    await FcmService.triggerAlarm();
  }

  Future<void> stopAlarm() async {
    await FcmService.stopAlarm();
  }

  Future<void> updateServerHost(String newHost) async {
    final trimmed = newHost.trim();
    AppConstants.customHost = trimmed.isEmpty ? null : trimmed;
    serverHost.value = AppConstants.activeHost;
    cameraRefreshCounter.value++;
    await _signalRService?.reconnectWithNewUrl();
  }

  // ─── KHỞI TẠO VÀ TỰ ĐỘNG SINH DỮ LIỆU ẢO ─────────────────────────
  void _initMockChartData() {
    _timeCounter = 60;

    tempChartData.assignAll(
      List.generate(7, (i) => FlSpot(i * 10, 27.0 + (i * 0.25))),
    );

    gasChartData.assignAll(const [
      FlSpot(0, 50),
      FlSpot(10, 75),
      FlSpot(20, 90),
      FlSpot(30, 105),
      FlSpot(40, 112),
      FlSpot(50, 118),
      FlSpot(60, 120),
    ]);

    smokeChartData.assignAll(
      List.generate(7, (i) => FlSpot(i * 10, 32.0 + (i * 2.1))),
    );

    coChartData.assignAll(
      List.generate(7, (i) => FlSpot(i * 10, 8.5 + (i * 0.65))),
    );
  }

  /// Giả lập dữ liệu nhảy số tự động mỗi 2 giây nếu chưa có dữ liệu SignalR
  void _startMockDataTimer() {
    _mockTimer?.cancel();
    _mockTimer = Timer.periodic(const Duration(seconds: 2), (timer) {
      if (!isConnected.value) {
        final double newTemp = 28.0 + (_random.nextDouble() * 1.2);
        final double newGas = 115.0 + (_random.nextDouble() * 10.0);
        final double newSmoke = 42.0 + (_random.nextDouble() * 6.0);
        final double newCo = 11.8 + (_random.nextDouble() * 1.2);

        temperature.value = newTemp;
        gasLevel.value = newGas;
        smokeLevel.value = newSmoke;
        coLevel.value = newCo;

        _timeCounter++;
        _pushToFifo(tempChartData, newTemp);
        _pushToFifo(gasChartData, newGas);
        _pushToFifo(smokeChartData, newSmoke);
        _pushToFifo(coChartData, newCo);
      }
    });
  }
}
