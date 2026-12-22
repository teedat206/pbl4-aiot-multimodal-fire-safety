using System.Text.Json;
using System.Text.Json.Serialization;
using Pbl4.FireSafety.Domain.Enums;

namespace Pbl4.FireSafety.Application.DTOs;

/// <summary>
/// Data Transfer Object nhận payload từ MQTT topic pbl4/telemetry.
/// Schema khớp với Data Contract đã thống nhất giữa Edge và Backend.
/// </summary>
public record TelemetryPayloadDto
{
    /// <summary>Device ID của ESP32 gửi lên (VD: "esp32-cam-01").</summary>
    public string DeviceId { get; init; } = string.Empty;

    /// <summary>Chỉ số khói từ MQ-2 (0.0 - 1.0 normalized hoặc raw ADC).</summary>
    public float Smoke { get; init; }

    /// <summary>Nồng độ khí gas sinh hoạt (ppm).</summary>
    public float Gas { get; init; }

    /// <summary>Nồng độ khí độc CO (ppm).</summary>
    public float Co { get; init; }

    /// <summary>Nhiệt độ môi trường (°C).</summary>
    public float Temp { get; init; }

    /// <summary>Độ ẩm tương đối môi trường (%).</summary>
    public float Humidity { get; init; }

    /// <summary>Chỉ số chất lượng không khí (AQI).</summary>
    public float Aqi { get; init; }

    /// <summary>Timestamp UNIX (giây) từ thiết bị Edge (dùng để phát hiện gói tin trễ).</summary>
    public long? EdgeTimestamp { get; init; }

    /// <summary>Lưu các trường JSON đặt tên biến thể từ Edge (temp_c, humidity_pct, gas_smoke_ppm, co_ppm, aqi_ppm) để chuẩn hóa.</summary>
    [JsonExtensionData]
    public Dictionary<string, JsonElement>? ExtensionData { get; init; }

    /// <summary>
    /// Đầu vào khí gas chuẩn hóa cho mô hình Random Forest: Math.Max(gas_smoke_ppm, co_ppm).
    /// </summary>
    [JsonIgnore]
    public float MqGasPpm => Math.Max(Gas, Co);

    /// <summary>
    /// Chuẩn hóa các tên trường JSON từ Edge ESP32-S3 (temp_c, humidity_pct, gas_smoke_ppm, co_ppm, aqi_ppm)
    /// và các biến thể cũ về chuẩn chung của DTO.
    /// </summary>
    public TelemetryPayloadDto WithNormalizedAliases()
    {
        if (ExtensionData == null || ExtensionData.Count == 0)
        {
            return this;
        }

        return this with
        {
            Temp = Temp == 0f ? ReadFloatAlias("temp_c", "temperature") ?? Temp : Temp,
            Humidity = Humidity == 0f ? ReadFloatAlias("humidity_pct", "hum") ?? Humidity : Humidity,
            Gas = Gas == 0f ? ReadFloatAlias("gas_smoke_ppm", "mq_gas_ppm", "gas_ppm") ?? Gas : Gas,
            Smoke = Smoke == 0f ? ReadFloatAlias("smoke_ppm") ?? Smoke : Smoke,
            Co = Co == 0f ? ReadFloatAlias("co_ppm") ?? Co : Co,
            Aqi = Aqi == 0f ? ReadFloatAlias("aqi_ppm") ?? Aqi : Aqi
        };
    }

    private float? ReadFloatAlias(params string[] keys)
    {
        if (ExtensionData == null) return null;

        foreach (var key in keys)
        {
            if (ExtensionData.TryGetValue(key, out var elem) &&
                elem.ValueKind == JsonValueKind.Number &&
                elem.TryGetSingle(out var val))
            {
                return val;
            }
        }

        return null;
    }
}

/// <summary>
/// Data Transfer Object nhận kết quả phân tích thị giác từ AI Server qua MQTT topic pbl4/vision.
/// Quy ước yolo_class: 0 = None, 1 = Fire, 2 = Smoke; bbox_area chuẩn hóa 0.0 - 1.0.
/// </summary>
public record VisionPayloadDto
{
    /// <summary>Device ID đồng bộ với Edge &amp; Telemetry (VD: "esp32-s3-001").</summary>
    public string DeviceId { get; init; } = string.Empty;

    /// <summary>Chỉ số lớp YOLOv8 phát hiện được (0 = None, 1 = Fire, 2 = Smoke).</summary>
    public int YoloClass { get; init; }

    /// <summary>Nhãn hiển thị của yolo_class (None / Fire / Smoke).</summary>
    [JsonIgnore]
    public string YoloClassLabel => YoloVisionClassExtensions.ToDisplayLabel(YoloClass);

    /// <summary>Độ tin cậy YOLOv8 (0.0 - 1.0).</summary>
    public float YoloConf { get; init; }

    /// <summary>Tỷ lệ diện tích bounding box chuẩn hóa theo khung hình (0.0 - 1.0).</summary>
    public float BboxArea { get; init; }

    /// <summary>Cờ xác nhận có phát hiện đối tượng hay không.</summary>
    public bool Detected { get; init; }
}

/// <summary>
/// Payload chuẩn được SignalR broadcast xuống Flutter Web / Mobile App qua sự kiện ReceiveTelemetry.
/// Chỉ chứa dữ liệu thật (KHÔNG gửi riskScore).
/// </summary>
public record TelemetryBroadcastDto
{
    [JsonPropertyName("deviceId")]
    public string DeviceId { get; init; } = string.Empty;

    [JsonPropertyName("timestamp")]
    public string Timestamp { get; init; } = DateTimeOffset.Now.ToString("O");

    [JsonPropertyName("temperature")]
    public float Temperature { get; init; }

    [JsonPropertyName("humidity")]
    public float Humidity { get; init; }

    [JsonPropertyName("gasPpm")]
    public float GasPpm { get; init; }

    [JsonPropertyName("aiVisionStatus")]
    public string AiVisionStatus { get; init; } = "Không phát hiện lửa";

    [JsonPropertyName("statusLevel")]
    public string StatusLevel { get; init; } = "T0";

    [JsonPropertyName("decision")]
    public string Decision { get; init; } = "An toàn";

    /// <summary>Mã sự kiện duy nhất cho bản tin/cảnh báo hiện tại (khớp 1-1 với snapshotUrl và ReceiveAlert).</summary>
    [JsonPropertyName("eventId")]
    public string? EventId { get; init; }

    [JsonPropertyName("snapshotUrl")]
    public string? SnapshotUrl { get; init; }

    /// <summary>Thời điểm chụp ảnh snapshot (ISO-8601 có múi giờ địa phương); null nếu snapshotUrl là null.</summary>
    [JsonPropertyName("capturedAt")]
    public string? CapturedAt { get; init; }

    /// <summary>Mức cảnh báo gắn với ảnh snapshot ("T0".."T4"); null nếu không có ảnh.</summary>
    [JsonPropertyName("snapshotLevel")]
    public string? SnapshotLevel { get; init; }

    /// <summary>True nếu snapshot hiện tại là ảnh kiểm chứng T0 (AI thấy lửa/khói nhưng bị cổng Anti-False-Alarm chặn về T0).</summary>
    [JsonPropertyName("isFalseAlarmSnapshot")]
    public bool IsFalseAlarmSnapshot { get; init; }

    /// <summary>True khi thiết bị Edge mất tín hiệu (>10s không có telemetry mới); Webapp nên hiển thị offline.</summary>
    [JsonPropertyName("isStale")]
    public bool IsStale { get; init; }

    /// <summary>False khi thiết bị Edge đang offline/stale.</summary>
    [JsonPropertyName("deviceOnline")]
    public bool DeviceOnline { get; init; } = true;

    /// <summary>Ngưỡng khí gas thống nhất (ppm) đang áp dụng cho T2, dùng để Frontend vẽ đường tham chiếu đồng bộ.</summary>
    [JsonPropertyName("gasThresholdPpm")]
    public float GasThresholdPpm { get; init; } = 1000.0f;

    /// <summary>Ngưỡng nhiệt độ (°C) đang áp dụng cho T1, dùng để Frontend vẽ đường tham chiếu đồng bộ.</summary>
    [JsonPropertyName("tempThresholdC")]
    public float TempThresholdC { get; init; } = 40.0f;
}

/// <summary>
/// Ngưỡng cảnh báo đang hiệu lực tại Backend để Frontend (Flutter Web/Mobile) đồng bộ đường tham chiếu.
/// </summary>
public record ActiveThresholdsDto
{
    [JsonPropertyName("gasThresholdPpm")]
    public float GasThresholdPpm { get; init; } = 1000.0f;

    [JsonPropertyName("tempThresholdC")]
    public float TempThresholdC { get; init; } = 40.0f;

    [JsonPropertyName("tempReleaseC")]
    public float TempReleaseC { get; init; } = 38.0f;

    [JsonPropertyName("modelInputGasFormula")]
    public string ModelInputGasFormula { get; init; } = "max(gas_smoke_ppm, co_ppm)";
}

/// <summary>
/// Payload trạng thái cảnh báo (level 0-4) và kết quả Random Forest (0/1) publish lên MQTT topic pbl4/rf-status cho Edge (ESP32-S3-CAM).
/// </summary>
public record RfStatusPayloadDto
{
    [JsonPropertyName("device_id")]
    public string DeviceId { get; init; } = "esp32-s3-001";

    [JsonPropertyName("level")]
    public int Level { get; init; }

    [JsonPropertyName("rf_label")]
    public int RfLabel { get; init; }

    [JsonPropertyName("prob")]
    public float Prob { get; init; }
}
