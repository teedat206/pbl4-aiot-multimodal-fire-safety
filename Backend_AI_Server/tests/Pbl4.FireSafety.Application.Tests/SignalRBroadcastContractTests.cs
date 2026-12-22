using System.Text.Json;
using Pbl4.FireSafety.Application.Contracts.Services;
using Pbl4.FireSafety.Application.DTOs;
using Pbl4.FireSafety.Domain.Enums;
using Xunit;

namespace Pbl4.FireSafety.Application.Tests;

public class SignalRBroadcastContractTests
{
    private sealed class FakeFireSafetyHubService : IFireSafetyHubService
    {
        public TelemetryBroadcastDto? LastTelemetry { get; private set; }
        public AlertBroadcastDto? LastAlert { get; private set; }
        public int TelemetryCount { get; private set; }
        public int AlertCount { get; private set; }

        public Task BroadcastTelemetryAsync(TelemetryBroadcastDto payload, CancellationToken ct = default)
        {
            LastTelemetry = payload;
            TelemetryCount++;
            return Task.CompletedTask;
        }

        public Task BroadcastAlertAsync(AlertBroadcastDto alert, CancellationToken ct = default)
        {
            LastAlert = alert;
            AlertCount++;
            return Task.CompletedTask;
        }
    }

    [Fact]
    public async Task BroadcastTelemetryAsync_ShouldDeliverValidPayload()
    {
        // Arrange
        var fakeHub = new FakeFireSafetyHubService();
        var dto = new TelemetryBroadcastDto
        {
            DeviceId = "esp32-s3-001",
            Timestamp = DateTimeOffset.Now.ToString("O"),
            Temperature = 42.7f,
            Humidity = 59.0f,
            GasPpm = 118.0f,
            AiVisionStatus = "Không phát hiện lửa",
            StatusLevel = "T1",
            Decision = "Nhiệt độ 42,7 °C vượt mốc 40 °C",
            SnapshotUrl = "/api/snapshots/snap_20261218_143005_T1.jpg"
        };

        // Act
        await fakeHub.BroadcastTelemetryAsync(dto);
        var json = JsonSerializer.Serialize(dto);

        // Assert
        Assert.Equal(1, fakeHub.TelemetryCount);
        Assert.NotNull(fakeHub.LastTelemetry);
        Assert.Equal("esp32-s3-001", fakeHub.LastTelemetry.DeviceId);
        Assert.Equal("T1", fakeHub.LastTelemetry.StatusLevel);
        Assert.Equal(42.7f, fakeHub.LastTelemetry.Temperature);
        Assert.Equal("/api/snapshots/snap_20261218_143005_T1.jpg", fakeHub.LastTelemetry.SnapshotUrl);
        Assert.DoesNotContain("riskScore", json, StringComparison.OrdinalIgnoreCase);
        Assert.Contains("\"statusLevel\":\"T1\"", json);
        Assert.Contains("\"snapshotUrl\":\"/api/snapshots/snap_20261218_143005_T1.jpg\"", json);
        Assert.Contains("\"gasThresholdPpm\":1000", json);
        Assert.Contains("\"tempThresholdC\":40", json);
    }

    [Fact]
    public async Task BroadcastTelemetryAsync_T0Safe_HasNullSnapshotAndSafeDecision()
    {
        var fakeHub = new FakeFireSafetyHubService();
        var dto = new TelemetryBroadcastDto
        {
            DeviceId = "esp32-s3-001",
            Timestamp = DateTimeOffset.Now.ToString("O"),
            Temperature = 27.6f,
            Humidity = 54.8f,
            GasPpm = 280.0f,
            AiVisionStatus = "Không phát hiện lửa",
            StatusLevel = "T0",
            Decision = "An toàn",
            SnapshotUrl = null,
            GasThresholdPpm = 1000.0f,
            TempThresholdC = 40.0f
        };

        await fakeHub.BroadcastTelemetryAsync(dto);

        Assert.Equal("T0", fakeHub.LastTelemetry?.StatusLevel);
        Assert.Equal("An toàn", fakeHub.LastTelemetry?.Decision);
        Assert.Null(fakeHub.LastTelemetry?.SnapshotUrl);
        Assert.Equal(1000.0f, fakeHub.LastTelemetry?.GasThresholdPpm);
    }

    [Fact]
    public async Task BroadcastAlertAsync_ShouldDeliverHighPriorityAlertPayload()
    {
        // Arrange
        var fakeHub = new FakeFireSafetyHubService();
        var alertDto = new AlertBroadcastDto
        {
            AlertId = 101,
            EventId = "evt_esp32-cam-01_20261222160000_abc123",
            DeviceId = "esp32-cam-01",
            StatusLevel = "T4",
            TriggerClass = FireRiskClass.FireConfirmed,
            SensorConfidence = 0.95f,
            VisionConfidence = 0.98f,
            Message = "Phát hiện lửa và khói đồng thời từ camera và cảm biến",
            SnapshotUrl = "/api/snapshots/snap_20261222_160000_T4.jpg",
            CapturedAt = "2026-12-22T16:00:00+07:00",
            TimestampUtc = DateTime.UtcNow
        };

        // Act
        await fakeHub.BroadcastAlertAsync(alertDto);
        var json = JsonSerializer.Serialize(alertDto);

        // Assert
        Assert.Equal(1, fakeHub.AlertCount);
        Assert.NotNull(fakeHub.LastAlert);
        Assert.Equal(101, fakeHub.LastAlert.AlertId);
        Assert.Equal("evt_esp32-cam-01_20261222160000_abc123", fakeHub.LastAlert.EventId);
        Assert.Equal("T4", fakeHub.LastAlert.StatusLevel);
        Assert.Equal("esp32-cam-01", fakeHub.LastAlert.DeviceId);
        Assert.Equal(FireRiskClass.FireConfirmed, fakeHub.LastAlert.TriggerClass);
        Assert.Equal(0.98f, fakeHub.LastAlert.VisionConfidence);
        Assert.Contains("\"eventId\":\"evt_esp32-cam-01_20261222160000_abc123\"", json);
        Assert.Contains("\"statusLevel\":\"T4\"", json);
        Assert.Contains("\"snapshotUrl\":\"/api/snapshots/snap_20261222_160000_T4.jpg\"", json);
        using var parsed = JsonDocument.Parse(json);
        Assert.Equal("2026-12-22T16:00:00+07:00", parsed.RootElement.GetProperty("capturedAt").GetString());
    }

    [Theory]
    [InlineData(FireRiskClass.Safe, false)]
    [InlineData(FireRiskClass.LowRisk, false)]
    [InlineData(FireRiskClass.MediumRisk, false)]
    [InlineData(FireRiskClass.HighRisk, true)]
    [InlineData(FireRiskClass.FireConfirmed, true)]
    public void FusionResult_IsAlertTriggered_ShouldMatchThreshold(FireRiskClass riskClass, bool expectedAlert)
    {
        // Arrange
        var fusion = new FusionResult
        {
            FinalClass = riskClass,
            FinalConfidence = 0.9f,
            ClassLabel = riskClass.ToString(),
            Explanation = "Test"
        };

        // Assert
        Assert.Equal(expectedAlert, fusion.IsAlertTriggered);
    }
}
