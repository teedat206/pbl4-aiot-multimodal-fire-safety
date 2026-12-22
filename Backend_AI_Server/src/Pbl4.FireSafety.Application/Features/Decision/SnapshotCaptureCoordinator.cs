using System.Collections.Concurrent;
using Pbl4.FireSafety.Application.Contracts.Services;
using Pbl4.FireSafety.Domain.Enums;

namespace Pbl4.FireSafety.Application.Features.Decision;

/// <summary>
/// Trạng thái ảnh kiểm chứng T0 đang được giữ trong bộ nhớ cho một thiết bị.
/// </summary>
public sealed record HeldT0VerificationSnapshot(
    string EventId,
    string SnapshotUrl,
    string CapturedAt,
    int YoloClass,
    DateTime CapturedUtc);

/// <summary>
/// Kết quả hoàn tất tác vụ chụp snapshot nền (khi AI Server phản hồi chậm hơn InlineWaitBudget).
/// </summary>
public sealed record SnapshotCompletionResult(
    string EventId,
    string SnapshotUrl,
    string CapturedAt,
    string SnapshotLevel,
    bool IsFalseAlarmSnapshot,
    int CapturedYoloClass);

/// <summary>
/// Kết quả điều phối chụp snapshot không chặn nhịp MQTT 1s/lần cho cả T1–T4 và ảnh kiểm chứng T0.
/// </summary>
public sealed record SnapshotResolutionResult(
    string? EventId,
    string? SnapshotUrl,
    string? CapturedAt,
    string? SnapshotLevel,
    bool IsFalseAlarmSnapshot,
    Task<SnapshotCompletionResult?>? PendingTask);

/// <summary>
/// Điều phối chụp snapshot tách biệt hoàn toàn giữa:
/// 1. Cảnh báo thật T1–T4 (ưu tiên cao nhất, cooldown 10s, backoff 3s, bỏ qua mọi cooldown/in-flight của T0).
/// 2. Ảnh kiểm chứng T0 khi AI Vision phát hiện lửa/khói nhưng bị cổng Anti-False-Alarm chặn về T0
///    (cooldown riêng 15s, backoff 5s, giữ sticky snapshot trong thời gian camera vẫn thấy cùng lớp để Web không chớp tắt).
/// </summary>
public sealed class SnapshotCaptureCoordinator
{
    private readonly ConcurrentDictionary<string, (int LastLevel, DateTime LastCaptureUtc)> _lastAlertSnapshotByDevice = new(StringComparer.OrdinalIgnoreCase);
    private readonly ConcurrentDictionary<string, (int YoloClass, DateTime LastCaptureUtc)> _lastT0SnapshotByDevice = new(StringComparer.OrdinalIgnoreCase);
    private readonly ConcurrentDictionary<string, HeldT0VerificationSnapshot> _heldT0SnapshotByDevice = new(StringComparer.OrdinalIgnoreCase);
    private readonly ConcurrentDictionary<string, byte> _alertInFlightByDevice = new(StringComparer.OrdinalIgnoreCase);
    private readonly ConcurrentDictionary<string, byte> _t0InFlightByDevice = new(StringComparer.OrdinalIgnoreCase);

    public TimeSpan AlertCooldownWindow { get; }
    public TimeSpan AlertFailureBackoff { get; }
    public TimeSpan T0CooldownWindow { get; }
    public TimeSpan T0FailureBackoff { get; }
    public TimeSpan InlineWaitBudget { get; }

    public SnapshotCaptureCoordinator(
        TimeSpan? alertCooldownWindow = null,
        TimeSpan? alertFailureBackoff = null,
        TimeSpan? t0CooldownWindow = null,
        TimeSpan? t0FailureBackoff = null,
        TimeSpan? inlineWaitBudget = null)
    {
        AlertCooldownWindow = alertCooldownWindow ?? TimeSpan.FromSeconds(10);
        AlertFailureBackoff = alertFailureBackoff ?? TimeSpan.FromSeconds(3);
        T0CooldownWindow = t0CooldownWindow ?? TimeSpan.FromSeconds(15);
        T0FailureBackoff = t0FailureBackoff ?? TimeSpan.FromSeconds(5);
        InlineWaitBudget = inlineWaitBudget ?? TimeSpan.FromMilliseconds(400);
    }

    public static float ResolveVerificationMinConfidence(float configuredThreshold)
    {
        return configuredThreshold >= 0.50f ? configuredThreshold : 0.50f;
    }

    public static int? NormalizeExpectedClass(bool visionDetected, int yoloClass)
    {
        if (!visionDetected)
        {
            return null;
        }

        return yoloClass is (int)YoloVisionClass.Fire or (int)YoloVisionClass.Smoke
            ? yoloClass
            : null;
    }

    public void ClearDevice(string deviceId)
    {
        if (string.IsNullOrWhiteSpace(deviceId))
        {
            return;
        }

        _heldT0SnapshotByDevice.TryRemove(deviceId, out _);
        _lastT0SnapshotByDevice.TryRemove(deviceId, out _);
    }

    public bool HasActiveHeldT0ForClass(string deviceId, int yoloClass)
    {
        return _heldT0SnapshotByDevice.TryGetValue(deviceId, out var held) && held.YoloClass == yoloClass;
    }

    public async Task<SnapshotResolutionResult> ResolveAsync(
        IAiSnapshotClient? snapshotClient,
        string deviceId,
        int level,
        string statusLevel,
        bool visionDetected,
        int yoloClass,
        float yoloConf,
        float minVerificationConf,
        string? alertEventId,
        Func<string, DateTime, string> eventIdFactory,
        DateTime utcNow)
    {
        var expectedClass = NormalizeExpectedClass(visionDetected, yoloClass);

        // ─── NHÁNH 1: CẢNH BÁO THẬT T1–T4 (ƯU TIÊN TUYỆT ĐỐI, KHÔNG BỊ T0 CẢN) ───
        if (level > 0)
        {
            // Xóa ảnh kiểm chứng T0 đang giữ để không lẫn vào sự kiện thật T1–T4
            _heldT0SnapshotByDevice.TryRemove(deviceId, out _);

            if (snapshotClient == null)
            {
                return new SnapshotResolutionResult(alertEventId, null, null, null, false, null);
            }

            var shouldCaptureAlert = !_lastAlertSnapshotByDevice.TryGetValue(deviceId, out var prevAlert) ||
                                     prevAlert.LastLevel != level ||
                                     (utcNow - prevAlert.LastCaptureUtc) >= AlertCooldownWindow;

            if (!shouldCaptureAlert || !_alertInFlightByDevice.TryAdd(deviceId, 0))
            {
                return new SnapshotResolutionResult(alertEventId, null, null, null, false, null);
            }

            var effectiveEventId = alertEventId ?? eventIdFactory(deviceId, utcNow);
            var captureTask = ExecuteAlertCaptureAsync(
                snapshotClient,
                deviceId,
                level,
                statusLevel,
                expectedClass,
                effectiveEventId,
                utcNow);

            var completed = await Task.WhenAny(captureTask, Task.Delay(InlineWaitBudget));
            if (completed == captureTask)
            {
                var result = await captureTask;
                if (result == null)
                {
                    return new SnapshotResolutionResult(effectiveEventId, null, null, null, false, null);
                }

                return new SnapshotResolutionResult(
                    result.EventId,
                    result.SnapshotUrl,
                    result.CapturedAt,
                    result.SnapshotLevel,
                    IsFalseAlarmSnapshot: false,
                    PendingTask: null);
            }

            return new SnapshotResolutionResult(effectiveEventId, null, null, null, false, captureTask);
        }

        // ─── NHÁNH 2: T0 — RESET MỐC LEVEL CỦA T1–T4 ĐỂ LẦN LÊN MỨC SAU CHỤP NGAY ───
        if (_lastAlertSnapshotByDevice.TryGetValue(deviceId, out var prevState) && prevState.LastLevel != 0)
        {
            _lastAlertSnapshotByDevice[deviceId] = (0, prevState.LastCaptureUtc);
        }

        // Nếu camera không còn phát hiện lửa/khói (yolo_class == 0 hoặc !detected): xóa ảnh kiểm chứng T0 đang giữ
        if (!visionDetected || expectedClass == null)
        {
            _heldT0SnapshotByDevice.TryRemove(deviceId, out _);
            return new SnapshotResolutionResult(null, null, null, null, false, null);
        }

        var targetClass = expectedClass.Value;
        var hasHeldSameClass = _heldT0SnapshotByDevice.TryGetValue(deviceId, out var heldSnapshot) &&
                               heldSnapshot.YoloClass == targetClass;

        // Nếu chưa đạt ngưỡng confidence kiểm chứng: giữ ảnh cũ cùng lớp (nếu còn trong cooldown) hoặc không chụp mới
        if (yoloConf < minVerificationConf)
        {
            if (hasHeldSameClass && heldSnapshot != null && (utcNow - heldSnapshot.CapturedUtc) < T0CooldownWindow)
            {
                return new SnapshotResolutionResult(
                    heldSnapshot.EventId,
                    heldSnapshot.SnapshotUrl,
                    heldSnapshot.CapturedAt,
                    "T0",
                    IsFalseAlarmSnapshot: true,
                    PendingTask: null);
            }

            return new SnapshotResolutionResult(null, null, null, null, false, null);
        }

        // Kiểm tra cooldown riêng của T0 (15s/thiết bị, đổi lớp lửa<->khói thì chụp mới)
        var shouldCaptureT0 = snapshotClient != null &&
                              (!_lastT0SnapshotByDevice.TryGetValue(deviceId, out var prevT0) ||
                               prevT0.YoloClass != targetClass ||
                               (utcNow - prevT0.LastCaptureUtc) >= T0CooldownWindow);

        if (shouldCaptureT0 && _t0InFlightByDevice.TryAdd(deviceId, 0))
        {
            var t0EventId = eventIdFactory(deviceId, utcNow);
            var captureTask = ExecuteT0VerificationCaptureAsync(
                snapshotClient!,
                deviceId,
                targetClass,
                t0EventId,
                utcNow);

            var completed = await Task.WhenAny(captureTask, Task.Delay(InlineWaitBudget));
            if (completed == captureTask)
            {
                var result = await captureTask;
                if (result != null)
                {
                    return new SnapshotResolutionResult(
                        result.EventId,
                        result.SnapshotUrl,
                        result.CapturedAt,
                        "T0",
                        IsFalseAlarmSnapshot: true,
                        PendingTask: null);
                }

                // Nếu lần chụp mới lỗi/timeout, vẫn giữ ảnh kiểm chứng cùng lớp (nếu có) để Web không chớp tắt
                if (hasHeldSameClass && heldSnapshot != null)
                {
                    return new SnapshotResolutionResult(
                        heldSnapshot.EventId,
                        heldSnapshot.SnapshotUrl,
                        heldSnapshot.CapturedAt,
                        "T0",
                        IsFalseAlarmSnapshot: true,
                        PendingTask: null);
                }

                return new SnapshotResolutionResult(null, null, null, null, false, null);
            }

            // Đang chờ chụp nền qua 4G: tạm giữ ảnh cũ cùng lớp (nếu có) + trả PendingTask để cập nhật khi xong
            return new SnapshotResolutionResult(
                hasHeldSameClass ? heldSnapshot!.EventId : t0EventId,
                hasHeldSameClass ? heldSnapshot!.SnapshotUrl : null,
                hasHeldSameClass ? heldSnapshot!.CapturedAt : null,
                hasHeldSameClass ? "T0" : null,
                IsFalseAlarmSnapshot: hasHeldSameClass,
                PendingTask: captureTask);
        }

        // Đang trong cooldown T0 hoặc tác vụ T0 đang in-flight: trả lại ảnh kiểm chứng gần nhất của cùng lớp để Web không chớp tắt
        if (hasHeldSameClass && heldSnapshot != null)
        {
            return new SnapshotResolutionResult(
                heldSnapshot.EventId,
                heldSnapshot.SnapshotUrl,
                heldSnapshot.CapturedAt,
                "T0",
                IsFalseAlarmSnapshot: true,
                PendingTask: null);
        }

        return new SnapshotResolutionResult(null, null, null, null, false, null);
    }

    private async Task<SnapshotCompletionResult?> ExecuteAlertCaptureAsync(
        IAiSnapshotClient snapshotClient,
        string deviceId,
        int level,
        string statusLevel,
        int? expectedClass,
        string eventId,
        DateTime attemptUtc)
    {
        try
        {
            var fileName = await snapshotClient.CaptureSnapshotAsync(statusLevel, useAnnotated: true, expectedClass: expectedClass);
            var completedUtc = DateTime.UtcNow;
            if (!string.IsNullOrWhiteSpace(fileName))
            {
                _lastAlertSnapshotByDevice[deviceId] = (level, completedUtc);
                var capturedAt = DateTimeOffset.Now.ToString("O");
                return new SnapshotCompletionResult(
                    eventId,
                    $"/api/snapshots/{fileName}",
                    capturedAt,
                    statusLevel,
                    IsFalseAlarmSnapshot: false,
                    CapturedYoloClass: expectedClass ?? 0);
            }

            _lastAlertSnapshotByDevice[deviceId] = (level, attemptUtc - AlertCooldownWindow + AlertFailureBackoff);
            return null;
        }
        finally
        {
            _alertInFlightByDevice.TryRemove(deviceId, out _);
        }
    }

    private async Task<SnapshotCompletionResult?> ExecuteT0VerificationCaptureAsync(
        IAiSnapshotClient snapshotClient,
        string deviceId,
        int yoloClass,
        string eventId,
        DateTime attemptUtc)
    {
        try
        {
            var fileName = await snapshotClient.CaptureSnapshotAsync("T0", useAnnotated: true, expectedClass: yoloClass);
            var completedUtc = DateTime.UtcNow;
            if (!string.IsNullOrWhiteSpace(fileName))
            {
                _lastT0SnapshotByDevice[deviceId] = (yoloClass, completedUtc);
                var snapshotUrl = $"/api/snapshots/{fileName}";
                var capturedAt = DateTimeOffset.Now.ToString("O");

                _heldT0SnapshotByDevice[deviceId] = new HeldT0VerificationSnapshot(
                    eventId,
                    snapshotUrl,
                    capturedAt,
                    yoloClass,
                    completedUtc);

                return new SnapshotCompletionResult(
                    eventId,
                    snapshotUrl,
                    capturedAt,
                    "T0",
                    IsFalseAlarmSnapshot: true,
                    CapturedYoloClass: yoloClass);
            }

            // Backoff riêng 5s nếu chụp T0 lỗi/timeout
            _lastT0SnapshotByDevice[deviceId] = (yoloClass, attemptUtc - T0CooldownWindow + T0FailureBackoff);
            return null;
        }
        finally
        {
            _t0InFlightByDevice.TryRemove(deviceId, out _);
        }
    }
}
