using System.Net;
using Microsoft.AspNetCore.Mvc;
using Microsoft.Extensions.Caching.Memory;
using Microsoft.Extensions.Options;
using Pbl4.FireSafety.API.Services;
using Pbl4.FireSafety.Application.Options;

namespace Pbl4.FireSafety.API.Controllers;

/// <summary>
/// Proxy ảnh snapshot qua HTTP từ AI Server (GET {AiServer:BaseUrl}/internal/snapshots/{fileName})
/// kèm cache RAM tạm (30 phút) để Flutter Web chỉ cần gọi về 1 domain duy nhất của Backend,
/// tránh lỗi CORS hoặc mất ảnh khi tunnel AI Server chập chờn.
/// </summary>
[ApiController]
[Route("api/snapshots")]
public class SnapshotsController : ControllerBase
{
    private const int MaxCacheableBytes = 5 * 1024 * 1024; // 5 MB / ảnh
    private readonly IHttpClientFactory _httpClientFactory;
    private readonly IOptionsMonitor<AiServerOptions> _aiServerOptions;
    private readonly IMemoryCache _memoryCache;
    private readonly ILogger<SnapshotsController> _logger;

    public SnapshotsController(
        IHttpClientFactory httpClientFactory,
        IOptionsMonitor<AiServerOptions> aiServerOptions,
        IMemoryCache memoryCache,
        ILogger<SnapshotsController> logger)
    {
        _httpClientFactory = httpClientFactory;
        _aiServerOptions = aiServerOptions;
        _memoryCache = memoryCache;
        _logger = logger;
    }

    /// <summary>
    /// Lấy ảnh snapshot theo tên file bằng cách đọc từ RAM cache hoặc proxy trực tiếp từ AI Server qua HTTP (timeout 8s).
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

        var cacheKey = $"snapshot_jpeg:{fileName}";
        if (_memoryCache.TryGetValue<byte[]>(cacheKey, out var cachedBytes) && cachedBytes is { Length: > 0 })
        {
            Response.Headers.CacheControl = "public, max-age=3600";
            return File(cachedBytes, "image/jpeg");
        }

        var baseUrl = AiSnapshotHttpClient.NormalizeBaseUrl(_aiServerOptions.CurrentValue.BaseUrl);
        var encodedName = Uri.EscapeDataString(fileName);
        var targetUrl = $"{baseUrl}/internal/snapshots/{encodedName}";

        try
        {
            var client = _httpClientFactory.CreateClient(AiSnapshotHttpClient.SnapshotProxyClientName);

            using var response = await client.GetAsync(
                targetUrl,
                HttpCompletionOption.ResponseHeadersRead,
                ct);

            if (response.StatusCode == HttpStatusCode.NotFound)
            {
                _logger.LogWarning("⚠️ [SNAPSHOT-PROXY] 404 NotFound từ {Url}", targetUrl);
                return NotFound(new { message = $"Không tìm thấy ảnh snapshot '{fileName}'." });
            }

            if (!response.IsSuccessStatusCode)
            {
                _logger.LogWarning(
                    "⚠️ [SNAPSHOT-PROXY] GET {Url} trả mã lỗi {StatusCode} ({Reason}).",
                    targetUrl,
                    (int)response.StatusCode,
                    response.ReasonPhrase);
                return StatusCode((int)response.StatusCode, new { message = "AI Server không thể trả về ảnh snapshot." });
            }

            var bytes = await response.Content.ReadAsByteArrayAsync(ct);
            if (bytes.Length > 0 && bytes.Length <= MaxCacheableBytes)
            {
                _memoryCache.Set(cacheKey, bytes, new MemoryCacheEntryOptions
                {
                    SlidingExpiration = TimeSpan.FromMinutes(30),
                    AbsoluteExpirationRelativeToNow = TimeSpan.FromHours(2)
                });
            }

            Response.Headers.CacheControl = "public, max-age=3600";
            return File(bytes, "image/jpeg");
        }
        catch (TaskCanceledException ex) when (!ct.IsCancellationRequested)
        {
            _logger.LogError(ex, "❌ [SNAPSHOT-PROXY] TIMEOUT (8s) khi tải ảnh từ {Url}.", targetUrl);
            return StatusCode(StatusCodes.Status504GatewayTimeout, new { message = "Hết thời gian chờ phản hồi từ AI Server." });
        }
        catch (HttpRequestException ex)
        {
            _logger.LogError(
                ex,
                "❌ [SNAPSHOT-PROXY] LỖI KẾT NỐI/DNS/SSL khi tải ảnh từ {Url} | HttpError={HttpError} | Detail={Detail}",
                targetUrl,
                ex.HttpRequestError,
                ex.InnerException?.Message ?? ex.Message);
            return StatusCode(StatusCodes.Status502BadGateway, new { message = "Không thể kết nối tới AI Server." });
        }
    }
}
