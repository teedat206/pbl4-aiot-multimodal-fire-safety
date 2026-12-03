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

    /// <summary>Lưu các trường JSON đặt tên biến thể (VD: temp_c, humidity_pct, mq_gas_ppm) để chuẩn hóa.</summary>
    [JsonExtensionData]
    public Dictionary<string, JsonElement>? ExtensionData { get; init; }

    /// <summary>
    /// Chuẩn hóa các tên trường JSON biến thể từ firmware/simulator về chuẩn chung của DTO.
    /// </summary>
    public TelemetryPayloadDto WithNormalizedAliases()
    {
        if (ExtensionData == null || ExtensionData.Count == 0)
        {
            return this;
        }

        return this with
        {
            Temp = Temp == 0f ? ReadFloatAlias("temp_c") ?? Temp : Temp,
            Humidity = Humidity == 0f ? ReadFloatAlias("humidity_pct", "hum") ?? Humidity : Humidity,
            Gas = Gas == 0f ? ReadFloatAlias("mq_gas_ppm", "gas_ppm") ?? Gas : Gas,
            Smoke = Smoke == 0f ? ReadFloatAlias("smoke_ppm") ?? Smoke : Smoke,
            Co = Co == 0f ? ReadFloatAlias("co_ppm") ?? Co : Co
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
/// </summary>
public record VisionPayloadDto
{
    /// <summary>Device ID đồng bộ với Edge &amp; Telemetry (VD: "esp32-s3-001").</summary>
    public string DeviceId { get; init; } = string.Empty;

    /// <summary>Chỉ số lớp YOLOv8 phát hiện được (VD: 0 = Fire, 1 = Smoke).</summary>
    public int YoloClass { get; init; }

    /// <summary>Độ tin cậy YOLOv8 (0.0 - 1.0).</summary>
    public float YoloConf { get; init; }

    /// <summary>Diện tích bounding box đối tượng phát hiện (pixel²).</summary>
    public float BboxArea { get; init; }

    /// <summary>Cờ xác nhận có phát hiện đối tượng hay không.</summary>
    public bool Detected { get; init; }
}

/// <summary>
/// Payload được SignalR broadcast xuống Mobile App (ReceiveTelemetry).
/// Chứa đầy đủ thông tin cảm biến + kết quả phân loại AI.
/// </summary>
public record TelemetryBroadcastDto
{
    public string DeviceId { get; init; } = string.Empty;
    public float Smoke { get; init; }
    public float Gas { get; init; }
    public float Co { get; init; }
    public float Temp { get; init; }

    /// <summary>Kết quả phân loại từ Fusion Decision Matrix (0-4).</summary>
    public int Class { get; init; }

    /// <summary>Nhãn văn bản của Class để App hiển thị (VD: "Nguy hiểm cao").</summary>
    public string ClassLabel { get; init; } = string.Empty;

    public DateTime TimestampUtc { get; init; }
}
