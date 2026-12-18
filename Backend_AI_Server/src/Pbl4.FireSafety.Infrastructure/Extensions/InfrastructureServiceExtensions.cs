using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;
using Pbl4.FireSafety.Application.Contracts.Services;
using Pbl4.FireSafety.Application.Features.Decision;
using Pbl4.FireSafety.Application.Features.Telemetry;
using Pbl4.FireSafety.Application.Options;
using Pbl4.FireSafety.Infrastructure.AI;
using Pbl4.FireSafety.Infrastructure.Mqtt;
using Pbl4.FireSafety.Infrastructure.Persistence;
using Pbl4.FireSafety.Infrastructure.Services;

namespace Pbl4.FireSafety.Infrastructure.Extensions;

/// <summary>
/// Extension method đăng ký tất cả Infrastructure services vào DI container.
/// Được gọi một lần duy nhất trong Program.cs (Composition Root).
/// </summary>
public static class InfrastructureServiceExtensions
{
    public static IServiceCollection AddInfrastructureServices(
        this IServiceCollection services,
        IConfiguration configuration)
    {
        // --- Options Pattern: bind strongly-typed config từ appsettings.json ---
        services.Configure<MqttOptions>(
            configuration.GetSection(MqttOptions.SectionName));

        services.Configure<AiModelOptions>(
            configuration.GetSection(AiModelOptions.SectionName));

        services.Configure<FirebaseOptions>(
            configuration.GetSection(FirebaseOptions.SectionName));

        services.Configure<SignalROptions>(
            configuration.GetSection(SignalROptions.SectionName));

        // --- Persistence (EF Core DbContext: Hỗ trợ SQLite tự động hoặc MySQL) ---
        var connectionString = configuration.GetConnectionString("Pbl4Database")
            ?? "Data Source=firesafety.db";

        services.AddDbContext<AppDbContext>(options =>
        {
            if (connectionString.Contains(".db", StringComparison.OrdinalIgnoreCase) ||
                connectionString.StartsWith("Data Source=", StringComparison.OrdinalIgnoreCase))
            {
                options.UseSqlite(connectionString);
            }
            else
            {
                options.UseMySQL(connectionString);
            }
        });

        // --- MQTT Ingestion BackgroundService — đăng ký ở BE-03 ---
        services.AddSingleton<ITelemetryValidator, TelemetryValidator>();
        services.AddHostedService<MqttIngestionService>();

        // --- Mock Telemetry Service (TASK 3 Prototype / Local Demo) ---
        services.AddSingleton<IMockTelemetryStore, MockTelemetryStore>();
        // Mock chỉ bật khi MockTelemetry:Enabled = true (mặc định tắt để không sinh số liệu giả khi chạy thật)
        if (configuration.GetValue<bool>("MockTelemetry:Enabled"))
        {
            services.AddHostedService<MockTelemetryBackgroundService>();
        }

        // --- AI Services (ONNX) — đăng ký ở BE-04, BE-05 ---
        services.AddSingleton<RandomForestOnnxService>();
        services.AddSingleton<IRandomForestService>(sp => sp.GetRequiredService<RandomForestOnnxService>());
        services.AddHostedService(sp => sp.GetRequiredService<RandomForestOnnxService>());

        services.AddSingleton<YoloOnnxService>();
        services.AddSingleton<IYoloService>(sp => sp.GetRequiredService<YoloOnnxService>());
        services.AddHostedService(sp => sp.GetRequiredService<YoloOnnxService>());

        // --- Fusion Decision Service — đăng ký ở BE-06 ---
        services.AddSingleton<IFusionDecisionService, FusionDecisionService>();

        // --- Notification Services — đăng ký ở BE-07, BE-08 ---
        // services.AddScoped<IFireSafetyHubService, FireSafetyHubService>();
        // services.AddScoped<IFcmNotificationService, FcmNotificationService>();

        return services;
    }
}
