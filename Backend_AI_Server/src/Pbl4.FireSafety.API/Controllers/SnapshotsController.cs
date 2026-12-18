using System.Net;
using Microsoft.AspNetCore.Mvc;
using Pbl4.FireSafety.API.Services;

namespace Pbl4.FireSafety.API.Controllers;

/// <summary>
/// Proxy ảnh snapshot qua HTTP từ AI Server (GET {AiServer:BaseUrl}/internal/snapshots/{fileName})
/// về cho Flutter Web / Mobile App. Tuyệt đối không truy cập ổ đĩa local của AI Server.
/// </summary>
[ApiController]
[Route("api/snapshots")]
public class SnapshotsController : ControllerBase
{
    private readonly IHttpClientFactory _httpClientFactory;
    private readonly ILogger<SnapshotsController> _logger;

    public SnapshotsController(
        IHttpClientFactory httpClientFactory,
        ILogger<SnapshotsController> logger)
    {
        _httpClientFactory = httpClientFactory;
        _logger = logger;
    }

    /// <summary>
    /// Lấy ảnh snapshot theo tên file bằng cách proxy trực tiếp từ AI Server qua HTTP (timeout 5s).
    /// </summary>
    [HttpGet("{fileName}")]
    public async Task<IActionResult> GetSnapshot([FromRoute] string fileName, CancellationToken ct)
    {
        // Validate tên file cơ bản: chặn path traversal (.., /, \)
        if (string.IsNullOrWhiteSpace(fileName) ||
            fileName.Contains("..", StringComparison.Ordinal) ||
            fileName.Contains('/') ||
            fileName.Contains('\\') ||
            !string.Equals(Path.GetFileName(fileName), fileName, StringComparison.Ordinal))
        {
            return BadRequest(new { message = "Tên file snapshot không hợp lệ." });
        }

        try
        {
            var client = _httpClientFactory.CreateClient(AiSnapshotHttpClient.SnapshotProxyClientName);
            var encodedName = Uri.EscapeDataString(fileName);

            using var response = await client.GetAsync(
                $"internal/snapshots/{encodedName}",
                HttpCompletionOption.ResponseHeadersRead,
                ct);

            if (response.StatusCode == HttpStatusCode.NotFound)
            {
                return NotFound(new { message = $"Không tìm thấy ảnh snapshot '{fileName}'." });
            }

            if (!response.IsSuccessStatusCode)
            {
                _logger.LogWarning(
                    "⚠️ [SNAPSHOT-PROXY] AI Server trả mã {StatusCode} khi tải ảnh [{FileName}].",
                    (int)response.StatusCode,
                    fileName);
                return StatusCode((int)response.StatusCode, new { message = "AI Server không thể trả về ảnh snapshot." });
            }

            Response.Headers.CacheControl = "public, max-age=3600";
            Response.ContentType = "image/jpeg";
            if (response.Content.Headers.ContentLength.HasValue)
            {
                Response.ContentLength = response.Content.Headers.ContentLength.Value;
            }

            await using var remoteStream = await response.Content.ReadAsStreamAsync(ct);
            await remoteStream.CopyToAsync(Response.Body, ct);
            return new EmptyResult();
        }
        catch (TaskCanceledException ex) when (!ct.IsCancellationRequested)
        {
            _logger.LogWarning(ex, "⚠️ [SNAPSHOT-PROXY] Timeout (5s) khi tải ảnh [{FileName}] từ AI Server.", fileName);
            return StatusCode(StatusCodes.Status504GatewayTimeout, new { message = "Hết thời gian chờ phản hồi từ AI Server." });
        }
        catch (HttpRequestException ex)
        {
            _logger.LogWarning(ex, "⚠️ [SNAPSHOT-PROXY] Lỗi kết nối AI Server khi tải ảnh [{FileName}].", fileName);
            return StatusCode(StatusCodes.Status502BadGateway, new { message = "Không thể kết nối tới AI Server." });
        }
    }
}
