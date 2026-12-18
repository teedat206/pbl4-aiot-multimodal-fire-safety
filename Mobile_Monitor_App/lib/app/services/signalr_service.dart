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
  DateTime? _lastAlertLogTime;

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
    });

    _hubConnection!.onreconnected(({String? connectionId}) {
      debugPrint('[SignalR] Reconnected successfully with ID: $connectionId');
      isConnected.value = true;
      connectionError.value = null;
      _reconnectAttempt = 0;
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

  /// Kết nối lại khi người dùng thay đổi URL/IP Server trong Web/App
  Future<void> reconnectWithNewUrl() async {
    await stopConnection();
    _reconnectAttempt = 0;
    await startConnection();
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
  void _checkAndTriggerAlarm(TelemetryModel telemetry) {
    final bool isFireDetected = telemetry.aiClass >= AppConstants.aiAlarmMinClass;
    final bool isOverHeat = telemetry.temp > AppConstants.tempAlarmThreshold;
    final bool isGasLeak = telemetry.gas > AppConstants.gasAlarmThreshold;
    final bool isCoHazard = telemetry.co > AppConstants.coAlarmThreshold;

    if (isFireDetected || isOverHeat || isGasLeak || isCoHazard) {
      debugPrint('🚨 [SignalR] CẢNH BÁO NGUY HIỂM! Kích hoạt còi báo động khẩn cấp!');
      FcmService.triggerAlarm();
      _recordAlert(telemetry, isFireDetected, isOverHeat, isGasLeak, isCoHazard);
    }
  }

  void _recordAlert(
    TelemetryModel telemetry,
    bool isFireDetected,
    bool isOverHeat,
    bool isGasLeak,
    bool isCoHazard,
  ) {
    final now = DateTime.now();
    if (_lastAlertLogTime != null &&
        now.difference(_lastAlertLogTime!).inSeconds < 10) {
      return;
    }
    _lastAlertLogTime = now;

    String alertType = 'Hệ thống';
    String value = '';
    String message = 'Phát hiện chỉ số vượt ngưỡng an toàn';

    if (isFireDetected) {
      alertType = 'Cảnh báo AI';
      value = 'Class ${telemetry.aiClass}';
      message = telemetry.classLabel.isNotEmpty
          ? '${telemetry.classLabel} (YOLO: ${telemetry.yoloClassLabel})'
          : 'AI phát hiện nguy cơ cháy cấp độ ${telemetry.aiClass}';
    } else if (isOverHeat) {
      alertType = 'Nhiệt độ';
      value = '${telemetry.temp.toStringAsFixed(1)} °C';
      message =
          'Nhiệt độ vượt ngưỡng ${AppConstants.tempAlarmThreshold.toInt()} °C';
    } else if (isGasLeak) {
      alertType = 'Khí Gas';
      value = '${telemetry.gas.toStringAsFixed(0)} ppm';
      message =
          'Nồng độ khí Gas vượt ngưỡng ${AppConstants.gasAlarmThreshold.toInt()} ppm';
    } else if (isCoHazard) {
      alertType = 'Khí CO';
      value = '${telemetry.co.toStringAsFixed(1)} ppm';
      message =
          'Nồng độ khí CO vượt ngưỡng ${AppConstants.coAlarmThreshold.toInt()} ppm';
    }

    _insertAlertLog(
      AlertLogModel(
        id: now.millisecondsSinceEpoch.toString(),
        timestamp: now,
        alertType: alertType,
        severity: 'DANGER',
        value: value,
        message: message,
      ),
    );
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
    _isConnecting = true;
    try {
      debugPrint('[SignalR] Connecting to ${AppConstants.signalrUrl}...');
      await _hubConnection!.start()?.timeout(
        const Duration(seconds: 6),
        onTimeout: () {
          throw TimeoutException('SignalR connect timeout');
        },
      );
      isConnected.value = true;
      connectionError.value = null;
      _reconnectAttempt = 0;
      debugPrint('[SignalR] Connected successfully!');
    } catch (e) {
      debugPrint('[SignalR] Connection failed: $e');
      isConnected.value = false;
      connectionError.value = e.toString();
      if (!_isStopping) {
        _scheduleReconnect();
      }
    } finally {
      _isConnecting = false;
    }
  }

  /// Thuật toán Exponential Backoff: Thử lại sau 3s -> 5s -> 10s -> 15s (khi offline)
  void _scheduleReconnect() {
    _reconnectTimer?.cancel();
    const delays = [3000, 5000, 10000, 15000];
    final delay = delays[
        _reconnectAttempt >= delays.length ? delays.length - 1 : _reconnectAttempt];
    _reconnectAttempt++;

    debugPrint(
        '[SignalR] Reconnecting attempt #$_reconnectAttempt in ${delay ~/ 1000}s...');

    _reconnectTimer = Timer(Duration(milliseconds: delay), () {
      if (!_isStopping) {
        _connect();
      }
    });
  }

  /// Ngắt kết nối an toàn khi đóng ứng dụng
  Future<void> stopConnection() async {
    _isStopping = true;
    _reconnectTimer?.cancel();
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
