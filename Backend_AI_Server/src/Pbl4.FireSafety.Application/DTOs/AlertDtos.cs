using System.Text.Json.Serialization;
using Pbl4.FireSafety.Domain.Enums;

namespace Pbl4.FireSafety.Application.DTOs;

/// <summary>
/// Payload cảnh báo được Backend gửi lên cho Flutter Web / Mobile App
/// qua SignalR (ReceiveAlert) và FCM (High Priority).
/// </summary>
public record AlertBroadcastDto
{
    public long AlertId { get; init; }

    /// <summary>Mã sự kiện duy nhất khớp 1-1 giữa ReceiveAlert, ReceiveTelemetry và ảnh snapshot vừa chụp.</summary>
    [JsonPropertyName("eventId")]
    public string EventId { get; init; } = string.Empty;

    public string DeviceId { get; init; } = string.Empty;

    /// <summary>Cấp độ cảnh báo chuẩn hóa ("T1".."T4").</summary>
    [JsonPropertyName("statusLevel")]
    public string StatusLevel { get; init; } = "T3";

    public FireRiskClass TriggerClass { get; init; }
    public float SensorConfidence { get; init; }
    public float? VisionConfidence { get; init; }
    public string Message { get; init; } = string.Empty;

    /// <summary>Đường dẫn ảnh snapshot proxy (/api/snapshots/...) khớp đúng sự kiện này; null nếu chưa chụp hoặc không có ảnh.</summary>
    [JsonPropertyName("snapshotUrl")]
    public string? SnapshotUrl { get; init; }

    /// <summary>Thời điểm chụp ảnh snapshot (ISO-8601 có múi giờ địa phương); null nếu không có ảnh.</summary>
    [JsonPropertyName("capturedAt")]
    public string? CapturedAt { get; init; }

    public DateTime TimestampUtc { get; init; }
}
