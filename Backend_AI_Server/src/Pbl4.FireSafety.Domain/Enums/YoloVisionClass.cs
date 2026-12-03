namespace Pbl4.FireSafety.Domain.Enums;

/// <summary>
/// Quy ước lớp phát hiện thị giác từ AI Server (YOLOv8) trên topic pbl4/vision.
/// 0 = None (không phát hiện), 1 = Fire (lửa), 2 = Smoke (khói).
/// </summary>
public enum YoloVisionClass
{
    None = 0,
    Fire = 1,
    Smoke = 2
}

/// <summary>
/// Helper ánh xạ mã số yolo_class (0 - 1 - 2) sang chuỗi hiển thị chuẩn.
/// </summary>
public static class YoloVisionClassExtensions
{
    public static string ToDisplayLabel(int yoloClass) => yoloClass switch
    {
        (int)YoloVisionClass.Fire => "Fire",
        (int)YoloVisionClass.Smoke => "Smoke",
        _ => "None"
    };
}
