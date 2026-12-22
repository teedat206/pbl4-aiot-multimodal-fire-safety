using Microsoft.AspNetCore.Http.Connections;
using Microsoft.AspNetCore.HttpOverrides;
using Pbl4.FireSafety.API.Hubs;
using Pbl4.FireSafety.API.Services;
using Pbl4.FireSafety.Application.Contracts.Services;
using Pbl4.FireSafety.Application.Options;
using Pbl4.FireSafety.Infrastructure.Extensions;
using Pbl4.FireSafety.Infrastructure.Persistence;
using Serilog;

// ─── Bootstrap Logger ───────────────────────────────────────────────────────
// Tạo logger tạm thời để bắt lỗi trong giai đoạn khởi tạo Host.
Log.Logger = new LoggerConfiguration()
    .WriteTo.Console()
    .CreateBootstrapLogger();

try
{
    Log.Information("=== Pbl4 Fire Safety Backend đang khởi động... ===");

    var builder = WebApplication.CreateBuilder(args);

    // ─── Serilog: thay thế hoàn toàn logging mặc định của .NET ──────────────
    // Đọc cấu hình từ section "Serilog" trong appsettings.json.
    builder.Host.UseSerilog((context, services, configuration) =>
        configuration
            .ReadFrom.Configuration(context.Configuration)
            .ReadFrom.Services(services)
            .Enrich.FromLogContext()
            .Enrich.WithMachineName()
            .Enrich.WithProperty("Application", "Pbl4.FireSafety.API")
    );

    // ─── Controllers, Cache & API ────────────────────────────────────────────
    builder.Services.AddControllers();
    builder.Services.AddMemoryCache();
    builder.Services.AddEndpointsApiExplorer();

    // ─── Forwarded Headers cho Cloudflare Quick Tunnel / Reverse Proxy ──────
    builder.Services.Configure<ForwardedHeadersOptions>(opt =>
    {
        opt.ForwardedHeaders = ForwardedHeaders.XForwardedFor | ForwardedHeaders.XForwardedProto;
        opt.KnownIPNetworks.Clear();
        opt.KnownProxies.Clear();
    });
    builder.Services.AddSwaggerGen(opt =>
    {
        opt.SwaggerDoc("v1", new()
        {
            Title = "PBL4 Fire Safety API",
            Version = "v1",
            Description = "Backend API cho Hệ thống AIoT Giám sát Hỏa hoạn PBL4"
        });
    });

    // ─── SignalR Hub ─────────────────────────────────────────────────────────
    builder.Services.AddSignalR(opt =>
    {
        opt.EnableDetailedErrors = builder.Environment.IsDevelopment();
        opt.KeepAliveInterval = TimeSpan.FromSeconds(15);
        opt.ClientTimeoutInterval = TimeSpan.FromSeconds(30);
        opt.HandshakeTimeout = TimeSpan.FromSeconds(10);
    });

    // ─── CORS: đọc động từ Cors:AllowedOrigins cho Flutter Web / Mobile kết nối SignalR ──
    var allowedOrigins = builder.Configuration
        .GetSection("Cors:AllowedOrigins")
        .Get<string[]>();

    if (allowedOrigins == null || allowedOrigins.Length == 0)
    {
        allowedOrigins =
        [
            "http://localhost:3000",
            "https://web-alpha-gilt-51.vercel.app"
        ];
    }

    var allowedOriginSet = new HashSet<string>(
        allowedOrigins.Select(o => o.Trim().TrimEnd('/')),
        StringComparer.OrdinalIgnoreCase);

    builder.Services.AddCors(opt =>
    {
        opt.AddPolicy("Pbl4CorsPolicy", policy =>
        {
            policy
                .SetIsOriginAllowed(origin =>
                {
                    if (string.IsNullOrWhiteSpace(origin))
                    {
                        return false;
                    }

                    var normalized = origin.Trim().TrimEnd('/');
                    if (allowedOriginSet.Contains(normalized))
                    {
                        return true;
                    }

                    if (Uri.TryCreate(normalized, UriKind.Absolute, out var uri))
                    {
                        return uri.Host.Equals("localhost", StringComparison.OrdinalIgnoreCase) ||
                               uri.Host.Equals("127.0.0.1", StringComparison.OrdinalIgnoreCase);
                    }

                    return false;
                })
                .AllowAnyHeader()
                .AllowAnyMethod()
                .AllowCredentials();
        });
    });

    // ─── AI Server HTTP Clients (Kiến trúc 2 máy: giao tiếp 100% qua HTTP) ──
    builder.Services.Configure<AiServerOptions>(
        builder.Configuration.GetSection(AiServerOptions.SectionName));

    var aiServerBaseUrl = AiSnapshotHttpClient.NormalizeBaseUrl(
        builder.Configuration.GetSection(AiServerOptions.SectionName)["BaseUrl"]);
    var aiServerBaseUri = new Uri(aiServerBaseUrl + "/");

    builder.Services.AddHttpClient(AiSnapshotHttpClient.SnapshotProxyClientName, client =>
    {
        client.BaseAddress = aiServerBaseUri;
        client.Timeout = TimeSpan.FromSeconds(8);
    });

    builder.Services.AddHttpClient(AiSnapshotHttpClient.SnapshotTriggerClientName, client =>
    {
        client.BaseAddress = aiServerBaseUri;
        client.Timeout = TimeSpan.FromSeconds(7);
    });

    builder.Services.AddSingleton<IAiSnapshotClient, AiSnapshotHttpClient>();

    // ─── Infrastructure Services (Options, EF, MQTT, AI, FCM) ───────────────
    builder.Services.AddInfrastructureServices(builder.Configuration);

    // ─── SignalR Hub Service (BE-07) ─────────────────────────────────────────
    builder.Services.AddSingleton<IFireSafetyHubService, FireSafetyHubService>();

    // ─── Health Checks ───────────────────────────────────────────────────────
    builder.Services.AddHealthChecks();

    // ─── Build Application ───────────────────────────────────────────────────
    var app = builder.Build();

    // ─── Tự động khởi tạo Database SQLite / Bảng dữ liệu nếu chưa có ─────────
    try
    {
        using var scope = app.Services.CreateScope();
        var db = scope.ServiceProvider.GetRequiredService<AppDbContext>();
        db.Database.EnsureCreated();
        db.EnsureSqliteSchemaUpToDate();
        Log.Information("Cơ sở dữ liệu đã sẵn sàng hoạt động!");
    }
    catch (Exception dbEx)
    {
        Log.Warning(dbEx, "Không thể khởi tạo cơ sở dữ liệu tự động. Sẽ tiếp tục chạy bộ nhớ tạm.");
    }

    // ─── Middleware Pipeline ─────────────────────────────────────────────────
    // Đọc X-Forwarded-For / X-Forwarded-Proto từ Cloudflare Quick Tunnel.
    // KHÔNG bật UseHttpsRedirection() vì tunnel nối HTTP tới localhost:5122 (bật sẽ gây redirect loop / hỏng SignalR negotiate).
    app.UseForwardedHeaders();

    // Ghi log mỗi HTTP request vào Serilog (thay thế UseHttpLogging).
    app.UseSerilogRequestLogging(opt =>
    {
        opt.MessageTemplate =
            "HTTP {RequestMethod} {RequestPath} → {StatusCode} ({Elapsed:0.0000}ms)";
    });

    if (app.Environment.IsDevelopment())
    {
        app.UseSwagger();
        app.UseSwaggerUI(c => c.SwaggerEndpoint("/swagger/v1/swagger.json", "PBL4 Fire Safety API v1"));
        app.UseDeveloperExceptionPage();
    }

    app.UseRouting();
    app.UseCors("Pbl4CorsPolicy");
    app.UseAuthorization();

    // ─── Endpoints ───────────────────────────────────────────────────────────
    app.MapControllers();

    // SignalR Hub endpoint (BE-07): ưu tiên WebSockets, dự phòng LongPolling (tắt SSE vì Cloudflare Quick Tunnel không ổn định với SSE)
    app.MapHub<FireSafetyHub>("/hubs/firesafety", opt =>
    {
        opt.Transports = HttpTransportType.WebSockets | HttpTransportType.LongPolling;
    });

    app.MapHealthChecks("/health");

    Log.Information("🌐 AiServer:BaseUrl đang áp dụng = {BaseUrl}", aiServerBaseUrl);
    Log.Information("=== Backend khởi động thành công. Đang lắng nghe... ===");
    app.Run();
}
catch (Exception ex) when (ex is not HostAbortedException)
{
    Log.Fatal(ex, "Backend dừng đột ngột do lỗi không xử lý được!");
}
finally
{
    Log.CloseAndFlush();
}
