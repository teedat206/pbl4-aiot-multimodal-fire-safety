using System.Diagnostics;
using System.Net.Http.Json;
using System.Text.Json;
using System.Text.Json.Serialization;
using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Options;
using Pbl4.FireSafety.Application.Contracts.Services;
using Pbl4.FireSafety.Application.Options;

namespace Pbl4.FireSafety.API.Services;

/// <summary>
/// HTTP client gọi POST {AiServer:BaseUrl}/internal/snapshot qua IHttpClientFactory (timeout 7s cho mạng 4G + Cloudflare Tunnel).
/// Luôn log đầy đủ BaseUrl, StatusCode, response body hoặc chi tiết lỗi timeout/DNS/SSL để dễ truy vết, không nuốt lỗi.
/// </summary>
public sealed class AiSnapshotHttpClient : IAiSnapshotClient
{
    public const string SnapshotTriggerClientName = "AiServerSnapshotTrigger";
    public const string SnapshotProxyClientName = "AiServerSnapshotProxy";

    private readonly IHttpClientFactory _httpClientFactory;
    private readonly IOptionsMonitor<AiServerOptions> _aiServerOptions;
    private readonly ILogger<AiSnapshotHttpClient> _logger;

    private sealed record SnapshotTriggerRequest(
        [property: JsonPropertyName("level")] string Level,
        [property: JsonPropertyName("use_annotated")] bool UseAnnotated,
        [property: JsonPropertyName("expected_class"), JsonIgnore(Condition = JsonIgnoreCondition.WhenWritingNull)] int? ExpectedClass = null);

    public AiSnapshotHttpClient(
        IHttpClientFactory httpClientFactory,
        IOptionsMonitor<AiServerOptions> aiServerOptions,
        ILogger<AiSnapshotHttpClient> logger)
    {
        _httpClientFactory = httpClientFactory;
        _aiServerOptions = aiServerOptions;
        _logger = logger;
    }

    public async Task<string?> CaptureSnapshotAsync(
        string level,
        bool useAnnotated,
        int? expectedClass = null,
        CancellationToken ct = default)
    {
        var baseUrl = NormalizeBaseUrl(_aiServerOptions.CurrentValue.BaseUrl);
        var targetUrl = $"{baseUrl}/internal/snapshot";
        var normalizedExpectedClass = expectedClass is 1 or 2 ? expectedClass : null;
        var sw = Stopwatch.StartNew();

        try
        {
            var client = _httpClientFactory.CreateClient(SnapshotTriggerClientName);
            var requestBody = new SnapshotTriggerRequest(level, useAnnotated, normalizedExpectedClass);

            _logger.LogInformation(
                "📸 [AI-SNAPSHOT] Gửi POST {Url} (level={Level}, use_annotated={UseAnnotated}, expected_class={ExpectedClass}, timeout={TimeoutSec}s)",
                targetUrl,
                level,
                useAnnotated,
                normalizedExpectedClass?.ToString() ?? "null",
                client.Timeout.TotalSeconds);

            using var response = await client.PostAsJsonAsync(targetUrl, requestBody, ct);
            var responseText = await response.Content.ReadAsStringAsync(ct);

            if (!response.IsSuccessStatusCode)
            {
                _logger.LogWarning(
                    "⚠️ [AI-SNAPSHOT] POST {Url} thất bại sau {ElapsedMs}ms | Status={StatusCode} ({Reason}) | level={Level}, expected_class={ExpectedClass} | Body={Body}",
                    targetUrl,
                    sw.ElapsedMilliseconds,
                    (int)response.StatusCode,
                    response.ReasonPhrase,
                    level,
                    normalizedExpectedClass?.ToString() ?? "null",
                    TruncateBody(responseText));
                return null;
            }

            var fileName = ExtractSnapshotFileName(responseText);

            if (string.IsNullOrWhiteSpace(fileName))
            {
                _logger.LogWarning(
                    "⚠️ [AI-SNAPSHOT] POST {Url} trả 200 OK sau {ElapsedMs}ms nhưng không đọc được tên file snapshot | Body={Body}",
                    targetUrl,
                    sw.ElapsedMilliseconds,
                    TruncateBody(responseText));
                return null;
            }

            _logger.LogInformation(
                "✅ [AI-SNAPSHOT] POST {Url} thành công ({ElapsedMs}ms) | level={Level} | expected_class={ExpectedClass} | file={FileName}",
                targetUrl,
                sw.ElapsedMilliseconds,
                level,
                normalizedExpectedClass?.ToString() ?? "null",
                fileName);

            return fileName;
        }
        catch (TaskCanceledException ex) when (!ct.IsCancellationRequested)
        {
            _logger.LogError(
                ex,
                "❌ [AI-SNAPSHOT] TIMEOUT sau {ElapsedMs}ms khi gọi POST {Url} (level={Level}, use_annotated={UseAnnotated}, expected_class={ExpectedClass}). Kiểm tra mạng 4G / Cloudflare Tunnel máy AI.",
                sw.ElapsedMilliseconds,
                targetUrl,
                level,
                useAnnotated,
                normalizedExpectedClass?.ToString() ?? "null");
            return null;
        }
        catch (HttpRequestException ex)
        {
            _logger.LogError(
                ex,
                "❌ [AI-SNAPSHOT] LỖI KẾT NỐI/DNS/SSL sau {ElapsedMs}ms khi gọi POST {Url} (level={Level}, expected_class={ExpectedClass}) | HttpError={HttpError} | Status={Status} | Detail={Detail}",
                sw.ElapsedMilliseconds,
                targetUrl,
                level,
                normalizedExpectedClass?.ToString() ?? "null",
                ex.HttpRequestError,
                ex.StatusCode?.ToString() ?? "none",
                ex.InnerException?.Message ?? ex.Message);
            return null;
        }
        catch (Exception ex)
        {
            _logger.LogError(
                ex,
                "❌ [AI-SNAPSHOT] Lỗi không mong muốn sau {ElapsedMs}ms khi gọi POST {Url} (level={Level}, expected_class={ExpectedClass}): {Message}",
                sw.ElapsedMilliseconds,
                targetUrl,
                level,
                normalizedExpectedClass?.ToString() ?? "null",
                ex.Message);
            return null;
        }
    }

    public static string NormalizeBaseUrl(string? rawBaseUrl)
    {
        var candidate = string.IsNullOrWhiteSpace(rawBaseUrl)
            ? "http://localhost:8000"
            : rawBaseUrl.Trim();
        return candidate.TrimEnd('/');
    }

    private static string TruncateBody(string? body)
    {
        if (string.IsNullOrEmpty(body))
        {
            return "<empty>";
        }

        return body.Length <= 500 ? body : body[..500] + "...";
    }

    private static string? ExtractSnapshotFileName(string responseText)
    {
        if (string.IsNullOrWhiteSpace(responseText))
        {
            return null;
        }

        try
        {
            using var doc = JsonDocument.Parse(responseText);
            if (doc.RootElement.ValueKind != JsonValueKind.Object)
            {
                return null;
            }

            string[] candidateKeys =
            [
                "file_name",
                "fileName",
                "snapshot_file",
                "snapshotFile",
                "filename",
                "file",
                "snapshot_url",
                "snapshotUrl"
            ];

            foreach (var key in candidateKeys)
            {
                if (doc.RootElement.TryGetProperty(key, out var prop) && prop.ValueKind == JsonValueKind.String)
                {
                    var raw = prop.GetString();
                    if (!string.IsNullOrWhiteSpace(raw))
                    {
                        var clean = Path.GetFileName(raw.Trim());
                        if (!string.IsNullOrWhiteSpace(clean) && !clean.Contains(".."))
                        {
                            return clean;
                        }
                    }
                }
            }
        }
        catch (JsonException)
        {
            // Bỏ qua nếu phản hồi không phải JSON hợp lệ
        }

        return null;
    }
}
