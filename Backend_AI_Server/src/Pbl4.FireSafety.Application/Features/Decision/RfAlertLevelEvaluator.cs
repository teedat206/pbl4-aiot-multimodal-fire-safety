using Pbl4.FireSafety.Application.Options;
using Pbl4.FireSafety.Domain.Enums;

namespace Pbl4.FireSafety.Application.Features.Decision;

/// <summary>
/// Kết quả đánh giá mức độ cảnh báo 0–4 kèm cờ chống báo cháy giả đa phương thức.
/// </summary>
public readonly record struct RfAlertLevelResult(int Level, bool IsAntiFalseAlarmTriggered);

/// <summary>
/// Đánh giá mức độ cảnh báo theo thang 0–4 ưu tiên từ cao xuống thấp (4 → 3 → 2 → 1 → 0)
/// để gửi về Edge qua topic pbl4/rf-status, tích hợp luật chống báo cháy giả đa phương thức.
///
/// Quy ước mức độ:
///   4 = Cảnh báo cháy (có tín hiệu lửa từ YOLO hoặc FinalLabel == 1 VÀ có ít nhất 1 cảm biến vật lý xác nhận)
///   3 = Nguy hiểm (tổ hợp nhiệt + khí tăng, khói từ vision, hoặc HighRisk có xác nhận vật lý)
///   2 = Rò rỉ gas (gas_ppm >= ngưỡng rò rỉ gas)
///   1 = Nhiệt độ tăng cao bất thường (temp_c >= ngưỡng nhiệt bất thường)
///   0 = An toàn (bao gồm trường hợp lửa giả trên điện thoại: nhiệt &amp; khí đều bình thường)
/// </summary>
public static class RfAlertLevelEvaluator
{
    public static int Evaluate(
        int rfFinalLabel,
        FireRiskClass fusionClass,
        int yoloClass,
        bool visionDetected,
        float yoloConf,
        float tempC,
        float mqGasPpm,
        AiModelOptions? options = null)
    {
        return EvaluateWithDetail(
            rfFinalLabel,
            fusionClass,
            yoloClass,
            visionDetected,
            yoloConf,
            tempC,
            mqGasPpm,
            options).Level;
    }

    public static RfAlertLevelResult EvaluateWithDetail(
        int rfFinalLabel,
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
        float elevatedGasThreshold = opt.ElevatedGasThresholdPpm > 0 ? opt.ElevatedGasThresholdPpm : 600f;
        float highTempThreshold = opt.HighTempThresholdCelsius > 0 ? opt.HighTempThresholdCelsius : 40f;

        bool hasFireVision = visionDetected && yoloClass == (int)YoloVisionClass.Fire;
        bool hasSmokeVision = visionDetected && yoloClass == (int)YoloVisionClass.Smoke;
        bool hasPhysicalConfirmation = tempC >= highTempThreshold || mqGasPpm >= elevatedGasThreshold;

        // Luật chống báo cháy giả: nếu YOLO thấy lửa hoặc RF trả FinalLabel == 1
        // nhưng cả nhiệt độ (< 40°C) và khí gas (< ngưỡng nguy hiểm) đều ở mức an toàn → ép level = 0
        if ((hasFireVision || rfFinalLabel >= 1) && !hasPhysicalConfirmation)
        {
            return new RfAlertLevelResult(0, IsAntiFalseAlarmTriggered: true);
        }

        // Mức 4: Cảnh báo cháy — bắt buộc có tín hiệu lửa/RF VÀ ít nhất 1 cảm biến vật lý xác nhận
        if ((hasFireVision || rfFinalLabel >= 1 || fusionClass == FireRiskClass.FireConfirmed) &&
            hasPhysicalConfirmation)
        {
            return new RfAlertLevelResult(4, IsAntiFalseAlarmTriggered: false);
        }

        // Mức 3: Nguy hiểm (tổ hợp nhiệt + khí tăng, khói từ vision, hoặc HighRisk)
        if ((fusionClass == FireRiskClass.HighRisk && hasPhysicalConfirmation) ||
            (tempC >= highTempThreshold && mqGasPpm >= elevatedGasThreshold) ||
            hasSmokeVision)
        {
            return new RfAlertLevelResult(3, IsAntiFalseAlarmTriggered: false);
        }

        // Mức 2: Rò rỉ gas
        if (mqGasPpm >= gasLeakThreshold)
        {
            return new RfAlertLevelResult(2, IsAntiFalseAlarmTriggered: false);
        }

        // Mức 1: Nhiệt độ tăng cao bất thường (không có lửa)
        if (tempC >= highTempThreshold)
        {
            return new RfAlertLevelResult(1, IsAntiFalseAlarmTriggered: false);
        }

        // Mức 0: An toàn
        return new RfAlertLevelResult(0, IsAntiFalseAlarmTriggered: false);
    }
}
