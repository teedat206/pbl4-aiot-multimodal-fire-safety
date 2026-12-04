using Pbl4.FireSafety.Application.Options;
using Pbl4.FireSafety.Domain.Enums;

namespace Pbl4.FireSafety.Application.Features.Decision;

/// <summary>
/// Kết quả đánh giá mức độ cảnh báo 0–4 kèm cờ chống báo cháy giả đa phương thức.
/// </summary>
public readonly record struct RfAlertLevelResult(int Level, int RfLabel, bool IsAntiFalseAlarmTriggered);

/// <summary>
/// Đánh giá mức độ cảnh báo theo thang 0–4 dựa trên PredictedLevel (0..4) từ mô hình Random Forest 5 lớp
/// kết hợp lớp bảo vệ chống báo cháy giả đa phương thức (Anti-False-Alarm Gate) trước khi gửi về Edge qua topic pbl4/rf-status.
///
/// Quy ước mức độ:
///   0 = AN TOAN (hoặc ảnh lửa giả từ YOLO khi nhiệt độ &lt; 40.0°C và khí &lt; ngưỡng rò rỉ)
///   1 = NHIET CAO (&gt;= 40.0°C không có lửa)
///   2 = RO RI GAS (&gt;= 1500 ppm không có lửa)
///   3 = NGUY HIEM (khói hoặc tổ hợp bất thường)
///   4 = CHAY! (chỉ cho phép khi có xác nhận vật lý: temp_c &gt;= 40.0 HOẶC gas_smoke_ppm &gt;= 1500)
/// </summary>
public static class RfAlertLevelEvaluator
{
    public static int Evaluate(
        int rfPredictedLevel,
        FireRiskClass fusionClass,
        int yoloClass,
        bool visionDetected,
        float yoloConf,
        float tempC,
        float mqGasPpm,
        AiModelOptions? options = null)
    {
        return EvaluateWithDetail(
            rfPredictedLevel,
            fusionClass,
            yoloClass,
            visionDetected,
            yoloConf,
            tempC,
            mqGasPpm,
            options).Level;
    }

    public static RfAlertLevelResult EvaluateWithDetail(
        int rfPredictedLevel,
        FireRiskClass fusionClass,
        int yoloClass,
        bool visionDetected,
        float yoloConf,
        float tempC,
        float mqGasPpm,
        AiModelOptions? options = null)
    {
        var opt = options ?? new AiModelOptions();
        float gasLeakThreshold = opt.GasLeakThresholdPpm > 0 ? opt.GasLeakThresholdPpm : 1500f;
        float highTempThreshold = opt.HighTempThresholdCelsius > 0 ? opt.HighTempThresholdCelsius : 40f;

        bool hasFireVision = visionDetected && yoloClass == (int)YoloVisionClass.Fire;
        bool hasPhysicalConfirmation = tempC >= highTempThreshold || mqGasPpm >= gasLeakThreshold;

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

        // 3. Chỉ cho phép level = 4 (CHÁY!) khi có xác nhận vật lý (temp_c >= 40.0 HOẶC gas_smoke_ppm >= 1500)
        if (level == 4 && !hasPhysicalConfirmation)
        {
            level = 3;
        }

        // 4. Safeguard mức 1/2 nếu RF trả 0 nhưng cảm biến vật lý vượt ngưỡng
        if (level == 0)
        {
            if (mqGasPpm >= gasLeakThreshold)
            {
                level = 2;
            }
            else if (tempC >= highTempThreshold)
            {
                level = 1;
            }
        }

        int rfLabel = level == 0 ? 0 : 1;
        return new RfAlertLevelResult(level, rfLabel, IsAntiFalseAlarmTriggered: false);
    }
}
