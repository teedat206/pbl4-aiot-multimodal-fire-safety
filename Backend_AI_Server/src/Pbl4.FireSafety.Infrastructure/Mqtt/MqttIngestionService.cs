using System.Collections.Concurrent;
using System.Text;
using System.Text.Json;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Hosting;
using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Options;
using MQTTnet;
using MQTTnet.Client;
using Pbl4.FireSafety.Application.Contracts.Services;
using Pbl4.FireSafety.Application.DTOs;
using Pbl4.FireSafety.Application.Features.Decision;
using Pbl4.FireSafety.Application.Options;
using Pbl4.FireSafety.Domain.Entities;
using Pbl4.FireSafety.Domain.Enums;
using Pbl4.FireSafety.Domain.Models;
using Pbl4.FireSafety.Infrastructure.Persistence;

namespace Pbl4.FireSafety.Infrastructure.Mqtt;

/// <summary>
/// BackgroundService chạy nền 24/7, duy trì kết nối liên tục với MQTT Broker,
/// lắng nghe luồng dữ liệu cảm biến và frame ảnh camera từ các mạch ESP32, kiểm định tính hợp lệ,
/// thực thi suy luận AI đa phương thức và kết hợp qua Fusion Decision Matrix.
/// </summary>
public class MqttIngestionService : BackgroundService
{
    private readonly ILogger<MqttIngestionService> _logger;
    private readonly MqttOptions _mqttOptions;
    private readonly AiModelOptions _aiModelOptions;
    private readonly IServiceScopeFactory _scopeFactory;
    private readonly ITelemetryValidator _validator;
    private readonly IRandomForestService _rfService;
    private readonly IMockTelemetryStore _telemetryStore;
    private readonly IYoloService _yoloService;
    private readonly IFusionDecisionService _fusionService;
    private readonly IFireSafetyHubService? _hubService;
    private readonly IAiSnapshotClient? _snapshotClient;
    private readonly ConcurrentDictionary<string, (VisionPayloadDto Payload, DateTime ReceivedUtc)> _latestVisionByDevice = new(StringComparer.OrdinalIgnoreCase);
    private readonly ConcurrentDictionary<string, (TelemetryPayloadDto Payload, DateTime ReceivedUtc)> _latestTelemetryByDevice = new(StringComparer.OrdinalIgnoreCase);
    private readonly ConcurrentDictionary<string, (int Level, DateTime LoggedUtc)> _lastRfStatusByDevice = new(StringComparer.OrdinalIgnoreCase);
    private readonly ConcurrentDictionary<string, (int LastLevel, DateTime LastCaptureUtc)> _lastSnapshotStateByDevice = new(StringComparer.OrdinalIgnoreCase);
    private static readonly TimeSpan VisionFreshnessWindow = TimeSpan.FromSeconds(5);
    private static readonly TimeSpan TelemetryFreshnessWindow = TimeSpan.FromSeconds(30);
    private static readonly TimeSpan RfStatusPeriodicLogInterval = TimeSpan.FromSeconds(5);
    private static readonly TimeSpan SnapshotCooldownWindow = TimeSpan.FromSeconds(10);
    private static readonly TimeSpan SnapshotInlineWaitBudget = TimeSpan.FromMilliseconds(400);
    private static readonly TimeSpan TelemetryStaleWindow = TimeSpan.FromSeconds(10);
    private static readonly string[] TempKeys = ["temp", "temp_c", "temperature"];
    private static readonly string[] HumidityKeys = ["humidity", "humidity_pct", "hum"];
    private static readonly string[] GasKeys = ["gas", "gas_smoke_ppm", "mq_gas_ppm", "gas_ppm", "smoke", "smoke_ppm", "co", "co_ppm"];
    private readonly string _clientId;
    private readonly ConcurrentDictionary<string, DateTime> _staleFlaggedDevices = new(StringComparer.OrdinalIgnoreCase);
    private readonly ConcurrentDictionary<string, TelemetryBroadcastDto> _lastBroadcastByDevice = new(StringComparer.OrdinalIgnoreCase);
    private readonly ConcurrentDictionary<string, int> _lastEvaluatedLevelByDevice = new(StringComparer.OrdinalIgnoreCase);
    private readonly ConcurrentDictionary<string, DateTime> _lastAlertTimeByDevice = new(StringComparer.OrdinalIgnoreCase);
    private readonly ConcurrentDictionary<string, byte> _snapshotInFlightByDevice = new(StringComparer.OrdinalIgnoreCase);
    private readonly object _levelEvaluationLock = new();
    private IMqttClient? _mqttClient;

    private static readonly JsonSerializerOptions JsonOptions = new()
    {
        PropertyNameCaseInsensitive = true,
        PropertyNamingPolicy = JsonNamingPolicy.SnakeCaseLower
    };

    public MqttIngestionService(
        ILogger<MqttIngestionService> logger,
        IOptions<MqttOptions> mqttOptions,
        IServiceScopeFactory scopeFactory,
        ITelemetryValidator validator,
        IRandomForestService rfService,
        IMockTelemetryStore telemetryStore,
        IYoloService yoloService,
        IFusionDecisionService fusionService,
        IFireSafetyHubService? hubService = null,
        IOptions<AiModelOptions>? aiModelOptions = null,
        IAiSnapshotClient? snapshotClient = null)
    {
        _logger = logger;
        _mqttOptions = mqttOptions.Value;
        _aiModelOptions = aiModelOptions?.Value ?? new AiModelOptions();
        _scopeFactory = scopeFactory;
        _validator = validator;
        _rfService = rfService;
        _telemetryStore = telemetryStore;
        _yoloService = yoloService;
        _fusionService = fusionService;
        _hubService = hubService;
        _snapshotClient = snapshotClient;
        _clientId = BuildUniqueClientId(_mqttOptions.ClientId);
    }

    /// <summary>
    /// Tạo ClientId duy nhất theo từng lần chạy/máy: {prefix}-{tênMáy}-{PID}-{6 ký tự ngẫu nhiên},
    /// tránh việc EMQX Cloud ngắt session cũ khi có instance Backend thứ hai kết nối cùng ClientId.
    /// </summary>
    private static string BuildUniqueClientId(string? prefix)
    {
        var basePrefix = string.IsNullOrWhiteSpace(prefix) ? "pbl4-backend" : prefix.Trim();
        var machine = new string(Environment.MachineName.ToLowerInvariant().Where(char.IsLetterOrDigit).ToArray());
        if (machine.Length > 12)
        {
            machine = machine[..12];
        }

        var rand = Guid.NewGuid().ToString("N")[..6];
        return $"{basePrefix}-{machine}-{Environment.ProcessId}-{rand}";
    }

    protected override async Task ExecuteAsync(CancellationToken stoppingToken)
    {
        _logger.LogInformation("MqttIngestionService đang khởi động...");

        var factory = new MqttFactory();
        _mqttClient = factory.CreateMqttClient();

        // 1. Cấu hình các sự kiện vòng đời kết nối
        _mqttClient.ConnectedAsync += OnConnectedAsync;
        _mqttClient.DisconnectedAsync += OnDisconnectedAsync;
        _mqttClient.ApplicationMessageReceivedAsync += OnMessageReceivedAsync;

        // Theo dõi thiết bị Edge mất tín hiệu (stale > 10s) để Webapp hiển thị đúng trạng thái offline
        _ = Task.Run(() => StaleWatcherLoopAsync(stoppingToken), stoppingToken);

        // 2. Vòng lặp duy trì kết nối (Auto-Reconnect với Backoff)
        while (!stoppingToken.IsCancellationRequested)
        {
            try
            {
                if (!_mqttClient.IsConnected)
                {
                    await ConnectWithRetryAsync(stoppingToken);
                }
            }
            catch (Exception ex) when (ex is not OperationCanceledException)
            {
                _logger.LogError(ex, "Lỗi xảy ra trong vòng lặp giám sát MQTT Client");
            }

            // Chờ 5 giây trước khi kiểm tra lại trạng thái kết nối
            await Task.Delay(TimeSpan.FromSeconds(5), stoppingToken);
        }

        // 3. Dọn dẹp ngắt kết nối an toàn khi dừng server
        if (_mqttClient.IsConnected)
        {
            var disconnectOptions = factory.CreateClientDisconnectOptionsBuilder()
                .WithReason(MqttClientDisconnectOptionsReason.NormalDisconnection)
                .Build();

            await _mqttClient.DisconnectAsync(disconnectOptions, CancellationToken.None);
            _logger.LogInformation("Đã ngắt kết nối an toàn khỏi MQTT Broker");
        }
    }

    private async Task ConnectWithRetryAsync(CancellationToken cancellationToken)
    {
        var clientOptions = BuildMqttClientOptions();
        var retryDelay = TimeSpan.FromSeconds(2);
        const int maxRetrySeconds = 30;

        while (!_mqttClient!.IsConnected && !cancellationToken.IsCancellationRequested)
        {
            try
            {
                _logger.LogInformation(
                    "Đang thử kết nối tới MQTT Broker tại {Host}:{Port}...",
                    _mqttOptions.Host,
                    _mqttOptions.Port);

                var result = await _mqttClient.ConnectAsync(clientOptions, cancellationToken);

                if (result.ResultCode == MqttClientConnectResultCode.Success)
                {
                    _logger.LogInformation("Kết nối MQTT Broker thành công!");
                    return;
                }

                _logger.LogWarning("Kết nối MQTT Broker không thành công: {Reason}", result.ResultCode);
            }
            catch (Exception ex) when (ex is not OperationCanceledException)
            {
                _logger.LogWarning(
                    "Không thể kết nối tới MQTT Broker: {Message}. Thử lại sau {Delay} giây...",
                    ex.Message,
                    retryDelay.TotalSeconds);
            }

            await Task.Delay(retryDelay, cancellationToken);
            // Tăng dần thời gian chờ thử lại (Exponential backoff) tối đa 30s
            retryDelay = TimeSpan.FromSeconds(Math.Min(retryDelay.TotalSeconds * 2, maxRetrySeconds));
        }
    }

    private MqttClientOptions BuildMqttClientOptions()
    {
        var builder = new MqttClientOptionsBuilder()
            .WithTcpServer(_mqttOptions.Host, _mqttOptions.Port)
            .WithClientId(_clientId)
            .WithKeepAlivePeriod(TimeSpan.FromSeconds(_mqttOptions.KeepAliveSeconds))
            .WithCleanSession();

        if (!string.IsNullOrEmpty(_mqttOptions.Username))
        {
            builder.WithCredentials(_mqttOptions.Username, _mqttOptions.Password);
        }

        if (_mqttOptions.UseTls)
        {
            builder.WithTlsOptions(o => o.UseTls());
        }

        return builder.Build();
    }

    private async Task OnConnectedAsync(MqttClientConnectedEventArgs args)
    {
        _logger.LogInformation("Đã thiết lập kết nối tới MQTT Broker. Bắt đầu đăng ký các Topic...");

        var factory = new MqttFactory();

        // 1. Topic telemetry (cảm biến)
        var telemetryTopic = string.IsNullOrWhiteSpace(_mqttOptions.TelemetryTopic)
            ? "pbl4/telemetry"
            : _mqttOptions.TelemetryTopic;

        // 2. Topic camera frame (ảnh)
        var cameraTopic = string.IsNullOrWhiteSpace(_mqttOptions.CameraFrameTopic)
            ? "pbl4/camera/frame"
            : _mqttOptions.CameraFrameTopic;

        // 3. Topic vision JSON từ AI Server (YOLOv8)
        var visionTopic = string.IsNullOrWhiteSpace(_mqttOptions.VisionTopic)
            ? "pbl4/vision"
            : _mqttOptions.VisionTopic;

        var subscribeOptions = factory.CreateSubscribeOptionsBuilder()
            .WithTopicFilter(f => f.WithTopic(telemetryTopic).WithAtLeastOnceQoS())
            .WithTopicFilter(f => f.WithTopic("pbl4/+/telemetry").WithAtLeastOnceQoS())
            .WithTopicFilter(f => f.WithTopic(cameraTopic).WithAtLeastOnceQoS())
            .WithTopicFilter(f => f.WithTopic("pbl4/+/camera/frame").WithAtLeastOnceQoS())
            .WithTopicFilter(f => f.WithTopic(visionTopic).WithAtLeastOnceQoS())
            .WithTopicFilter(f => f.WithTopic("pbl4/+/vision").WithAtLeastOnceQoS())
            .Build();

        await _mqttClient!.SubscribeAsync(subscribeOptions);

        _logger.LogInformation(
            "Đã đăng ký thành công các Topic: [{TelemetryTopic}], [pbl4/+/telemetry], [{CameraTopic}], [pbl4/+/camera/frame], [{VisionTopic}], [pbl4/+/vision]",
            telemetryTopic,
            cameraTopic,
            visionTopic);
    }

    private Task OnDisconnectedAsync(MqttClientDisconnectedEventArgs args)
    {
        _logger.LogWarning(
            "Mất kết nối với MQTT Broker [ClientId={ClientId}]. Lý do: {Reason} | ReasonString: {ReasonString} | Ngoại lệ: {Error} | ĐãKếtNốiTrước: {WasConnected}. Sẽ tự động kết nối lại (backoff 2s→30s) và đăng ký lại toàn bộ topic...",
            _clientId,
            args.Reason,
            args.ReasonString ?? "(không có)",
            args.Exception?.Message ?? "(không có)",
            args.ClientWasConnected);
        return Task.CompletedTask;
    }

    private async Task OnMessageReceivedAsync(MqttApplicationMessageReceivedEventArgs args)
    {
        var topic = args.ApplicationMessage.Topic;
        var payloadBytes = args.ApplicationMessage.PayloadSegment.Array != null
            ? args.ApplicationMessage.PayloadSegment.ToArray()
            : Array.Empty<byte>();

        // 1. Kiểm tra nếu gói tin thuộc kênh Camera (Binary JPEG)
        if (topic.EndsWith("camera/frame", StringComparison.OrdinalIgnoreCase))
        {
            await ProcessCameraFrameAsync(topic, payloadBytes);
            return;
        }

        // Bỏ qua bản tin RETAINED cũ lưu trên EMQX Cloud (dữ liệu lỗi thời, không phải đo đạc thực tế hiện tại)
        if (args.ApplicationMessage.Retain)
        {
            _logger.LogWarning(
                "⚠️ [RETAINED-IGNORED] Bỏ qua bản tin retained cũ trên topic [{Topic}] ({Bytes}B). Hãy xóa retained message trên EMQX nếu còn tồn tại.",
                topic,
                payloadBytes.Length);
            return;
        }

        // 2. Kiểm tra nếu gói tin thuộc kênh Vision JSON từ AI Server (pbl4/vision)
        if (topic.EndsWith("/vision", StringComparison.OrdinalIgnoreCase) ||
            string.Equals(topic, _mqttOptions.VisionTopic, StringComparison.OrdinalIgnoreCase))
        {
            await ProcessVisionAsync(topic, payloadBytes);
            return;
        }

        // 3. Xử lý gói tin Telemetry (JSON cảm biến)
        var jsonString = Encoding.UTF8.GetString(payloadBytes);
        _logger.LogDebug("Nhận gói tin từ Topic [{Topic}]: {Payload}", topic, jsonString);

        try
        {
            // Không biến trường thiếu/sai tên thành 0 âm thầm: bắt buộc có đủ nhiệt độ, độ ẩm, khí (dạng số)
            if (!HasRequiredSensorFields(jsonString, out var missingFields))
            {
                _logger.LogWarning(
                    "⚠️ [TELEMETRY-REJECTED] Gói tin từ [{Topic}] thiếu/không phải số cho các trường: {Missing}. Từ chối để không đẩy 0 °C / 0 % / 0 ppm giả. Nội dung: {Json}",
                    topic,
                    missingFields,
                    jsonString);
                return;
            }

            var payloadDto = JsonSerializer.Deserialize<TelemetryPayloadDto>(jsonString, JsonOptions)
                ?.WithNormalizedAliases();

            // Nếu thiết bị gửi vào topic pbl4/{deviceId}/telemetry mà trong JSON chưa có DeviceId
            if (payloadDto != null && string.IsNullOrWhiteSpace(payloadDto.DeviceId))
            {
                var topicParts = topic.Split('/');
                var fallbackDeviceId = topicParts.Length == 3 && topicParts[0] == "pbl4" && topicParts[2] == "telemetry"
                    ? topicParts[1]
                    : "esp32-s3-001";
                payloadDto = payloadDto with { DeviceId = fallbackDeviceId };
                _logger.LogDebug(
                    "Gói pbl4/telemetry từ [{Topic}] thiếu trường device_id, tự gán mặc định [{DeviceId}].",
                    topic,
                    fallbackDeviceId);
            }

            // Kiểm tra tính hợp lệ dữ liệu (Contract Validation)
            if (!_validator.Validate(payloadDto, out var validationError))
            {
                _logger.LogWarning(
                    "Gói tin từ [{Topic}] không hợp lệ và bị từ chối: {Error}. Nội dung: {Json}",
                    topic,
                    validationError,
                    jsonString);
                return;
            }

            await ProcessTelemetryAsync(payloadDto!);
        }
        catch (JsonException jsonEx)
        {
            _logger.LogError(
                jsonEx,
                "Không thể parse JSON từ Topic [{Topic}]. Nội dung gói tin không đúng định dạng: {RawPayload}",
                topic,
                jsonString);
        }
        catch (Exception ex)
        {
            _logger.LogError(ex, "Lỗi bất ngờ xảy ra khi xử lý gói tin từ Topic [{Topic}]", topic);
        }
    }

    private async Task ProcessCameraFrameAsync(string topic, byte[] imageBytes)
    {
        var deviceId = "esp32-cam-01";
        var topicParts = topic.Split('/');
        if (topicParts.Length == 4 && topicParts[0] == "pbl4" && topicParts[2] == "camera")
        {
            deviceId = topicParts[1];
        }

        var detection = _yoloService.Detect(imageBytes);

        _logger.LogInformation(
            "Frame camera từ [{DeviceId}] ({Bytes}B) => YOLOv8: Lửa={HasFire} ({FireConf:P0}), Khói={HasSmoke} ({SmokeConf:P0}), Hộp={BoxCount} ({Time}ms, {Source})",
            deviceId,
            imageBytes.Length,
            detection.HasFire,
            detection.MaxFireConfidence,
            detection.HasSmoke,
            detection.MaxSmokeConfidence,
            detection.Detections.Count,
            detection.InferenceTimeMs,
            detection.ModelSource);

        // Lấy dữ liệu cảm biến gần nhất để chạy Fusion đa phương thức
        var latest = _telemetryStore.GetLatest();
        var sensorClass = latest != null ? (FireRiskClass)latest.AiResult.PredictedClass : FireRiskClass.Safe;
        float sensorConf = 0.90f;

        var fusionResult = _fusionService.Evaluate(
            sensorClass,
            sensorConf,
            detection.MaxFireConfidence,
            detection.MaxSmokeConfidence);

        // Cập nhật kết quả AI vision và Fusion vào bản ghi Telemetry mới nhất trên RAM
        if (latest != null)
        {
            var updated = new SystemTelemetryReport
            {
                Timestamp = DateTime.UtcNow,
                Status = latest.Status,
                SensitivityMode = latest.SensitivityMode,
                Sensors = latest.Sensors,
                AiResult = new AiInferenceResult
                {
                    PredictedClass = (int)fusionResult.FinalClass,
                    ClassLabel = fusionResult.ClassLabel,
                    YoloFireConfidence = detection.MaxFireConfidence,
                    YoloSmokeConfidence = detection.MaxSmokeConfidence
                }
            };
            _telemetryStore.Add(updated);
        }

        // Kích hoạt ghi nhận AlertEvent nếu kết quả Fusion từ Camera nâng mức nguy hiểm
        if (fusionResult.IsAlertTriggered)
        {
            var utcNowFrame = DateTime.UtcNow;
            var frameLevel = Math.Clamp((int)fusionResult.FinalClass, 3, 4);
            var frameStatusLevel = $"T{frameLevel}";
            var frameEventId = CreateEventId(deviceId, utcNowFrame);
            var (frameSnapUrl, frameCapturedAt, framePendingTask) = await ResolveSnapshotNonBlockingAsync(
                deviceId,
                frameLevel,
                frameStatusLevel,
                utcNowFrame);

            await PersistAndBroadcastVisionAlertAsync(
                deviceId,
                frameEventId,
                frameStatusLevel,
                fusionResult.FinalClass,
                sensorConf,
                detection.MaxFireConfidence,
                fusionResult.Explanation,
                frameSnapUrl,
                frameCapturedAt,
                framePendingTask,
                "CẢNH BÁO TỪ THỊ GIÁC CAMERA");
        }
    }

    private async Task ProcessVisionAsync(string topic, byte[] payloadBytes)
    {
        var jsonString = Encoding.UTF8.GetString(payloadBytes);
        _logger.LogDebug("Nhận gói tin Vision từ Topic [{Topic}]: {Payload}", topic, jsonString);

        VisionPayloadDto? visionDto;
        try
        {
            visionDto = JsonSerializer.Deserialize<VisionPayloadDto>(jsonString, JsonOptions);
        }
        catch (JsonException jsonEx)
        {
            _logger.LogError(
                jsonEx,
                "Không thể parse JSON Vision từ Topic [{Topic}]. Nội dung: {RawPayload}",
                topic,
                jsonString);
            return;
        }

        if (visionDto == null)
        {
            _logger.LogWarning("Gói tin Vision từ [{Topic}] rỗng và bị bỏ qua.", topic);
            return;
        }

        var deviceId = visionDto.DeviceId;
        if (string.IsNullOrWhiteSpace(deviceId))
        {
            var topicParts = topic.Split('/');
            deviceId = topicParts.Length == 3 && topicParts[0] == "pbl4" && topicParts[2] == "vision"
                ? topicParts[1]
                : "esp32-s3-001";
            visionDto = visionDto with { DeviceId = deviceId };
            _logger.LogDebug(
                "Gói pbl4/vision từ [{Topic}] thiếu trường device_id, tự gán mặc định [{DeviceId}].",
                topic,
                deviceId);
        }

        var utcNow = DateTime.UtcNow;
        _latestVisionByDevice[deviceId] = (visionDto, utcNow);

        // Lấy thông số cảm biến gần nhất của đúng device để ghép cặp đưa vào rf_model.onnx
        TelemetryPayloadDto? cachedSensor = null;
        if (_latestTelemetryByDevice.TryGetValue(deviceId, out var telemetryEntry))
        {
            var telemetryAge = utcNow - telemetryEntry.ReceivedUtc;
            if (telemetryAge <= TelemetryFreshnessWindow)
            {
                cachedSensor = telemetryEntry.Payload;
            }
            else
            {
                _logger.LogWarning(
                    "⚠️ [CACHE-EXPIRED] Telemetry của [{DeviceId}] đã quá hạn {Age:F1}s (>{MaxAge}s). Bỏ qua suy luận RF/publish cho gói vision này (không dùng cảm biến mặc định giả).",
                    deviceId,
                    telemetryAge.TotalSeconds,
                    TelemetryFreshnessWindow.TotalSeconds);
            }
        }
        else if (!_latestTelemetryByDevice.IsEmpty)
        {
            _logger.LogWarning(
                "⚠️ [PAIRING-MISMATCH] Nhận pbl4/vision cho [{DeviceId}] nhưng không có Telemetry khớp ID! Các device Telemetry hiện có: [{TelemetryDevices}]. Bỏ qua suy luận RF/publish cho gói vision này (không dùng cảm biến mặc định giả).",
                deviceId,
                string.Join(", ", _latestTelemetryByDevice.Keys));
        }
        else
        {
            _logger.LogWarning(
                "⚠️ [CACHE-MISS] Nhận pbl4/vision cho [{DeviceId}] nhưng chưa có gói pbl4/telemetry nào. Bỏ qua suy luận RF/publish cho gói vision này (không dùng cảm biến mặc định giả).",
                deviceId);
        }

        // Chưa có telemetry thật còn hạn của đúng device -> không chạy RF với số liệu giả, không publish rf-status
        if (cachedSensor == null)
        {
            return;
        }

        var sensorAiResult = _rfService.Predict(
            smoke: cachedSensor?.Smoke ?? 0f,
            gas: cachedSensor?.Gas ?? 0f,
            co: cachedSensor?.Co ?? 0f,
            temp: cachedSensor?.Temp ?? 28f,
            humidity: cachedSensor?.Humidity ?? 60f,
            aqi: cachedSensor?.Aqi ?? 0f,
            detected: visionDto.Detected,
            yoloClass: visionDto.YoloClass,
            yoloConf: visionDto.YoloConf,
            bboxArea: visionDto.BboxArea);

        var (effectiveYoloClass, yoloClassLabel, fireConf, smokeConf) = ExtractVisionMetrics(visionDto);

        var fusionResult = _fusionService.Evaluate(
            sensorAiResult.RiskClass,
            sensorAiResult.Confidence,
            fireConf,
            smokeConf);

        var latest = _telemetryStore.GetLatest();
        _telemetryStore.Add(new SystemTelemetryReport
        {
            Timestamp = utcNow,
            Status = latest?.Status ?? "ONLINE",
            SensitivityMode = latest?.SensitivityMode ?? "STANDARD",
            Sensors = cachedSensor != null
                ? new SensorMetrics
                {
                    Temp = cachedSensor.Temp,
                    Humidity = cachedSensor.Humidity,
                    GasMq2 = cachedSensor.Gas,
                    SmokeMq135 = cachedSensor.Smoke,
                    CoMq7 = cachedSensor.Co,
                    AqiPpm = cachedSensor.Aqi
                }
                : (latest?.Sensors ?? new SensorMetrics()),
            AiResult = new AiInferenceResult
            {
                PredictedClass = (int)fusionResult.FinalClass,
                ClassLabel = fusionResult.ClassLabel,
                YoloFireConfidence = fireConf,
                YoloSmokeConfidence = smokeConf,
                YoloClass = effectiveYoloClass,
                YoloClassLabel = yoloClassLabel
            }
        });

        _logger.LogInformation(
            "Đã nhận Vision từ [{DeviceId}] | Detected={Detected}, YoloClass={YoloClass} ({YoloLabel}), Conf={Conf:P0}, Area={Area:F4} => RF={RfClass} ({RfConf:P0}) | FUSION={FinalClass}",
            deviceId,
            visionDto.Detected,
            effectiveYoloClass,
            yoloClassLabel,
            visionDto.YoloConf,
            visionDto.BboxArea,
            sensorAiResult.RiskClass,
            sensorAiResult.Confidence,
            fusionResult.FinalClass);

        var tempC = cachedSensor!.Temp;
        var humidityPct = cachedSensor.Humidity;
        var mqGasPpm = cachedSensor.MqGasPpm;

        var evalResult = EvaluateLevelWithHysteresis(
            deviceId,
            sensorAiResult.PredictedLevel,
            fusionResult.FinalClass,
            effectiveYoloClass,
            visionDto.Detected,
            visionDto.YoloConf,
            tempC,
            mqGasPpm);

        // Chỉ phát ReceiveAlert & lưu AlertEvent khi mức chốt cuối thực sự đạt T3/T4
        // (tránh lệch pha với Anti-False-Alarm Gate khiến Web bị giật T3 ↔ T0)
        if (evalResult.Level >= 3)
        {
            var statusLevel = $"T{evalResult.Level}";
            var eventId = CreateEventId(deviceId, utcNow);
            var aiVisionStatus = BuildAiVisionStatusText(visionDto.Detected, effectiveYoloClass);
            var decisionText = RfAlertLevelEvaluator.BuildDecisionText(
                evalResult,
                tempC,
                mqGasPpm,
                aiVisionStatus,
                _aiModelOptions);

            var (snapshotUrl, capturedAt, pendingCaptureTask) = await ResolveSnapshotNonBlockingAsync(
                deviceId,
                evalResult.Level,
                statusLevel,
                utcNow);

            await PersistAndBroadcastVisionAlertAsync(
                deviceId,
                eventId,
                statusLevel,
                (FireRiskClass)evalResult.Level,
                sensorAiResult.Confidence,
                fireConf > 0f ? fireConf : smokeConf,
                decisionText,
                snapshotUrl,
                capturedAt,
                pendingCaptureTask,
                "CẢNH BÁO TỪ AI VISION");
        }

        await PublishRfStatusAsync(
            deviceId,
            sensorAiResult,
            fusionResult,
            effectiveYoloClass,
            visionDto.Detected,
            visionDto.YoloConf,
            visionDto.BboxArea,
            tempC,
            humidityPct,
            mqGasPpm,
            evalResult);
    }

    private async Task PersistAndBroadcastVisionAlertAsync(
        string deviceId,
        string eventId,
        string statusLevel,
        FireRiskClass triggerClass,
        float sensorConf,
        float visionConf,
        string message,
        string? snapshotUrl,
        string? capturedAt,
        Task<string?>? pendingCaptureTask,
        string logTag)
    {
        try
        {
            using var scope = _scopeFactory.CreateScope();
            var dbContext = scope.ServiceProvider.GetRequiredService<AppDbContext>();

            var alertEvent = new AlertEvent
            {
                DeviceId = deviceId,
                TriggerClass = triggerClass,
                SensorConfidence = sensorConf,
                VisionConfidence = visionConf,
                FcmSent = false,
                Message = message,
                TimestampUtc = DateTime.UtcNow
            };
            dbContext.AlertEvents.Add(alertEvent);
            await dbContext.SaveChangesAsync();

            _logger.LogWarning(
                "🚨 [{LogTag}] [{DeviceId}] EventId={EventId} => {Level}/{Class} ({Conf:P0}). Lý do: {Reason}",
                logTag,
                deviceId,
                eventId,
                statusLevel,
                triggerClass,
                sensorConf,
                message);

            // Broadcast Cảnh báo realtime qua SignalR Hub xuống Flutter Web / Mobile App (BE-07)
            if (_hubService != null)
            {
                var alertDto = new AlertBroadcastDto
                {
                    AlertId = alertEvent.Id,
                    EventId = eventId,
                    DeviceId = deviceId,
                    StatusLevel = statusLevel,
                    TriggerClass = triggerClass,
                    SensorConfidence = sensorConf,
                    VisionConfidence = visionConf,
                    Message = message,
                    SnapshotUrl = snapshotUrl,
                    CapturedAt = capturedAt,
                    TimestampUtc = alertEvent.TimestampUtc
                };

                await _hubService.BroadcastAlertAsync(alertDto);

                if (pendingCaptureTask != null)
                {
                    _ = CompletePendingSnapshotAndBroadcastAsync(pendingCaptureTask, baseBroadcast: null, baseAlert: alertDto);
                }
            }
        }
        catch (Exception ex)
        {
            _logger.LogWarning(ex, "Lỗi khi lưu/broadcast AlertEvent thị giác cho [{DeviceId}].", deviceId);
        }
    }

    private static (int YoloClass, string YoloLabel, float FireConf, float SmokeConf) ExtractVisionMetrics(VisionPayloadDto? vision)
    {
        if (vision == null || !vision.Detected)
        {
            return ((int)YoloVisionClass.None, "None", 0f, 0f);
        }

        // Quy ước mới: 0 = None, 1 = Fire, 2 = Smoke
        float fireConf = vision.YoloClass == (int)YoloVisionClass.Fire ? vision.YoloConf : 0f;
        float smokeConf = vision.YoloClass == (int)YoloVisionClass.Smoke ? vision.YoloConf : 0f;
        string yoloLabel = YoloVisionClassExtensions.ToDisplayLabel(vision.YoloClass);

        return (vision.YoloClass, yoloLabel, fireConf, smokeConf);
    }

    private VisionPayloadDto? GetFreshVisionOrReset(string deviceId, DateTime utcNow)
    {
        if (!_latestVisionByDevice.TryGetValue(deviceId, out var visionEntry))
        {
            if (!_latestVisionByDevice.IsEmpty)
            {
                _logger.LogWarning(
                    "⚠️ [PAIRING-MISMATCH] Nhận pbl4/telemetry cho [{DeviceId}] nhưng không có Vision khớp ID! Các device Vision hiện có: [{VisionDevices}]. Đang dùng Vision mặc định (Class=0 [None], Detected=False).",
                    deviceId,
                    string.Join(", ", _latestVisionByDevice.Keys));
            }
            return null;
        }

        var visionAge = utcNow - visionEntry.ReceivedUtc;
        if (visionAge > VisionFreshnessWindow)
        {
            if (visionEntry.Payload.Detected || visionEntry.Payload.YoloClass != (int)YoloVisionClass.None)
            {
                _logger.LogWarning(
                    "⚠️ [VISION-RESET] Vision của [{DeviceId}] đã quá hạn {Age:F1}s (>{MaxAge}s) -> tự reset Detected=False, Class=0 (None).",
                    deviceId,
                    visionAge.TotalSeconds,
                    VisionFreshnessWindow.TotalSeconds);
            }

            // Tự động reset về trạng thái mặc định (0 = None, detected = false) nếu quá 5 giây không có gói vision mới
            var resetVision = visionEntry.Payload with
            {
                Detected = false,
                YoloClass = (int)YoloVisionClass.None,
                YoloConf = 0f,
                BboxArea = 0f
            };
            _latestVisionByDevice[deviceId] = (resetVision, visionEntry.ReceivedUtc);
            return resetVision;
        }

        return visionEntry.Payload;
    }

    private async Task ProcessTelemetryAsync(TelemetryPayloadDto payload)
    {
        var utcNow = DateTime.UtcNow;
        _latestTelemetryByDevice[payload.DeviceId] = (payload, utcNow);
        if (_staleFlaggedDevices.TryRemove(payload.DeviceId, out _))
        {
            _logger.LogInformation("✅ [ONLINE] Thiết bị [{DeviceId}] đã gửi telemetry trở lại.", payload.DeviceId);
        }

        // Cảnh báo chất lượng không khí riêng từ MQ-135 (aqi_ppm không đưa vào ONNX)
        if (payload.Aqi >= 150f)
        {
            _logger.LogWarning(
                "🌫️ [AQI] Chất lượng không khí kém từ [{DeviceId}]: AQI={Aqi:F1} ppm",
                payload.DeviceId,
                payload.Aqi);
        }

        // Lấy kết quả Vision mới nhất (tự reset về 0 = None nếu quá 5s) để ghép với cảm biến đưa vào rf_model.onnx
        var freshVision = GetFreshVisionOrReset(payload.DeviceId, utcNow);

        // 1. Thực thi suy luận AI Random Forest (ONNX) kết hợp cảm biến + thị giác
        var sensorAiResult = _rfService.Predict(
            payload.Smoke,
            payload.Gas,
            payload.Co,
            payload.Temp,
            payload.Humidity,
            payload.Aqi,
            detected: freshVision?.Detected ?? false,
            yoloClass: freshVision?.YoloClass ?? (int)YoloVisionClass.None,
            yoloConf: freshVision?.YoloConf ?? 0f,
            bboxArea: freshVision?.BboxArea ?? 0f);

        // Lấy lại lớp & confidences thị giác từ pbl4/vision tươi hoặc frame gần nhất (nếu có)
        int effectiveYoloClass;
        string yoloClassLabel;
        double yoloFireConf;
        double yoloSmokeConf;
        if (freshVision != null)
        {
            (effectiveYoloClass, yoloClassLabel, var fireF, var smokeF) = ExtractVisionMetrics(freshVision);
            yoloFireConf = fireF;
            yoloSmokeConf = smokeF;
        }
        else
        {
            var latestReport = _telemetryStore.GetLatest();
            effectiveYoloClass = latestReport?.AiResult.YoloClass ?? (int)YoloVisionClass.None;
            yoloClassLabel = latestReport?.AiResult.YoloClassLabel ?? "None";
            yoloFireConf = latestReport?.AiResult.YoloFireConfidence ?? 0.0;
            yoloSmokeConf = latestReport?.AiResult.YoloSmokeConfidence ?? 0.0;
        }

        // 2. Chạy Ma trận quyết định đa phương thức (Fusion Decision Matrix)
        var fusionResult = _fusionService.Evaluate(
            sensorAiResult.RiskClass,
            sensorAiResult.Confidence,
            (float)yoloFireConf,
            (float)yoloSmokeConf);

        var finalRiskClass = fusionResult.FinalClass;

        // 3. Lưu vào In-Memory Store để Mobile App đọc realtime qua GET /api/telemetry/latest và recent
        _telemetryStore.Add(new SystemTelemetryReport
        {
            Timestamp = utcNow,
            Status = "ONLINE",
            SensitivityMode = "STANDARD",
            AiResult = new AiInferenceResult
            {
                PredictedClass = (int)finalRiskClass,
                ClassLabel = fusionResult.ClassLabel,
                YoloFireConfidence = yoloFireConf,
                YoloSmokeConfidence = yoloSmokeConf,
                YoloClass = effectiveYoloClass,
                YoloClassLabel = yoloClassLabel
            },
            Sensors = new SensorMetrics
            {
                Temp = payload.Temp,
                Humidity = payload.Humidity,
                GasMq2 = payload.Gas,
                SmokeMq135 = payload.Smoke,
                CoMq7 = payload.Co,
                AqiPpm = payload.Aqi
            }
        });

        // 3.5. Chốt mức trạng thái T0-T4 (đồng bộ giữa DB, SignalR ReceiveTelemetry, ReceiveAlert và Snapshot)
        var visionDetected = freshVision?.Detected ?? false;
        var visionConf = freshVision?.YoloConf ?? 0f;
        var visionBboxArea = freshVision?.BboxArea ?? 0f;

        var evalResult = EvaluateLevelWithHysteresis(
            payload.DeviceId,
            sensorAiResult.PredictedLevel,
            fusionResult.FinalClass,
            effectiveYoloClass,
            visionDetected,
            visionConf,
            payload.Temp,
            payload.MqGasPpm);

        var effectiveRiskClass = (FireRiskClass)evalResult.Level;
        var statusLevel = $"T{evalResult.Level}";
        var aiVisionStatus = BuildAiVisionStatusText(visionDetected, effectiveYoloClass);
        var decisionText = RfAlertLevelEvaluator.BuildDecisionText(
            evalResult,
            payload.Temp,
            payload.MqGasPpm,
            aiVisionStatus,
            _aiModelOptions);
        var eventId = evalResult.Level > 0 ? CreateEventId(payload.DeviceId, utcNow) : null;

        // 4. Lưu bền vững vào Database SQLite
        AlertEvent? alertEvent = null;
        try
        {
            using var scope = _scopeFactory.CreateScope();
            var dbContext = scope.ServiceProvider.GetRequiredService<AppDbContext>();

            var telemetryEntity = new TelemetryLog
            {
                DeviceId = payload.DeviceId,
                Smoke = payload.Smoke,
                Gas = payload.Gas,
                Co = payload.Co,
                Temperature = payload.Temp,
                Humidity = payload.Humidity,
                Aqi = payload.Aqi,
                RiskClass = effectiveRiskClass,
                TimestampUtc = utcNow
            };

            dbContext.TelemetryLogs.Add(telemetryEntity);

            var deviceStatus = await dbContext.DeviceStatuses
                .FirstOrDefaultAsync(d => d.DeviceId == payload.DeviceId);

            if (deviceStatus == null)
            {
                deviceStatus = new DeviceStatus
                {
                    DeviceId = payload.DeviceId,
                    IsOnline = true,
                    LastRiskClass = effectiveRiskClass,
                    LastSeenUtc = utcNow,
                    FirmwareVersion = "1.0.0"
                };
                dbContext.DeviceStatuses.Add(deviceStatus);
            }
            else
            {
                deviceStatus.IsOnline = true;
                deviceStatus.LastSeenUtc = utcNow;
                deviceStatus.LastRiskClass = effectiveRiskClass;
            }

            // Chỉ tạo AlertEvent khi mức chốt cuối thực sự đạt T3/T4 (không tạo alert giả khi Anti-False-Alarm ép T0)
            if (evalResult.Level >= 3)
            {
                alertEvent = new AlertEvent
                {
                    DeviceId = payload.DeviceId,
                    TriggerClass = effectiveRiskClass,
                    SensorConfidence = sensorAiResult.Confidence,
                    VisionConfidence = (float)yoloFireConf,
                    FcmSent = false,
                    Message = decisionText,
                    TimestampUtc = utcNow
                };
                dbContext.AlertEvents.Add(alertEvent);

                _logger.LogWarning(
                    "🚨 [CẢNH BÁO HỎA HOẠN KÍCH HOẠT] [{DeviceId}] EventId={EventId} => Mức độ: {Level}/{Class} ({Conf:P0}). Lý do: {Reason}",
                    payload.DeviceId,
                    eventId,
                    statusLevel,
                    effectiveRiskClass,
                    sensorAiResult.Confidence,
                    decisionText);
            }

            await dbContext.SaveChangesAsync();
        }
        catch (Exception dbEx)
        {
            _logger.LogWarning(dbEx, "Lỗi khi lưu Telemetry/Alert xuống Database cho [{DeviceId}]. Dữ liệu vẫn được giữ trên RAM.", payload.DeviceId);
        }

        // 5. Gọi chụp Snapshot (chống spam + không chặn nhịp 1s) & Broadcast SignalR đồng bộ eventId/snapshotUrl/capturedAt
        if (_hubService != null)
        {
            var thresholds = RfAlertLevelEvaluator.GetActiveThresholds(_aiModelOptions);
            var baseBroadcast = new TelemetryBroadcastDto
            {
                DeviceId = payload.DeviceId,
                Timestamp = DateTimeOffset.Now.ToString("O"),
                Temperature = payload.Temp,
                Humidity = payload.Humidity,
                GasPpm = payload.MqGasPpm,
                AiVisionStatus = aiVisionStatus,
                StatusLevel = statusLevel,
                Decision = decisionText,
                EventId = eventId,
                SnapshotUrl = null,
                CapturedAt = null,
                GasThresholdPpm = thresholds.GasLeakThresholdPpm,
                TempThresholdC = thresholds.TempThresholdC
            };

            var (snapshotUrl, capturedAt, pendingCaptureTask) = await ResolveSnapshotNonBlockingAsync(
                payload.DeviceId,
                evalResult.Level,
                statusLevel,
                utcNow);

            // T0 tuyệt đối không gắn snapshotUrl cũ
            var telemetryBroadcast = baseBroadcast with
            {
                SnapshotUrl = evalResult.Level <= 0 ? null : snapshotUrl,
                CapturedAt = evalResult.Level <= 0 ? null : capturedAt
            };
            _lastBroadcastByDevice[payload.DeviceId] = telemetryBroadcast;
            await _hubService.BroadcastTelemetryAsync(telemetryBroadcast);

            AlertBroadcastDto? alertBroadcast = null;
            if (evalResult.Level >= 3)
            {
                alertBroadcast = new AlertBroadcastDto
                {
                    AlertId = alertEvent?.Id ?? 0,
                    EventId = eventId ?? CreateEventId(payload.DeviceId, utcNow),
                    DeviceId = payload.DeviceId,
                    StatusLevel = statusLevel,
                    TriggerClass = effectiveRiskClass,
                    SensorConfidence = sensorAiResult.Confidence,
                    VisionConfidence = (float)yoloFireConf,
                    Message = decisionText,
                    SnapshotUrl = snapshotUrl,
                    CapturedAt = capturedAt,
                    TimestampUtc = utcNow
                };

                await _hubService.BroadcastAlertAsync(alertBroadcast);
            }

            // Nếu AI Server phản hồi chậm (>400ms nhưng <7s qua 4G), hoàn tất nền và phát bù đúng eventId/snapshotUrl/capturedAt
            if (evalResult.Level > 0 && pendingCaptureTask != null)
            {
                _ = CompletePendingSnapshotAndBroadcastAsync(pendingCaptureTask, baseBroadcast, alertBroadcast);
            }
        }

        _logger.LogInformation(
            "Đã ghi nhận Telemetry từ [{DeviceId}] | Cảm biến: {SensorClass} ({SensorConf:P0}) | Thị giác: Lửa {FireConf:P0} | => FUSION: {FinalClass} ({FinalConf:P0})",
            payload.DeviceId,
            sensorAiResult.RiskClass,
            sensorAiResult.Confidence,
            yoloFireConf,
            finalRiskClass,
            fusionResult.FinalConfidence);

        await PublishRfStatusAsync(
            payload.DeviceId,
            sensorAiResult,
            fusionResult,
            effectiveYoloClass,
            visionDetected,
            visionConf,
            visionBboxArea,
            payload.Temp,
            payload.Humidity,
            payload.MqGasPpm,
            evalResult);
    }

    private static bool HasRequiredSensorFields(string json, out string missing)
    {
        missing = string.Empty;
        try
        {
            using var doc = JsonDocument.Parse(json);
            if (doc.RootElement.ValueKind != JsonValueKind.Object)
            {
                missing = "payload không phải JSON object";
                return false;
            }

            var numericKeys = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            foreach (var p in doc.RootElement.EnumerateObject())
            {
                if (p.Value.ValueKind == JsonValueKind.Number)
                {
                    numericKeys.Add(p.Name);
                }
            }

            var miss = new List<string>();
            if (!TempKeys.Any(numericKeys.Contains)) miss.Add("temp_c");
            if (!HumidityKeys.Any(numericKeys.Contains)) miss.Add("humidity_pct");
            if (!GasKeys.Any(numericKeys.Contains)) miss.Add("gas_smoke_ppm");

            missing = string.Join(", ", miss);
            return miss.Count == 0;
        }
        catch (JsonException)
        {
            missing = "JSON không hợp lệ";
            return false;
        }
    }

    private async Task StaleWatcherLoopAsync(CancellationToken ct)
    {
        using var timer = new PeriodicTimer(TimeSpan.FromSeconds(1));
        try
        {
            while (await timer.WaitForNextTickAsync(ct))
            {
                var now = DateTime.UtcNow;
                foreach (var kv in _latestTelemetryByDevice)
                {
                    var age = now - kv.Value.ReceivedUtc;
                    if (age <= TelemetryStaleWindow || !_staleFlaggedDevices.TryAdd(kv.Key, now))
                    {
                        continue;
                    }

                    _lastEvaluatedLevelByDevice.TryRemove(kv.Key, out _);
                    _lastAlertTimeByDevice.TryRemove(kv.Key, out _);

                    _logger.LogWarning(
                        "📴 [OFFLINE/STALE] Thiết bị [{DeviceId}] không gửi telemetry mới trong {Age:F1}s (>{Max}s). Gắn cờ isStale=true gửi Webapp 1 lần, ngừng đẩy số cũ.",
                        kv.Key,
                        age.TotalSeconds,
                        TelemetryStaleWindow.TotalSeconds);

                    if (_hubService != null && _lastBroadcastByDevice.TryGetValue(kv.Key, out var last))
                    {
                        var staleDto = last with
                        {
                            Timestamp = DateTimeOffset.Now.ToString("O"),
                            Decision = $"Mất tín hiệu thiết bị (>{TelemetryStaleWindow.TotalSeconds:0}s không có dữ liệu mới)",
                            EventId = null,
                            SnapshotUrl = null,
                            CapturedAt = null,
                            IsStale = true,
                            DeviceOnline = false
                        };
                        await _hubService.BroadcastTelemetryAsync(staleDto, ct);
                    }
                }
            }
        }
        catch (OperationCanceledException)
        {
            // Dừng server
        }
    }

    private static string CreateEventId(string deviceId, DateTime utcNow)
    {
        var cleanDevice = string.IsNullOrWhiteSpace(deviceId) ? "esp32-s3-001" : deviceId.Trim();
        var suffix = Guid.NewGuid().ToString("N")[..6];
        return $"evt_{cleanDevice}_{utcNow:yyyyMMddHHmmss}_{suffix}";
    }

    private async Task<(string? SnapshotUrl, string? CapturedAt, Task<string?>? PendingTask)> ResolveSnapshotNonBlockingAsync(
        string deviceId,
        int level,
        string statusLevel,
        DateTime utcNow)
    {
        // T0: KHÔNG gọi chụp ảnh, reset mốc level để lần chuyển sang T1-T4 tiếp theo chụp ngay
        if (level <= 0)
        {
            if (_lastSnapshotStateByDevice.TryGetValue(deviceId, out var prevState) && prevState.LastLevel != 0)
            {
                _lastSnapshotStateByDevice[deviceId] = (0, prevState.LastCaptureUtc);
            }
            return (null, null, null);
        }

        if (_snapshotClient == null)
        {
            return (null, null, null);
        }

        // Chống spam: chỉ gọi chụp khi trạng thái vừa đổi mức HOẶC đã quá 10 giây kể từ lần chụp thành công trước
        var shouldCapture = !_lastSnapshotStateByDevice.TryGetValue(deviceId, out var prev) ||
                            prev.LastLevel != level ||
                            (utcNow - prev.LastCaptureUtc) >= SnapshotCooldownWindow;

        if (!shouldCapture)
        {
            return (null, null, null);
        }

        // Tránh bắn 2 POST /internal/snapshot song song trong cùng 1 giây cho cùng deviceId
        if (!_snapshotInFlightByDevice.TryAdd(deviceId, 0))
        {
            return (null, null, null);
        }

        var captureTask = ExecuteSnapshotCaptureAsync(deviceId, level, statusLevel);
        var completed = await Task.WhenAny(captureTask, Task.Delay(SnapshotInlineWaitBudget));

        if (completed == captureTask)
        {
            var fileName = await captureTask;
            if (string.IsNullOrWhiteSpace(fileName))
            {
                return (null, null, null);
            }

            return ($"/api/snapshots/{fileName}", DateTimeOffset.Now.ToString("O"), null);
        }

        return (null, null, captureTask);
    }

    private async Task<string?> ExecuteSnapshotCaptureAsync(string deviceId, int level, string statusLevel)
    {
        try
        {
            // Luôn gửi use_annotated = true cho các cảnh báo T1–T4
            var fileName = await _snapshotClient!.CaptureSnapshotAsync(statusLevel, useAnnotated: true);
            if (!string.IsNullOrWhiteSpace(fileName))
            {
                _lastSnapshotStateByDevice[deviceId] = (level, DateTime.UtcNow);
                return fileName;
            }

            // Nếu lỗi/timeout từ AI Server: chỉ đặt backoff ngắn 3s thay vì khóa hẳn 10s
            _lastSnapshotStateByDevice[deviceId] = (level, DateTime.UtcNow - SnapshotCooldownWindow + TimeSpan.FromSeconds(3));
            return null;
        }
        finally
        {
            _snapshotInFlightByDevice.TryRemove(deviceId, out _);
        }
    }

    private async Task CompletePendingSnapshotAndBroadcastAsync(
        Task<string?> pendingCaptureTask,
        TelemetryBroadcastDto? baseBroadcast,
        AlertBroadcastDto? baseAlert)
    {
        var deviceId = baseBroadcast?.DeviceId ?? baseAlert?.DeviceId ?? "unknown";
        try
        {
            var fileName = await pendingCaptureTask;
            if (string.IsNullOrWhiteSpace(fileName) || _hubService == null)
            {
                return;
            }

            // Không phát bù snapshot cũ nếu thiết bị hiện tại đã hạ về T0
            if ((baseBroadcast != null && string.Equals(baseBroadcast.StatusLevel, "T0", StringComparison.OrdinalIgnoreCase)) ||
                (_lastEvaluatedLevelByDevice.TryGetValue(deviceId, out var currentLevel) && currentLevel <= 0))
            {
                return;
            }

            var snapshotUrl = $"/api/snapshots/{fileName}";
            var capturedAt = DateTimeOffset.Now.ToString("O");

            if (baseBroadcast != null)
            {
                var updatedBroadcast = baseBroadcast with
                {
                    Timestamp = capturedAt,
                    SnapshotUrl = snapshotUrl,
                    CapturedAt = capturedAt
                };
                await _hubService.BroadcastTelemetryAsync(updatedBroadcast);
            }

            if (baseAlert != null)
            {
                var updatedAlert = baseAlert with
                {
                    SnapshotUrl = snapshotUrl,
                    CapturedAt = capturedAt
                };
                await _hubService.BroadcastAlertAsync(updatedAlert);
            }
        }
        catch (Exception ex)
        {
            _logger.LogWarning(ex, "⚠️ [AI-SNAPSHOT] Lỗi khi hoàn tất broadcast snapshot nền cho [{DeviceId}].", deviceId);
        }
    }

    private static string BuildAiVisionStatusText(bool visionDetected, int yoloClass)
    {
        if (!visionDetected)
        {
            return "Không phát hiện lửa";
        }

        return yoloClass switch
        {
            (int)YoloVisionClass.Fire => "Phát hiện lửa",
            (int)YoloVisionClass.Smoke => "Phát hiện khói",
            _ => "Không phát hiện lửa"
        };
    }

    private RfAlertLevelResult EvaluateLevelWithHysteresis(
        string deviceId,
        int rfPredictedLevel,
        FireRiskClass fusionClass,
        int yoloClass,
        bool visionDetected,
        float yoloConf,
        float tempC,
        float mqGasPpm)
    {
        var key = string.IsNullOrWhiteSpace(deviceId) ? "esp32-s3-001" : deviceId;
        var nowUtc = DateTime.UtcNow;
        var holdDuration = TimeSpan.FromSeconds(Math.Max(0, _aiModelOptions.AlertHoldSeconds));

        lock (_levelEvaluationLock)
        {
            int? previousLevel = _lastEvaluatedLevelByDevice.TryGetValue(key, out var prev) ? prev : null;
            DateTime? lastAlertUtc = _lastAlertTimeByDevice.TryGetValue(key, out var lastUtc) ? lastUtc : null;

            var rawResult = _fusionService.EvaluateFinalLevel(
                rfPredictedLevel,
                fusionClass,
                yoloClass,
                visionDetected,
                yoloConf,
                tempC,
                mqGasPpm,
                _aiModelOptions,
                previousLevel);

            var finalResult = RfAlertLevelEvaluator.ApplyAlertHold(
                rawResult,
                previousLevel,
                lastAlertUtc,
                nowUtc,
                holdDuration);

            if (rawResult.Level > 0)
            {
                _lastAlertTimeByDevice[key] = nowUtc;
            }
            else if (finalResult.Level <= 0)
            {
                _lastAlertTimeByDevice.TryRemove(key, out _);
            }

            _lastEvaluatedLevelByDevice[key] = finalResult.Level;
            return finalResult;
        }
    }

    private async Task PublishRfStatusAsync(
        string deviceId,
        SensorInferenceResult sensorAiResult,
        FusionResult fusionResult,
        int yoloClass,
        bool visionDetected,
        float yoloConf,
        float bboxArea,
        float tempC,
        float humidityPct,
        float mqGasPpm,
        RfAlertLevelResult? preEvaluatedResult = null)
    {
        if (_mqttClient == null || !_mqttClient.IsConnected)
        {
            return;
        }

        var targetDeviceId = string.IsNullOrWhiteSpace(deviceId) ? "esp32-s3-001" : deviceId;
        var rfTopic = string.IsNullOrWhiteSpace(_mqttOptions.RfStatusTopic)
            ? "pbl4/rf-status"
            : _mqttOptions.RfStatusTopic;

        var evalResult = preEvaluatedResult ?? EvaluateLevelWithHysteresis(
            targetDeviceId,
            sensorAiResult.PredictedLevel,
            fusionResult.FinalClass,
            yoloClass,
            visionDetected,
            yoloConf,
            tempC,
            mqGasPpm);
        var level = evalResult.Level;
        var rfLabel = evalResult.RfLabel;
        var prob = MathF.Round(sensorAiResult.Confidence, 4);

        if (evalResult.IsAntiFalseAlarmTriggered)
        {
            _logger.LogWarning(
                "🛡️ [ANTI-FALSE-ALARM] Ép level=0 (rf_label=0) cho [{DeviceId}] | Inputs: yolo_class={YoloClass}, yolo_conf={YoloConf:F2}, bbox_area={BboxArea:F4}, temp_c={Temp:F1}, humidity_pct={Humidity:F1}, gas_smoke_ppm={Gas:F1} | RF_Prob={Prob:F2}",
                targetDeviceId,
                yoloClass,
                yoloConf,
                bboxArea,
                tempC,
                humidityPct,
                mqGasPpm,
                prob);
        }

        var statusPayload = new RfStatusPayloadDto
        {
            DeviceId = targetDeviceId,
            Level = level,
            RfLabel = rfLabel,
            Prob = prob
        };

        var json = JsonSerializer.Serialize(statusPayload);
        var message = new MqttApplicationMessageBuilder()
            .WithTopic(rfTopic)
            .WithPayload(json)
            .WithQualityOfServiceLevel(MQTTnet.Protocol.MqttQualityOfServiceLevel.AtLeastOnce)
            .WithRetainFlag(false)
            .Build();

        try
        {
            await _mqttClient.PublishAsync(message);

            var utcNow = DateTime.UtcNow;
            var shouldLogInfo = !_lastRfStatusByDevice.TryGetValue(targetDeviceId, out var prev) ||
                                prev.Level != level ||
                                (utcNow - prev.LoggedUtc) >= RfStatusPeriodicLogInterval;

            if (shouldLogInfo)
            {
                _lastRfStatusByDevice[targetDeviceId] = (level, utcNow);
                _logger.LogInformation(
                    "📤 [MQTT-RF] Publish [{Topic}] => device_id={DeviceId}, level={Level}, rf_label={RfLabel}, prob={Prob:F2}, yolo_class={YoloClass}, yolo_conf={YoloConf:F2}, temp_c={Temp:F1}, gas_smoke_ppm={Gas:F1}",
                    rfTopic,
                    targetDeviceId,
                    statusPayload.Level,
                    statusPayload.RfLabel,
                    statusPayload.Prob,
                    yoloClass,
                    yoloConf,
                    tempC,
                    mqGasPpm);
            }
            else
            {
                _logger.LogDebug(
                    "📤 [MQTT-RF] Publish [{Topic}] => device_id={DeviceId}, level={Level}, rf_label={RfLabel}, prob={Prob:F2}, yolo_class={YoloClass}, yolo_conf={YoloConf:F2}, temp_c={Temp:F1}, gas_smoke_ppm={Gas:F1}",
                    rfTopic,
                    targetDeviceId,
                    statusPayload.Level,
                    statusPayload.RfLabel,
                    statusPayload.Prob,
                    yoloClass,
                    yoloConf,
                    tempC,
                    mqGasPpm);
            }
        }
        catch (Exception ex)
        {
            _logger.LogWarning(
                ex,
                "⚠️ Không thể publish trạng thái RF lên topic [{Topic}] cho [{DeviceId}].",
                rfTopic,
                targetDeviceId);
        }
    }

    public override void Dispose()
    {
        _mqttClient?.Dispose();
        base.Dispose();
    }
}
