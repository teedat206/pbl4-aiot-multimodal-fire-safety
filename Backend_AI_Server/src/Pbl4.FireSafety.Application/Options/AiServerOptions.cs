namespace Pbl4.FireSafety.Application.Options;

/// <summary>
/// Cấu hình địa chỉ HTTP của AI Server (YOLOv8 + Camera Snapshot).
/// Bind từ section "AiServer" trong appsettings.json.
/// Khi chạy 2 máy khác nhau (LAN / 4G / Cloudflare Tunnel), chỉ cần đổi BaseUrl sang URL của máy AI.
/// </summary>
public sealed class AiServerOptions
{
    public const string SectionName = "AiServer";

    /// <summary>
    /// Base URL của AI Server (mặc định "http://localhost:8000", hoặc link https://...trycloudflare.com).
    /// </summary>
    public string BaseUrl { get; set; } = "http://localhost:8000";
}
