import 'telemetry_model.dart';

class AlertLogModel {
  final String id;
  final DateTime timestamp;
  final String alertType; // Nhiệt độ, Khí Gas, Khói, Cảnh báo AI
  final String severity;  // DANGER, WARNING, NORMAL
  final String value;     // ví dụ: "75 °C", "450 ppm", "Lửa thực tế"
  final String message;

  AlertLogModel({
    required this.id,
    required this.timestamp,
    required this.alertType,
    required this.severity,
    required this.value,
    required this.message,
  });

  factory AlertLogModel.fromJson(Map<String, dynamic> json) {
    return AlertLogModel(
      id: (json['id'] ?? '').toString(),
      timestamp: TelemetryModel.parseTimestampFromMap(json) ?? DateTime.now(),
      alertType: (json['alertType'] ?? 'Khác').toString(),
      severity: (json['severity'] ?? 'NORMAL').toString(),
      value: (json['value'] ?? '').toString(),
      message: (json['message'] ?? '').toString(),
    );
  }
}