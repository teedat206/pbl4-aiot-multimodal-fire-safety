using Pbl4.FireSafety.Application.Options;
using Pbl4.FireSafety.Domain.Enums;

namespace Pbl4.FireSafety.Application.Features.Decision;

/// <summary>
/// Đánh giá mức độ cảnh báo theo thang 0–4 ưu tiên từ cao xuống thấp (4 → 3 → 2 → 1 → 0)
/// để gửi về Edge qua topic pbl4/rf-status.
///
/// Quy ước mức độ:
///   4 = Cảnh báo cháy (FireConfirmed hoặc FinalLabel == 1 kèm tín hiệu lửa/nhiệt-khí cực cao)
///   3 = Nguy hiểm (tổ hợp nhiệt + khí tăng, khói/vùng nghi ngờ từ vision, hoặc FinalLabel == 1)
///   2 = Rò rỉ gas (gas_ppm >= ngưỡng rò rỉ gas)
///   1 = Nhiệt độ tăng cao bất thường (temp_c >= ngưỡng nhiệt bất thường)
///   0 = An toàn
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
        var opt = options ?? new AiModelOptions();
        float gasLeakThreshold = opt.GasLeakThresholdPpm > 0 ? opt.GasLeakThresholdPpm : 1500f;
        float elevatedGasThreshold = opt.ElevatedGasThresholdPpm > 0 ? opt.ElevatedGasThresholdPpm : 600f;
        float highTempThreshold = opt.HighTempThresholdCelsius > 0 ? opt.HighTempThresholdCelsius : 40f;

        bool hasFireVision = visionDetected && yoloClass == (int)YoloVisionClass.Fire;
        bool hasSmokeOrSuspectVision = visionDetected &&
            (yoloClass == (int)YoloVisionClass.Smoke || (hasFireVision && yoloConf >= 0.45f));

        // Mức 4: Cảnh báo cháy
        if (fusionClass == FireRiskClass.FireConfirmed ||
            (rfFinalLabel >= 1 && (hasFireVision || (tempC >= highTempThreshold && mqGasPpm >= gasLeakThreshold))) ||
            (fusionClass >= FireRiskClass.HighRisk && hasFireVision))
        {
            return 4;
        }

        // Mức 3: Nguy hiểm (tổ hợp nhiệt + khí tăng, khói/vùng nghi ngờ, hoặc RF FinalLabel == 1)
        if (fusionClass == FireRiskClass.HighRisk ||
            rfFinalLabel >= 1 ||
            (tempC >= highTempThreshold && mqGasPpm >= elevatedGasThreshold) ||
            hasSmokeOrSuspectVision)
        {
            return 3;
        }

        // Mức 2: Rò rỉ gas
        if (mqGasPpm >= gasLeakThreshold)
        {
            return 2;
        }

        // Mức 1: Nhiệt độ tăng cao bất thường
        if (tempC >= highTempThreshold)
        {
            return 1;
        }

        // Mức 0: An toàn
        return 0;
    }
}
