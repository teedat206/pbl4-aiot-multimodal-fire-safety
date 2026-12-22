using System.Globalization;
using Pbl4.FireSafety.Application.Options;
using Pbl4.FireSafety.Domain.Enums;

namespace Pbl4.FireSafety.Application.Features.Decision;

/// <summary>
/// Nguyên nhân cụ thể khi đánh giá mức cảnh báo T1 (Nhiệt độ bất thường).
/// </summary>
public enum T1TriggerReason
{
    None = 0,
    TempThresholdExceeded = 1,
    AiModelEarlyWarning = 2,
    HysteresisHold = 3
}

/// <summary>
/// Bộ ngưỡng cảnh báo hợp lệ đã chuẩn hóa từ cấu hình AiModelOptions.
/// Dùng chung một nguồn chân lý cho Rule đánh giá, chuỗi decision, và Frontend reference lines.
/// </summary>
public readonly record struct ActiveThresholds(
    float TempThresholdC,
    float TempReleaseC,
    float GasLeakThresholdPpm);

/// <summary>
/// Kết quả đánh giá mức độ cảnh báo 0–4 kèm cờ chống báo cháy giả đa phương thức và lý do mức T1.
/// </summary>
public readonly record struct RfAlertLevelResult(
    int Level,
    int RfLabel,
    bool IsAntiFalseAlarmTriggered,
    T1TriggerReason T1Reason = T1TriggerReason.None);

/// <summary>
/// Đánh giá mức độ cảnh báo theo thang 0–4 dựa trên PredictedLevel (0..4) từ mô hình Random Forest 5 lớp
/// kết hợp lớp bảo vệ chống báo cháy giả đa phương thức (Anti-False-Alarm Gate) và hysteresis cho mức T1.
///
/// Quy ước mức độ:
///   0 = AN TOAN (hoặc ảnh lửa giả từ YOLO khi nhiệt độ &lt; 40.0°C và khí &lt; 1000 ppm)
///   1 = NHIET CAO (kích hoạt khi &gt;= 40.0°C hoặc cảnh báo sớm từ RF; giữ ổn định tới khi &lt; 38.0°C)
///   2 = RO RI GAS (&gt;= 1000 ppm không có lửa)
///   3 = NGUY HIEM (khói hoặc tổ hợp bất thường)
///   4 = CHAY! (chỉ cho phép khi có xác nhận vật lý: temp_c &gt;= 40.0 HOẶC gas_smoke_ppm &gt;= 1000)
/// </summary>
public static class RfAlertLevelEvaluator
{
    private static readonly CultureInfo ViCulture = new("vi-VN");

    public static ActiveThresholds GetActiveThresholds(AiModelOptions? options = null)
    {
        var opt = options ?? new AiModelOptions();
        float highTempThreshold = opt.HighTempThresholdCelsius > 0 ? opt.HighTempThresholdCelsius : 40f;
        float releaseTempThreshold = opt.HighTempHysteresisReleaseCelsius > 0
            ? Math.Min(opt.HighTempHysteresisReleaseCelsius, highTempThreshold)
            : Math.Min(38f, highTempThreshold);
        float gasLeakThreshold = opt.GasLeakThresholdPpm > 0 ? opt.GasLeakThresholdPpm : 1000f;
        return new ActiveThresholds(highTempThreshold, releaseTempThreshold, gasLeakThreshold);
    }

    public static int Evaluate(
        int rfPredictedLevel,
        FireRiskClass fusionClass,
        int yoloClass,
        bool visionDetected,
        float yoloConf,
        float tempC,
        float mqGasPpm,
        AiModelOptions? options = null,
        int? previousLevel = null)
    {
        return EvaluateWithDetail(
            rfPredictedLevel,
            fusionClass,
            yoloClass,
            visionDetected,
            yoloConf,
            tempC,
            mqGasPpm,
            options,
            previousLevel).Level;
    }

    public static RfAlertLevelResult EvaluateWithDetail(
        int rfPredictedLevel,
        FireRiskClass fusionClass,
        int yoloClass,
        bool visionDetected,
        float yoloConf,
        float tempC,
        float mqGasPpm,
        AiModelOptions? options = null,
        int? previousLevel = null)
    {
        var thresholds = GetActiveThresholds(options);
        float gasLeakThreshold = thresholds.GasLeakThresholdPpm;
        float highTempThreshold = thresholds.TempThresholdC;
        float releaseTempThreshold = thresholds.TempReleaseC;

        bool tempExceeded = tempC >= highTempThreshold;
        bool gasExceeded = mqGasPpm >= gasLeakThreshold;
        bool hasFireVision = visionDetected && yoloClass == (int)YoloVisionClass.Fire;
        bool hasPhysicalConfirmation = tempExceeded || gasExceeded;

        // 1. Dùng PredictedLevel (0..4) từ RandomForestOnnxService làm mức chính
        int level = Math.Clamp(rfPredictedLevel, 0, 4);

        // Nếu Fusion xác nhận FireConfirmed và có xác nhận vật lý thì nâng mức 4
        if (fusionClass == FireRiskClass.FireConfirmed && hasPhysicalConfirmation)
        {
            level = 4;
        }

        // 2. Anti-False-Alarm Gate:
        // Nếu có ảnh lửa từ YOLO (yolo_class == 1) nhưng temp_c < 40.0 VÀ gas_smoke_ppm dưới ngưỡng rò rỉ
        // thì ép level = 0 và gắn cờ [ANTI-FALSE-ALARM]
        if (hasFireVision && !hasPhysicalConfirmation)
        {
            return new RfAlertLevelResult(0, RfLabel: 0, IsAntiFalseAlarmTriggered: true);
        }

        // 3. Chỉ cho phép level = 4 (CHÁY!) khi có xác nhận vật lý (temp_c >= 40.0 HOẶC gas_smoke_ppm >= 1000)
        if (level == 4 && !hasPhysicalConfirmation)
        {
            level = 3;
        }

        // 4. Safeguard mức 1/2 & Hysteresis cho T1:
        // Không làm tròn trước khi so sánh (tempC >= highTempThreshold).
        // Nếu đã ở mức >= 1 trước đó, giữ T1 cho tới khi nhiệt độ hạ xuống dưới ngưỡng nhả (38.0°C) để tránh nhảy T1 -> T0 -> T1.
        var t1Reason = T1TriggerReason.None;
        if (level == 0)
        {
            if (gasExceeded)
            {
                level = 2;
            }
            else if (tempExceeded)
            {
                level = 1;
                t1Reason = T1TriggerReason.TempThresholdExceeded;
            }
            else if (previousLevel.GetValueOrDefault() >= 1 && tempC >= releaseTempThreshold)
            {
                level = 1;
                t1Reason = T1TriggerReason.HysteresisHold;
            }
        }
        else if (level == 1)
        {
            t1Reason = tempExceeded
                ? T1TriggerReason.TempThresholdExceeded
                : T1TriggerReason.AiModelEarlyWarning;
        }

        int rfLabel = level == 0 ? 0 : 1;
        return new RfAlertLevelResult(level, rfLabel, IsAntiFalseAlarmTriggered: false, t1Reason);
    }

    /// <summary>
    /// Sinh chuỗi decision chuẩn hóa hiển thị lên Webapp/Mobile dựa trên kết quả mức 0–4 và số đo thực.
    /// Tuyệt đối chỉ ghi "vượt mốc {threshold} °C / ppm" khi giá trị thực &gt;= ngưỡng (so sánh số thực, không làm tròn),
    /// và khi Level == 0 (T0) không bao giờ trả về chuỗi chứa "vượt ngưỡng" hoặc "vượt mốc".
    /// </summary>
    public static string BuildDecisionText(
        RfAlertLevelResult evalResult,
        float tempC,
        float gasPpm,
        string aiVisionStatus,
        AiModelOptions? options = null)
    {
        var thresholds = GetActiveThresholds(options);
        float highTempThreshold = thresholds.TempThresholdC;
        float releaseTempThreshold = thresholds.TempReleaseC;
        float gasLeakThreshold = thresholds.GasLeakThresholdPpm;

        if (evalResult.IsAntiFalseAlarmTriggered)
        {
            return "An toàn (chặn báo cháy giả: cảm biến vật lý bình thường)";
        }

        if (evalResult.Level <= 0)
        {
            return "An toàn";
        }

        return evalResult.Level switch
        {
            1 => BuildT1DecisionText(evalResult.T1Reason, tempC, highTempThreshold, releaseTempThreshold),
            2 => BuildT2DecisionText(gasPpm, gasLeakThreshold),
            3 => string.Format(ViCulture, "Nguy hiểm: {0} (T={1:0.0} °C, Gas={2:0.0} ppm)", aiVisionStatus, tempC, gasPpm),
            4 => string.Format(ViCulture, "Cảnh báo cháy khẩn cấp: {0} (T={1:0.0} °C, Gas={2:0.0} ppm)", aiVisionStatus, tempC, gasPpm),
            _ => "An toàn"
        };
    }

    private static string BuildT2DecisionText(float gasPpm, float gasLeakThreshold)
    {
        if (gasPpm >= gasLeakThreshold)
        {
            return string.Format(ViCulture, "Rò rỉ khí gas {0:0.0} ppm vượt mốc {1:0} ppm", gasPpm, gasLeakThreshold);
        }

        return string.Format(ViCulture, "Nồng độ khí gas {0:0.0} ppm tăng cao (cảnh báo sớm T2)", gasPpm);
    }

    private static string BuildT1DecisionText(
        T1TriggerReason t1Reason,
        float tempC,
        float highTempThreshold,
        float releaseTempThreshold)
    {
        // Bảo vệ hai lớp: chỉ khi số thực tempC >= highTempThreshold mới được phép ghi "vượt mốc"
        if (tempC >= highTempThreshold)
        {
            return string.Format(ViCulture, "Nhiệt độ {0:0.0} °C vượt mốc {1:0} °C", tempC, highTempThreshold);
        }

        return t1Reason == T1TriggerReason.HysteresisHold
            ? string.Format(ViCulture, "Nhiệt độ {0:0.0} °C duy trì cảnh báo T1 (chờ hạ dưới {1:0} °C)", tempC, releaseTempThreshold)
            : string.Format(ViCulture, "Nhiệt độ {0:0.0} °C tăng cao (cảnh báo sớm T1)", tempC);
    }

    /// <summary>
    /// Áp dụng cơ chế giữ trạng thái cảnh báo (Alert Hold / Anti-Flapping) cho các mức T2–T4
    /// để tránh nhảy giật liên tục T3/T4 ↔ T0 khi 1–2 frame camera bị nhiễu hoặc mất detection thoáng qua.
    /// - Luôn leo thang ngay lập tức nếu rawResult.Level cao hơn mức đang giữ.
    /// - Không giữ trạng thái nếu gói hiện tại bị Anti-False-Alarm chặn (cảm biến vật lý bình thường + ảnh lửa giả).
    /// - Chỉ hạ xuống T0 sau khi nhận tín hiệu T0 liên tiếp quá holdDuration (mặc định 5 giây).
    /// </summary>
    public static RfAlertLevelResult ApplyAlertHold(
        RfAlertLevelResult rawResult,
        int? activeLevel,
        DateTime? lastAlertUtc,
        DateTime nowUtc,
        TimeSpan holdDuration)
    {
        if (rawResult.Level > 0 || rawResult.IsAntiFalseAlarmTriggered || holdDuration <= TimeSpan.Zero)
        {
            return rawResult;
        }

        if (activeLevel.GetValueOrDefault() >= 2 &&
            lastAlertUtc.HasValue &&
            (nowUtc - lastAlertUtc.Value) < holdDuration)
        {
            var heldLevel = activeLevel!.Value;
            return new RfAlertLevelResult(
                heldLevel,
                RfLabel: 1,
                IsAntiFalseAlarmTriggered: false,
                T1Reason: T1TriggerReason.None);
        }

        return rawResult;
    }
}
