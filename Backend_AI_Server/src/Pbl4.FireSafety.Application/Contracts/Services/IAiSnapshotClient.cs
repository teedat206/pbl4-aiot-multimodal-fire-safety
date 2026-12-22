namespace Pbl4.FireSafety.Application.Contracts.Services;

/// <summary>
/// Hợp đồng gọi HTTP sang AI Server để yêu cầu chụp ảnh snapshot (POST /internal/snapshot).
/// Tuyệt đối không đọc ổ đĩa local của AI Server (hỗ trợ kiến trúc 2 máy qua LAN / Cloudflare Tunnel).
/// </summary>
public interface IAiSnapshotClient
{
    /// <summary>
    /// Gọi POST {AiServer:BaseUrl}/internal/snapshot với body { "level": "T0".."T4", "use_annotated": bool, "expected_class": 1|2? }.
    /// Trả về tên file snapshot (VD: "snap_20261218_143005_T1.jpg" hoặc "snap_20261222_163600_T0.jpg") nếu thành công, hoặc null nếu lỗi/timeout.
    /// </summary>
    Task<string?> CaptureSnapshotAsync(
        string level,
        bool useAnnotated,
        int? expectedClass = null,
        CancellationToken ct = default);
}
