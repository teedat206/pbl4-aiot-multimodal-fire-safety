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

    // ─── Controllers & API ───────────────────────────────────────────────────
    builder.Services.AddControllers();
    builder.Services.AddEndpointsApiExplorer();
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

    builder.Services.AddCors(opt =>
    {
        opt.AddPolicy("Pbl4CorsPolicy", policy =>
        {
            policy
                .WithOrigins(allowedOrigins)
                .AllowAnyHeader()
                .AllowAnyMethod()
                .AllowCredentials();
        });
    });

    // ─── AI Server HTTP Clients (Kiến trúc 2 máy: giao tiếp 100% qua HTTP) ──
    builder.Services.Configure<AiServerOptions>(
        builder.Configuration.GetSection(AiServerOptions.SectionName));

    var aiServerBaseUrl = builder.Configuration
        .GetSection(AiServerOptions.SectionName)["BaseUrl"];
    if (string.IsNullOrWhiteSpace(aiServerBaseUrl))
    {
        aiServerBaseUrl = "http://localhost:8000";
    }
    var aiServerBaseUri = new Uri(aiServerBaseUrl.TrimEnd('/') + "/");

    builder.Services.AddHttpClient(AiSnapshotHttpClient.SnapshotProxyClientName, client =>
    {
        client.BaseAddress = aiServerBaseUri;
        client.Timeout = TimeSpan.FromSeconds(5);
    });

    builder.Services.AddHttpClient(AiSnapshotHttpClient.SnapshotTriggerClientName, client =>
    {
        client.BaseAddress = aiServerBaseUri;
        client.Timeout = TimeSpan.FromMilliseconds(2500);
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

    // SignalR Hub endpoint (BE-07)
    app.MapHub<FireSafetyHub>("/hubs/firesafety");

    app.MapHealthChecks("/health");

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
