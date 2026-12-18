using System.Net.Http.Json;
using System.Text.Json;
using System.Text.Json.Serialization;
using Microsoft.Extensions.Logging;
using Pbl4.FireSafety.Application.Contracts.Services;

namespace Pbl4.FireSafety.API.Services;

/// <summary>
/// HTTP client gọi POST {AiServer:BaseUrl}/internal/snapshot với timeout ngắn (2.5s) qua IHttpClientFactory.
/// Lỗi hoặc timeout từ AI Server sẽ chỉ log warning và trả về null, không làm treo luồng MQTT.
/// </summary>
public sealed class AiSnapshotHttpClient : IAiSnapshotClient
{
    public const string SnapshotTriggerClientName = "AiServerSnapshotTrigger";
    public const string SnapshotProxyClientName = "AiServerSnapshotProxy";

    private readonly IHttpClientFactory _httpClientFactory;
    private readonly ILogger<AiSnapshotHttpClient> _logger;

    private sealed record SnapshotTriggerRequest(
        [property: JsonPropertyName("level")] string Level,
        [property: JsonPropertyName("use_annotated")] bool UseAnnotated);

    public AiSnapshotHttpClient(
        IHttpClientFactory httpClientFactory,
        ILogger<AiSnapshotHttpClient> logger)
    {
        _httpClientFactory = httpClientFactory;
        _logger = logger;
    }

    public async Task<string?> CaptureSnapshotAsync(string level, bool useAnnotated, CancellationToken ct = default)
    {
        try
        {
            var client = _httpClientFactory.CreateClient(SnapshotTriggerClientName);
            var requestBody = new SnapshotTriggerRequest(level, useAnnotated);

            using var response = await client.PostAsJsonAsync("internal/snapshot", requestBody, ct);
            if (!response.IsSuccessStatusCode)
            {
                _logger.LogWarning(
                    "⚠️ [AI-SNAPSHOT] AI Server trả mã lỗi {StatusCode} khi chụp snapshot (level={Level}, use_annotated={UseAnnotated}).",
                    (int)response.StatusCode,
                    level,
                    useAnnotated);
                return null;
            }

            var responseText = await response.Content.ReadAsStringAsync(ct);
            var fileName = ExtractSnapshotFileName(responseText);

            if (string.IsNullOrWhiteSpace(fileName))
            {
                _logger.LogWarning(
                    "⚠️ [AI-SNAPSHOT] Không đọc được tên file snapshot từ phản hồi AI Server: {Body}",
                    responseText);
                return null;
            }

            return fileName;
        }
        catch (TaskCanceledException ex) when (!ct.IsCancellationRequested)
        {
            _logger.LogWarning(
                ex,
                "⚠️ [AI-SNAPSHOT] Hết thời gian chờ (timeout 2.5s) khi gọi AI Server chụp snapshot (level={Level}).",
                level);
            return null;
        }
        catch (Exception ex)
        {
            _logger.LogWarning(
                ex,
                "⚠️ [AI-SNAPSHOT] Lỗi khi gọi AI Server chụp snapshot (level={Level}).",
                level);
            return null;
        }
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
