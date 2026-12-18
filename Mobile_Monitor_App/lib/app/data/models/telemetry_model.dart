/// Ánh xạ payload JSON từ C# Backend SignalR Hub (`ReceiveTelemetry`) hoặc REST `/api/telemetry/*`.
///
/// Hỗ trợ cả schema cũ (`smoke, gas, co, temp, class`), schema đa phương thức (`yoloClass, yoloConf, bboxArea`),
/// và schema chuẩn realtime mới từ Backend .NET:
/// (`deviceId, timestamp, temperature, humidity, gasPpm, aiVisionStatus, statusLevel, decision, snapshotUrl`).
class TelemetryModel {
  final String deviceId;
  final double smoke;
  final double gas;
  final double co;
  final double temp;
  final double humidity;
  final double aqi;
  final int aiClass;
  final String statusLevel;
  final String classLabel;
  final int yoloClass;
  final String yoloClassLabel;
  final String aiVisionStatus;
  final double yoloConf;
  final double bboxArea;
  final String decision;
  final double? gasThresholdPpm;
  final double? tempThresholdC;
  final String? snapshotUrl;
  final String? snapshotBase64;
  final DateTime? timestampUtc;

  const TelemetryModel({
    this.deviceId = 'esp32-s3-001',
    required this.smoke,
    required this.gas,
    required this.co,
    required this.temp,
    this.humidity = 0.0,
    this.aqi = 0.0,
    required this.aiClass,
    this.statusLevel = '',
    this.classLabel = '',
    this.yoloClass = 0,
    this.yoloClassLabel = 'None',
    this.aiVisionStatus = '',
    this.yoloConf = 0.0,
    this.bboxArea = 0.0,
    this.decision = '',
    this.gasThresholdPpm,
    this.tempThresholdC,
    this.snapshotUrl,
    this.snapshotBase64,
    this.timestampUtc,
  });

  static double? _readNullableDouble(
    Map<String, dynamic> json,
    List<String> keys,
  ) {
    for (final k in keys) {
      final v = json[k];
      if (v is num && v.isFinite) return v.toDouble();
      if (v is String) {
        final parsed = double.tryParse(v);
        if (parsed != null && parsed.isFinite) return parsed;
      }
    }
    return null;
  }

  static double _readDouble(
    Map<String, dynamic> json,
    List<String> keys, {
    double fallback = 0.0,
  }) {
    for (final k in keys) {
      final v = json[k];
      if (v is num && v.isFinite) return v.toDouble();
      if (v is String) {
        final parsed = double.tryParse(v);
        if (parsed != null && parsed.isFinite) return parsed;
      }
    }
    return fallback;
  }

  static int _readInt(
    Map<String, dynamic> json,
    List<String> keys, {
    int fallback = 0,
  }) {
    for (final k in keys) {
      final v = json[k];
      if (v is num) return v.toInt();
      if (v is String) {
        final parsed = int.tryParse(v);
        if (parsed != null) return parsed;
      }
    }
    return fallback;
  }

  static String? _readString(Map<String, dynamic> json, List<String> keys) {
    for (final k in keys) {
      final v = json[k];
      if (v is String && v.trim().isNotEmpty) return v.trim();
    }
    return null;
  }

  /// Các khóa thời gian có thể gặp từ Backend .NET / SignalR / REST / Edge
  static const List<String> _timestampKeys = [
    'timestampUtc',
    'timestamp_utc',
    'TimestampUtc',
    'timestamp',
    'Timestamp',
    'edgeTimestamp',
    'edge_timestamp',
    'EdgeTimestamp',
    'ts',
    'time',
  ];

  /// Parse linh hoạt timestamp từ payload Backend về giờ địa phương (UTC+7 tại VN):
  /// - Chuỗi ISO-8601 có `Z` / offset (`+07:00`) hoặc KHÔNG có `Z` (mặc định coi là UTC từ .NET)
  /// - Unix timestamp dạng số hoặc chuỗi số (giây, mili-giây hoặc micro-giây)
  /// Trả về `null` nếu thiếu hoặc sai định dạng để caller fallback sang `DateTime.now()`.
  static DateTime? parseTimestamp(
    dynamic raw, {
    bool assumeUtcIfNoZone = true,
  }) {
    if (raw == null) return null;

    DateTime? parsed;
    if (raw is DateTime) {
      parsed = raw.isUtc ? raw.toLocal() : raw;
    } else if (raw is num) {
      parsed = _parseUnixEpoch(raw.toDouble());
    } else if (raw is String) {
      final trimmed = raw.trim();
      if (trimmed.isEmpty) return null;

      final numeric = double.tryParse(trimmed);
      if (numeric != null) {
        parsed = _parseUnixEpoch(numeric);
      } else {
        // Chuẩn hóa khoảng trắng giữa ngày & giờ (vd "2026-12-18 06:04:24")
        final normalized = RegExp(r'^\d{4}-\d{2}-\d{2} \d{2}:\d{2}')
                .hasMatch(trimmed)
            ? trimmed.replaceFirst(' ', 'T')
            : trimmed;
        final hasExplicitZone =
            RegExp(r'(?:[Zz]|[+-]\d{2}:?\d{2})$').hasMatch(normalized);
        final isoCandidate = (!hasExplicitZone && assumeUtcIfNoZone)
            ? '${normalized}Z'
            : normalized;
        parsed = DateTime.tryParse(isoCandidate)?.toLocal();
      }
    }

    if (parsed == null || parsed.year < 2000 || parsed.year > 2100) {
      return null;
    }
    return parsed;
  }

  static DateTime? _parseUnixEpoch(double value) {
    if (!value.isFinite || value <= 0) return null;
    if (value >= 1e14) {
      return DateTime.fromMicrosecondsSinceEpoch(value.round(), isUtc: true)
          .toLocal();
    }
    if (value >= 1e11) {
      return DateTime.fromMillisecondsSinceEpoch(value.round(), isUtc: true)
          .toLocal();
    }
    if (value >= 1e9) {
      return DateTime.fromMillisecondsSinceEpoch(
        (value * 1000).round(),
        isUtc: true,
      ).toLocal();
    }
    return null;
  }

  /// Trích xuất và parse trường timestamp đầu tiên hợp lệ trong JSON map.
  static DateTime? parseTimestampFromMap(Map<String, dynamic> json) {
    for (final key in _timestampKeys) {
      if (!json.containsKey(key)) continue;
      final parsed = parseTimestamp(json[key], assumeUtcIfNoZone: true);
      if (parsed != null) return parsed;
    }
    return null;
  }

  static String defaultYoloLabel(int yoloClass) {
    switch (yoloClass) {
      case 1:
        return 'Fire';
      case 2:
        return 'Smoke';
      default:
        return 'None';
    }
  }

  /// Parse mức cảnh báo dạng số (`0..4`) hoặc chuỗi (`"T0"`..`"T4"`, `"T1 - Nhiệt cao"`).
  static int parseStatusLevel(dynamic raw, {int fallback = 0}) {
    if (raw == null) return fallback;
    if (raw is num) return raw.toInt().clamp(0, 4);
    if (raw is String) {
      final trimmed = raw.trim();
      final match = RegExp(r'^[Tt]?([0-4])\b').firstMatch(trimmed);
      if (match != null) {
        return int.parse(match.group(1)!);
      }
      final parsed = int.tryParse(trimmed);
      if (parsed != null) return parsed.clamp(0, 4);
    }
    return fallback;
  }

  /// Suy ra mã `yoloClass` (0: None, 1: Fire, 2: Smoke) khi Backend chỉ gửi chuỗi `aiVisionStatus`.
  static int inferYoloClassFromStatus(String status) {
    final lower = status.toLowerCase();
    if (lower.isEmpty ||
        lower.contains('không') ||
        lower.contains('khong') ||
        lower.contains('none') ||
        lower.contains('an toàn')) {
      return 0;
    }
    if (lower.contains('lửa') || lower.contains('lua') || lower.contains('fire')) {
      return 1;
    }
    if (lower.contains('khói') || lower.contains('khoi') || lower.contains('smoke')) {
      return 2;
    }
    return 0;
  }

  factory TelemetryModel.fromJson(Map<String, dynamic> json) {
    final rawAiVisionStatus = _readString(
          json,
          ['aiVisionStatus', 'AiVisionStatus', 'ai_vision_status'],
        ) ??
        '';

    final bool hasExplicitYoloClass = json.containsKey('yoloClass') ||
        json.containsKey('yolo_class') ||
        json.containsKey('YoloClass');
    final parsedYoloClass = hasExplicitYoloClass
        ? _readInt(json, ['yoloClass', 'yolo_class', 'YoloClass'])
        : inferYoloClassFromStatus(rawAiVisionStatus);

    final parsedYoloLabel = _readString(
          json,
          [
            'aiVisionStatus',
            'AiVisionStatus',
            'yoloClassLabel',
            'yolo_class_label',
            'YoloClassLabel',
          ],
        ) ??
        defaultYoloLabel(parsedYoloClass);

    final rawStatusLevel = json['statusLevel'] ??
        json['StatusLevel'] ??
        json['status_level'] ??
        json['class'] ??
        json['Class'] ??
        json['aiClass'] ??
        json['riskClass'];
    final parsedAiClass = parseStatusLevel(rawStatusLevel);
    final parsedStatusLevel = _readString(
          json,
          ['statusLevel', 'StatusLevel', 'status_level'],
        ) ??
        'T$parsedAiClass';

    final parsedDecision = _readString(
          json,
          ['decision', 'Decision', 'reason', 'Reason'],
        ) ??
        '';

    final parsedTimestamp = parseTimestampFromMap(json);

    return TelemetryModel(
      deviceId: _readString(json, ['deviceId', 'device_id', 'DeviceId']) ??
          'esp32-s3-001',
      smoke: _readDouble(json, ['smoke', 'Smoke', 'smoke_ppm']),
      gas: _readDouble(
        json,
        [
          'gasPpm',
          'GasPpm',
          'gas_ppm',
          'gas',
          'Gas',
          'gas_smoke_ppm',
          'mq_gas_ppm',
        ],
      ),
      co: _readDouble(json, ['co', 'Co', 'CO', 'co_ppm']),
      temp: _readDouble(
        json,
        ['temperature', 'Temperature', 'temp', 'Temp', 'temp_c'],
      ),
      humidity: _readDouble(
        json,
        ['humidity', 'Humidity', 'humidity_pct', 'hum'],
      ),
      aqi: _readDouble(json, ['aqi', 'Aqi', 'aqi_ppm']),
      aiClass: parsedAiClass,
      statusLevel: parsedStatusLevel,
      classLabel: _readString(json, ['classLabel', 'ClassLabel']) ?? '',
      yoloClass: parsedYoloClass,
      yoloClassLabel: parsedYoloLabel,
      aiVisionStatus: rawAiVisionStatus,
      yoloConf: _readDouble(json, ['yoloConf', 'yolo_conf', 'YoloConf'])
          .clamp(0.0, 1.0),
      bboxArea: _readDouble(json, ['bboxArea', 'bbox_area', 'BboxArea'])
          .clamp(0.0, 1.0),
      decision: parsedDecision,
      gasThresholdPpm: _readNullableDouble(
        json,
        ['gasThresholdPpm', 'GasThresholdPpm', 'gas_threshold_ppm'],
      ),
      tempThresholdC: _readNullableDouble(
        json,
        ['tempThresholdC', 'TempThresholdC', 'temp_threshold_c'],
      ),
      snapshotUrl: _readString(
        json,
        ['snapshotUrl', 'SnapshotUrl', 'snapshot_url', 'imageUrl', 'image_url'],
      ),
      snapshotBase64: _readString(
        json,
        ['snapshotBase64', 'snapshot_base64', 'imageBase64', 'image_base64'],
      ),
      timestampUtc: parsedTimestamp,
    );
  }

  Map<String, dynamic> toJson() => {
        'deviceId': deviceId,
        'smoke': smoke,
        'gas': gas,
        'co': co,
        'temp': temp,
        'humidity': humidity,
        'aqi': aqi,
        'class': aiClass,
        'classLabel': classLabel,
        'yoloClass': yoloClass,
        'yoloClassLabel': yoloClassLabel,
        'yoloConf': yoloConf,
        'bboxArea': bboxArea,
      };

  @override
  String toString() =>
      'Telemetry(device: $deviceId, temp: $temp, hum: $humidity, gas: $gas, co: $co, class: $aiClass, yolo: $yoloClass($yoloConf))';
}
