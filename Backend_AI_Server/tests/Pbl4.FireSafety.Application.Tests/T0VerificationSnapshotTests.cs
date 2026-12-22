using System.Text.Json;
using Pbl4.FireSafety.Application.Contracts.Services;
using Pbl4.FireSafety.Application.DTOs;
using Pbl4.FireSafety.Application.Features.Decision;
using Pbl4.FireSafety.Domain.Enums;
using Xunit;

namespace Pbl4.FireSafety.Application.Tests;

public class T0VerificationSnapshotTests
{
    private sealed record CaptureCall(string Level, bool UseAnnotated, int? ExpectedClass);

    private sealed class FakeAiSnapshotClient : IAiSnapshotClient
    {
        public List<CaptureCall> Calls { get; } = [];
        public Func<string, bool, int?, Task<string?>> Handler { get; set; } =
            (level, _, _) => Task.FromResult<string?>($"snap_20261222_163600_{level}.jpg");

        public Task<string?> CaptureSnapshotAsync(
            string level,
            bool useAnnotated,
            int? expectedClass = null,
            CancellationToken ct = default)
        {
            Calls.Add(new CaptureCall(level, useAnnotated, expectedClass));
            return Handler(level, useAnnotated, expectedClass);
        }
    }

    [Fact]
    public async Task AntiFalseAlarm_T0WithYoloFire_KeepsLevelZero_NoAlert_ButCapturesT0VerificationSnapshot()
    {
        // Arrange: T < 40°C, Gas < 1000 ppm, yolo_class = 1 (Fire), yolo_conf = 0.82
        var evalResult = RfAlertLevelEvaluator.EvaluateWithDetail(
            rfPredictedLevel: 0,
            fusionClass: FireRiskClass.HighRisk,
            yoloClass: (int)YoloVisionClass.Fire,
            visionDetected: true,
            yoloConf: 0.82f,
            tempC: 25.4f,
            mqGasPpm: 288.0f);

        Assert.Equal(0, evalResult.Level);
        Assert.Equal(0, evalResult.RfLabel);
        Assert.True(evalResult.IsAntiFalseAlarmTriggered);
        Assert.False(evalResult.Level >= 3); // Không phát ReceiveAlert, không ghi AlertEvent T3/T4

        var fakeClient = new FakeAiSnapshotClient();
        var coordinator = new SnapshotCaptureCoordinator();
        var now = new DateTime(2026, 12, 22, 9, 36, 0, DateTimeKind.Utc);

        // Act
        var snap = await coordinator.ResolveAsync(
            fakeClient,
            deviceId: "esp32-s3-001",
            level: evalResult.Level,
            statusLevel: "T0",
            visionDetected: true,
            yoloClass: 1,
            yoloConf: 0.82f,
            minVerificationConf: 0.50f,
            alertEventId: null,
            eventIdFactory: (dev, utc) => $"evt_{dev}_{utc:yyyyMMddHHmmss}_t0",
            utcNow: now);

        var telemetryDto = new TelemetryBroadcastDto
        {
            DeviceId = "esp32-s3-001",
            Timestamp = "2026-12-22T16:36:00+07:00",
            Temperature = 25.4f,
            Humidity = 71.3f,
            GasPpm = 288.0f,
            AiVisionStatus = "Phát hiện lửa",
            StatusLevel = "T0",
            Decision = RfAlertLevelEvaluator.BuildDecisionText(evalResult, 25.4f, 288.0f, "Phát hiện lửa"),
            EventId = snap.EventId,
            SnapshotUrl = snap.SnapshotUrl,
            CapturedAt = snap.CapturedAt,
            SnapshotLevel = snap.SnapshotLevel,
            IsFalseAlarmSnapshot = snap.IsFalseAlarmSnapshot
        };
        var json = JsonSerializer.Serialize(telemetryDto);

        // Assert: Đã gọi POST /internal/snapshot với level="T0", use_annotated=true, expected_class=1
        Assert.Single(fakeClient.Calls);
        Assert.Equal("T0", fakeClient.Calls[0].Level);
        Assert.True(fakeClient.Calls[0].UseAnnotated);
        Assert.Equal(1, fakeClient.Calls[0].ExpectedClass);

        Assert.Equal("T0", telemetryDto.StatusLevel);
        Assert.Equal("T0", telemetryDto.SnapshotLevel);
        Assert.True(telemetryDto.IsFalseAlarmSnapshot);
        Assert.Equal("/api/snapshots/snap_20261222_163600_T0.jpg", telemetryDto.SnapshotUrl);
        Assert.NotNull(telemetryDto.EventId);
        Assert.NotNull(telemetryDto.CapturedAt);
        Assert.Contains("\"snapshotLevel\":\"T0\"", json);
        Assert.Contains("\"isFalseAlarmSnapshot\":true", json);
    }

    [Fact]
    public async Task T0VerificationSnapshot_HoldsDuringCooldown_AndClearsWhenYoloClassReturnsToZero()
    {
        var fakeClient = new FakeAiSnapshotClient();
        var coordinator = new SnapshotCaptureCoordinator(t0CooldownWindow: TimeSpan.FromSeconds(15));
        var t0 = new DateTime(2026, 12, 22, 9, 36, 0, DateTimeKind.Utc);

        // 1. Lần đầu chụp T0 thành công
        var first = await coordinator.ResolveAsync(
            fakeClient, "esp32-s3-001", 0, "T0", true, 1, 0.82f, 0.50f, null,
            (dev, utc) => $"evt_{dev}_{utc:HHmmss}_1", t0);

        Assert.Single(fakeClient.Calls);
        Assert.Equal("/api/snapshots/snap_20261222_163600_T0.jpg", first.SnapshotUrl);

        // 2. Sau 1 giây vẫn thấy lửa (trong cooldown 15s) -> KHÔNG gọi lại AI Server, vẫn giữ ảnh T0 không chớp tắt
        var second = await coordinator.ResolveAsync(
            fakeClient, "esp32-s3-001", 0, "T0", true, 1, 0.80f, 0.50f, null,
            (dev, utc) => $"evt_{dev}_{utc:HHmmss}_2", t0.AddSeconds(1));

        Assert.Single(fakeClient.Calls);
        Assert.Equal(first.EventId, second.EventId);
        Assert.Equal(first.SnapshotUrl, second.SnapshotUrl);
        Assert.Equal("T0", second.SnapshotLevel);
        Assert.True(second.IsFalseAlarmSnapshot);

        // 3. Khi yolo_class == 0 -> xóa trạng thái ảnh kiểm chứng đang giữ và trả snapshotUrl = null
        var cleared = await coordinator.ResolveAsync(
            fakeClient, "esp32-s3-001", 0, "T0", false, 0, 0f, 0.50f, null,
            (dev, utc) => $"evt_{dev}_{utc:HHmmss}_3", t0.AddSeconds(2));

        Assert.Null(cleared.SnapshotUrl);
        Assert.Null(cleared.SnapshotLevel);
        Assert.False(cleared.IsFalseAlarmSnapshot);
    }

    [Fact]
    public async Task RealAlertT1ToT4_BypassesT0CooldownAndInFlightCapture()
    {
        var t0InFlightGate = new TaskCompletionSource<string?>();
        var fakeClient = new FakeAiSnapshotClient
        {
            Handler = (level, _, _) => level == "T0"
                ? t0InFlightGate.Task
                : Task.FromResult<string?>($"snap_20261222_163605_{level}.jpg")
        };

        var coordinator = new SnapshotCaptureCoordinator(
            t0CooldownWindow: TimeSpan.FromSeconds(15),
            inlineWaitBudget: TimeSpan.FromMilliseconds(50));
        var t0 = new DateTime(2026, 12, 22, 9, 36, 0, DateTimeKind.Utc);

        // 1. T0 đang in-flight (chậm)
        var t0Snap = await coordinator.ResolveAsync(
            fakeClient, "esp32-s3-001", 0, "T0", true, 1, 0.85f, 0.50f, null,
            (dev, utc) => "evt_t0", t0);
        Assert.NotNull(t0Snap.PendingTask);

        // 2. 1 giây sau bùng cháy thật T4 -> phải bỏ qua T0 in-flight/cooldown và chụp T4 ngay lập tức!
        var t4Snap = await coordinator.ResolveAsync(
            fakeClient, "esp32-s3-001", 4, "T4", true, 1, 0.90f, 0.50f, "evt_t4",
            (dev, utc) => "evt_t4", t0.AddSeconds(1));

        Assert.Equal(2, fakeClient.Calls.Count);
        Assert.Equal("T4", fakeClient.Calls[1].Level);
        Assert.True(fakeClient.Calls[1].UseAnnotated);
        Assert.Equal(1, fakeClient.Calls[1].ExpectedClass);
        Assert.Equal("/api/snapshots/snap_20261222_163605_T4.jpg", t4Snap.SnapshotUrl);
        Assert.Equal("T4", t4Snap.SnapshotLevel);
        Assert.False(t4Snap.IsFalseAlarmSnapshot);

        // Hoàn tất task T0 treo để dọn sạch
        t0InFlightGate.TrySetResult("snap_20261222_163600_T0.jpg");
    }
}
