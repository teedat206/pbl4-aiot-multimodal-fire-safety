/// Ánh xạ payload JSON từ C# Backend SignalR Hub.
///
/// Schema: {"smoke": 0.85, "gas": 300, "co": 150, "temp": 38, "class": 2}
class TelemetryModel {
  final double smoke;
  final double gas;
  final double co;
  final double temp;
  final int aiClass;

  const TelemetryModel({
    required this.smoke,
    required this.gas,
    required this.co,
    required this.temp,
    required this.aiClass,
  });

  factory TelemetryModel.fromJson(Map<String, dynamic> json) {
    return TelemetryModel(
      smoke: (json['smoke'] as num?)?.toDouble() ?? 0.0,
      gas: (json['gas'] as num?)?.toDouble() ?? 0.0,
      co: (json['co'] as num?)?.toDouble() ?? 0.0,
      temp: (json['temp'] as num?)?.toDouble() ?? 0.0,
      aiClass: (json['class'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toJson() => {
        'smoke': smoke,
        'gas': gas,
        'co': co,
        'temp': temp,
        'class': aiClass,
      };

  @override
  String toString() =>
      'Telemetry(temp: $temp, smoke: $smoke, gas: $gas, co: $co, class: $aiClass)';
}
