using Microsoft.AspNetCore.Mvc;
using Microsoft.Extensions.Options;
using Pbl4.FireSafety.Application.Contracts.Services;
using Pbl4.FireSafety.Application.DTOs;
using Pbl4.FireSafety.Application.Features.Decision;
using Pbl4.FireSafety.Application.Options;
using Pbl4.FireSafety.Domain.Enums;
using Pbl4.FireSafety.Domain.Models;

namespace Pbl4.FireSafety.API.Controllers;

[ApiController]
[Route("api/[controller]")]
public class TelemetryController : ControllerBase
{
    private readonly IMockTelemetryStore _mockStore;

    public TelemetryController(IMockTelemetryStore mockStore)
    {
        _mockStore = mockStore;
    }

    /// <summary>
    /// Lấy bản ghi dữ liệu cảm biến mới nhất thời gian thực vừa được sinh ra.
    /// </summary>
    [HttpGet("latest")]
    [ProducesResponseType(typeof(SystemTelemetryReport), StatusCodes.Status200OK)]
    [ProducesResponseType(StatusCodes.Status404NotFound)]
    public IActionResult GetLatest()
    {
        var latest = _mockStore.GetLatest();
        if (latest == null)
        {
            return NotFound(new { message = "Chưa có dữ liệu cảm biến nào được ghi nhận." });
        }

        return Ok(latest);
    }

    /// <summary>
    /// Lấy danh sách 60 bản ghi cảm biến gần nhất lưu trên RAM phục vụ vẽ biểu đồ (Sliding Window 2 phút).
    /// </summary>
    [HttpGet("recent")]
    [ProducesResponseType(typeof(IReadOnlyList<SystemTelemetryReport>), StatusCodes.Status200OK)]
    public IActionResult GetRecent([FromQuery] int count = 60)
    {
        var recent = _mockStore.GetRecent(Math.Clamp(count, 1, 60));
        return Ok(new
        {
            total = recent.Count,
            data = recent
        });
    }

    /// <summary>
    /// Trả về bộ ngưỡng cảnh báo thống nhất đang hiệu lực tại Backend để Frontend vẽ đường tham chiếu đồng bộ.
    /// </summary>
    [HttpGet("thresholds")]
    [ProducesResponseType(typeof(ActiveThresholdsDto), StatusCodes.Status200OK)]
    public IActionResult GetThresholds([FromServices] IOptions<AiModelOptions> aiOptions)
    {
        var active = RfAlertLevelEvaluator.GetActiveThresholds(aiOptions.Value);
        return Ok(new ActiveThresholdsDto
        {
            GasThresholdPpm = active.GasLeakThresholdPpm,
            TempThresholdC = active.TempThresholdC,
            TempReleaseC = active.TempReleaseC
        });
    }

    /// <summary>
    /// Gửi một file ảnh để phân tích nhận diện ngọn lửa / khói bằng YOLOv8.
    /// Phục vụ kiểm thử camera, tích hợp mobile app hoặc kiểm thử qua Swagger UI.
    /// </summary>
    [HttpPost("detect-image")]
    [ProducesResponseType(typeof(YoloDetectionResult), StatusCodes.Status200OK)]
    [ProducesResponseType(StatusCodes.Status400BadRequest)]
    public async Task<IActionResult> DetectImage([FromForm] IFormFile file, [FromServices] IYoloService yoloService)
    {
        if (file == null || file.Length == 0)
        {
            return BadRequest(new { message = "File ảnh tải lên không hợp lệ hoặc rỗng." });
        }

        using var memoryStream = new MemoryStream();
        await file.CopyToAsync(memoryStream);
        var imageBytes = memoryStream.ToArray();

        var result = yoloService.Detect(imageBytes);
        return Ok(result);
    }

    /// <summary>
    /// Thử nghiệm Ma trận quyết định đa phương thức (BE-06 Fusion Decision Matrix).
    /// Kết hợp class cảm biến từ Random Forest với độ tin cậy lửa/khói từ YOLOv8 để tính toán rủi ro cuối cùng.
    /// </summary>
    [HttpPost("evaluate-fusion")]
    [ProducesResponseType(typeof(FusionResult), StatusCodes.Status200OK)]
    public IActionResult EvaluateFusion(
        [FromQuery] FireRiskClass sensorClass,
        [FromQuery] float sensorConfidence,
        [FromQuery] float? visionFireConfidence,
        [FromQuery] float? visionSmokeConfidence,
        [FromServices] IFusionDecisionService fusionService)
    {
        var result = fusionService.Evaluate(sensorClass, sensorConfidence, visionFireConfidence, visionSmokeConfidence);
        return Ok(result);
    }
}
