namespace Pbl4.FireSafety.Application.Options;

/// <summary>
/// Cấu hình đường dẫn và hành vi các mô hình AI (ONNX).
/// Bind từ section "AiModels" trong appsettings.json.
/// </summary>
public sealed class AiModelOptions
{
    public const string SectionName = "AiModels";

    /// <summary>Đường dẫn tương đối đến file ONNX của Random Forest (sensor fusion).</summary>
    public string RandomForestOnnxPath { get; set; } = "models/rf_model.onnx";

    /// <summary>Đường dẫn tương đối đến file ONNX của YOLOv8 (fire/smoke detection).</summary>
    public string YoloOnnxPath { get; set; } = "models/yolov8n.onnx";

    /// <summary>
    /// Ngưỡng confidence tối thiểu cho YOLOv8 để chấp nhận kết quả detection.
    /// </summary>
    public float YoloConfidenceThreshold { get; set; } = 0.45f;

    /// <summary>Ngưỡng IoU cho Non-Maximum Suppression của YOLOv8.</summary>
    public float YoloIouThreshold { get; set; } = 0.45f;

    /// <summary>
    /// Ngưỡng xác suất cháy tối thiểu (prob_1) để Random Forest phân loại Label = 1 (Cháy).
    /// Mặc định 0.50f theo chuẩn scikit-learn; có thể hạ xuống 0.40f - 0.45f khi demo hộp mô hình nhỏ.
    /// </summary>
    public float RfFireThreshold { get; set; } = 0.50f;

    /// <summary>
    /// Bật log chẩn đoán chi tiết vector đầu vào [1x6] và xác suất thô trước khi áp ngưỡng phân loại RF.
    /// </summary>
    public bool EnableRfDiagnosticLogging { get; set; } = false;

    /// <summary>
    /// Ngưỡng khí gas thống nhất (ppm) để xếp mức cảnh báo rò rỉ gas (level = 2 / T2) và xác nhận vật lý T4. Mặc định 1000 ppm.
    /// </summary>
    public float GasLeakThresholdPpm { get; set; } = 1000.0f;

    /// <summary>
    /// Đồng bộ cùng mốc ngưỡng gas thống nhất (1000 ppm); giữ lại để tương thích ngược cấu hình cũ.
    /// </summary>
    public float ElevatedGasThresholdPpm { get; set; } = 1000.0f;

    /// <summary>
    /// Ngưỡng nhiệt độ cao bất thường (°C) để xếp mức cảnh báo nhiệt (level = 1). Mặc định 40.0°C.
    /// </summary>
    public float HighTempThresholdCelsius { get; set; } = 40.0f;

    /// <summary>
    /// Ngưỡng nhiệt độ nhả cảnh báo T1 (°C) cho cơ chế hysteresis:
    /// khi đã ở mức T1 (hoặc cao hơn), chỉ hạ về T0 khi nhiệt độ giảm xuống dưới ngưỡng này. Mặc định 38.0°C.
    /// </summary>
    public float HighTempHysteresisReleaseCelsius { get; set; } = 38.0f;

    /// <summary>
    /// Thời gian giữ trạng thái cảnh báo (giây) cho cơ chế chống giật (anti-flapping) giữa T1–T4 và T0:
    /// khi đang ở mức cảnh báo, chỉ hạ về T0 sau khi có tín hiệu an toàn liên tiếp vượt quá số giây này. Mặc định 5 giây.
    /// </summary>
    public int AlertHoldSeconds { get; set; } = 5;

    /// <summary>
    /// Bật cơ chế Hot-Reload: tự động nạp lại model ONNX khi file thay đổi
    /// mà không cần khởi động lại Server (dùng FileSystemWatcher).
    /// </summary>
    public bool EnableHotReload { get; set; } = true;
}
