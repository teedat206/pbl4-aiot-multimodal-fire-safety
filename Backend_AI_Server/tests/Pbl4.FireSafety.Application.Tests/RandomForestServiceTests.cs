using System.Text.Json;
using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Logging.Abstractions;
using Microsoft.Extensions.Options;
using Pbl4.FireSafety.Application.DTOs;
using Pbl4.FireSafety.Application.Features.Decision;
using Pbl4.FireSafety.Application.Options;
using Pbl4.FireSafety.Domain.Enums;
using Pbl4.FireSafety.Infrastructure.AI;
using Xunit;
using Xunit.Abstractions;

namespace Pbl4.FireSafety.Application.Tests;

public class RandomForestServiceTests
{
    private readonly RandomForestOnnxService _service;
    private readonly ITestOutputHelper _output;

    public RandomForestServiceTests(ITestOutputHelper output)
    {
        _output = output;
        var options = Microsoft.Extensions.Options.Options.Create(new AiModelOptions
        {
            RandomForestOnnxPath = "models/non_existent_rf.onnx",
            EnableHotReload = false
        });

        _service = new RandomForestOnnxService(
            NullLogger<RandomForestOnnxService>.Instance,
            options);

        // Kích hoạt StartAsync để khởi tạo service
        _service.StartAsync(CancellationToken.None).GetAwaiter().GetResult();
    }

    [Fact]
    public void Predict_WhenModelFileNotPresent_UsesFallbackGracefully()
    {
        // Act
        var result = _service.Predict(smoke: 0.05f, gas: 50f, co: 10f, temp: 25f);

        // Assert
        Assert.NotNull(result);
        Assert.Equal("Fallback-RuleBased", result.ModelSource);
        Assert.Equal(FireRiskClass.Safe, result.RiskClass);
        Assert.True(result.Confidence >= 0.8f);
    }

    [Theory]
    [InlineData(0.05f, 50f, 10f, 25f, FireRiskClass.Safe)]
    [InlineData(0.25f, 120f, 45f, 33f, FireRiskClass.LowRisk)]
    [InlineData(0.45f, 220f, 75f, 40f, FireRiskClass.MediumRisk)]
    [InlineData(0.65f, 380f, 130f, 48f, FireRiskClass.HighRisk)]
    [InlineData(0.95f, 650f, 250f, 65f, FireRiskClass.FireConfirmed)]
    public void Predict_DifferentEnvironmentalLevels_ReturnsExpectedRiskClasses(
        float smoke,
        float gas,
        float co,
        float temp,
        FireRiskClass expectedRiskClass)
    {
        // Act
        var result = _service.Predict(smoke, gas, co, temp);

        // Assert
        Assert.Equal(expectedRiskClass, result.RiskClass);
    }

    [Fact]
    public void Predict_ConcurrentCalls_AreThreadSafe()
    {
        // Act & Assert (chạy 50 tác vụ đồng thời)
        Parallel.For(0, 50, _ =>
        {
            var result = _service.Predict(smoke: 0.7f, gas: 400f, co: 150f, temp: 50f);
            Assert.NotNull(result);
            Assert.Equal(FireRiskClass.HighRisk, result.RiskClass);
        });
    }

    private sealed class XunitLogger<T>(ITestOutputHelper output, List<string>? capturedMessages = null) : ILogger<T>
    {
        public IDisposable? BeginScope<TState>(TState state) where TState : notnull => null;
        public bool IsEnabled(LogLevel logLevel) => true;
        public void Log<TState>(LogLevel logLevel, EventId eventId, TState state, Exception? exception, Func<TState, Exception?, string> formatter)
        {
            var message = formatter(state, exception);
            capturedMessages?.Add(message);
            output.WriteLine($"[{logLevel}] {message} {exception?.Message}");
        }
    }

    [Fact]
    public async Task Predict_WithRealOnnxModel_LoadsAndRunsSixFeatureInference()
    {
        // Arrange
        var logs = new List<string>();
        var options = Microsoft.Extensions.Options.Options.Create(new AiModelOptions
        {
            RandomForestOnnxPath = "models/rf_model.onnx",
            EnableHotReload = false
        });

        using var realService = new RandomForestOnnxService(
            new XunitLogger<RandomForestOnnxService>(_output, logs),
            options);

        await realService.StartAsync(CancellationToken.None);

        // Assert model thật đã được tìm thấy và nạp thành công từ Backend_AI_Server/models/rf_model.onnx
        Assert.True(realService.IsModelLoaded);

        // Act: kiểm tra inference an toàn & cháy sớm với tham số chuẩn hóa [yolo_class, yolo_conf, bbox_area, temp, humidity, mqGasPpm]
        var safeResult = realService.Predict(
            smoke: 0f, gas: 0f, co: 0f, temp: 28f, humidity: 62f, aqi: 4f,
            detected: false, yoloClass: 0, yoloConf: 0f, bboxArea: 0f);
        var dangerResult = realService.Predict(
            smoke: 0f, gas: 720f, co: 120f, temp: 34f, humidity: 58f, aqi: 300f,
            detected: true, yoloClass: 1, yoloConf: 0.52f, bboxArea: 0.035f);

        // Assert
        Assert.Equal("ONNX-RandomForest", safeResult.ModelSource);
        Assert.Equal(0, safeResult.RawLabel);
        Assert.Equal(FireRiskClass.Safe, safeResult.RiskClass);
        Assert.Equal("ONNX-RandomForest", dangerResult.ModelSource);
        Assert.Equal(1, dangerResult.RawLabel);
        Assert.True((int)dangerResult.RiskClass >= (int)FireRiskClass.MediumRisk);
        Assert.Contains(logs, msg => msg.StartsWith("[FUSION] Sensor(") && msg.Contains("YOLO(Class=") && msg.Contains("=> RF_Result: Label="));
    }

    [Fact]
    public async Task Predict_WithRealOnnxModel_VerifiesFakePhoneFireAndEarlyBoxFireVectors()
    {
        // Arrange
        var options = Microsoft.Extensions.Options.Options.Create(new AiModelOptions
        {
            RandomForestOnnxPath = "models/rf_model.onnx",
            EnableHotReload = false
        });

        using var realService = new RandomForestOnnxService(
            new XunitLogger<RandomForestOnnxService>(_output),
            options);

        await realService.StartAsync(CancellationToken.None);
        Assert.True(realService.IsModelLoaded);

        // Vector 1: Ảnh lửa giả trên điện thoại [1f, 0.88f, 0.12f, 28.0f, 62.0f, 310.0f] -> kỳ vọng 0
        var fakeFireResult = realService.Predict(
            smoke: 0f,
            gas: 310.0f,
            co: 0f,
            temp: 28.0f,
            humidity: 62.0f,
            aqi: 999f, // xác nhận aqi_ppm không làm nhiễu đầu vào ONNX
            detected: true,
            yoloClass: 1,
            yoloConf: 0.88f,
            bboxArea: 0.12f);

        // Vector 2: Cháy sớm trong hộp mô hình [1f, 0.52f, 0.035f, 34.0f, 58.0f, 720.0f] -> kỳ vọng 1
        var earlyFireResult = realService.Predict(
            smoke: 0f,
            gas: 720.0f,
            co: 0f,
            temp: 34.0f,
            humidity: 58.0f,
            aqi: 10f,
            detected: true,
            yoloClass: 1,
            yoloConf: 0.52f,
            bboxArea: 0.035f);

        // Assert
        Assert.Equal("ONNX-RandomForest", fakeFireResult.ModelSource);
        Assert.Equal(0, fakeFireResult.RawLabel);
        Assert.Equal(FireRiskClass.Safe, fakeFireResult.RiskClass);

        Assert.Equal("ONNX-RandomForest", earlyFireResult.ModelSource);
        Assert.Equal(1, earlyFireResult.RawLabel);
        Assert.True(earlyFireResult.FireProbability >= 0.5f);
    }

    [Fact]
    public void VisionPayloadDto_DeserializesSnakeCaseJsonFromAiServer()
    {
        // Arrange: đúng format JSON mới chuẩn hóa do AI Server bắn lên topic pbl4/vision
        const string json = """
            {
              "device_id": "esp32-s3-001",
              "yolo_class": 1,
              "yolo_conf": 0.7854,
              "bbox_area": 0.08421,
              "detected": true
            }
            """;

        var options = new JsonSerializerOptions
        {
            PropertyNameCaseInsensitive = true,
            PropertyNamingPolicy = JsonNamingPolicy.SnakeCaseLower
        };

        // Act
        var dto = JsonSerializer.Deserialize<VisionPayloadDto>(json, options);

        // Assert
        Assert.NotNull(dto);
        Assert.Equal("esp32-s3-001", dto!.DeviceId);
        Assert.Equal(1, dto.YoloClass);
        Assert.Equal("Fire", dto.YoloClassLabel);
        Assert.Equal(0.7854f, dto.YoloConf);
        Assert.Equal(0.08421f, dto.BboxArea);
        Assert.True(dto.Detected);
        Assert.Equal("None", YoloVisionClassExtensions.ToDisplayLabel(0));
        Assert.Equal("Fire", YoloVisionClassExtensions.ToDisplayLabel(1));
        Assert.Equal("Smoke", YoloVisionClassExtensions.ToDisplayLabel(2));
    }

    [Fact]
    public void TelemetryPayloadDto_WithNormalizedAliases_ParsesFiveEsp32FieldsAndComputesMqGasPpm()
    {
        // Arrange: đúng 5 trường cảm biến từ Edge ESP32-S3 trên topic pbl4/telemetry
        const string json = """
            {
              "temp_c": 30.2,
              "humidity_pct": 76.8,
              "gas_smoke_ppm": 501.3,
              "co_ppm": 640.5,
              "aqi_ppm": 115.0
            }
            """;

        var options = new JsonSerializerOptions
        {
            PropertyNameCaseInsensitive = true,
            PropertyNamingPolicy = JsonNamingPolicy.SnakeCaseLower
        };

        // Act
        var dto = JsonSerializer.Deserialize<TelemetryPayloadDto>(json, options)?.WithNormalizedAliases();

        // Assert
        Assert.NotNull(dto);
        Assert.Equal(30.2f, dto!.Temp);
        Assert.Equal(76.8f, dto.Humidity);
        Assert.Equal(501.3f, dto.Gas);
        Assert.Equal(640.5f, dto.Co);
        Assert.Equal(115.0f, dto.Aqi);
        Assert.Equal(640.5f, dto.MqGasPpm);
    }

    [Fact]
    public async Task Predict_DiagnosticLoggingAndCustomRfFireThreshold_WorkAsConfigured()
    {
        // Arrange: dùng mức ngưỡng mặc định 0.50 và mức hạ demo box nhỏ 0.45
        var defaultLogs = new List<string>();
        var defaultService = new RandomForestOnnxService(
            new XunitLogger<RandomForestOnnxService>(_output, defaultLogs),
            Microsoft.Extensions.Options.Options.Create(new AiModelOptions
            {
                RandomForestOnnxPath = "models/rf_model.onnx",
                RfFireThreshold = 0.50f,
                EnableRfDiagnosticLogging = true,
                EnableHotReload = false
            }));

        var demoLogs = new List<string>();
        var demoService = new RandomForestOnnxService(
            new XunitLogger<RandomForestOnnxService>(_output, demoLogs),
            Microsoft.Extensions.Options.Options.Create(new AiModelOptions
            {
                RandomForestOnnxPath = "models/rf_model.onnx",
                RfFireThreshold = 0.40f,
                EnableRfDiagnosticLogging = true,
                EnableHotReload = false
            }));

        await defaultService.StartAsync(CancellationToken.None);
        await demoService.StartAsync(CancellationToken.None);

        // Act: mô phỏng ca thực tế T=54.5, YOLO Class=1 (Fire), Conf=0.55, Area=0.0811
        var defaultResult = defaultService.Predict(
            smoke: 0f, gas: 450f, co: 0f, temp: 54.5f, humidity: 60f, aqi: 0f,
            detected: true, yoloClass: 1, yoloConf: 0.55f, bboxArea: 0.0811f);
        var demoResult = demoService.Predict(
            smoke: 0f, gas: 450f, co: 0f, temp: 54.5f, humidity: 60f, aqi: 0f,
            detected: true, yoloClass: 1, yoloConf: 0.55f, bboxArea: 0.0811f);

        // Assert
        Assert.Contains(defaultLogs, m => m.StartsWith("[RF-DIAG] float_input[1x6]=[") && m.Contains("RfFireThreshold=0.50"));
        Assert.Contains(demoLogs, m => m.StartsWith("[RF-DIAG] float_input[1x6]=[") && m.Contains("RfFireThreshold=0.40"));
        Assert.Equal(defaultResult.FireProbability, demoResult.FireProbability);
        if (defaultResult.FireProbability >= 0.40f && defaultResult.FireProbability < 0.50f)
        {
            Assert.Equal(0, defaultResult.RawLabel);
            Assert.Equal(1, demoResult.RawLabel);
            Assert.NotEqual(FireRiskClass.Safe, demoResult.RiskClass);
        }

        defaultService.Dispose();
        demoService.Dispose();
    }

    [Fact]
    public void RfStatusPayloadDto_SerializesToExpectedCompactMqttJson()
    {
        // Arrange
        var dto = new RfStatusPayloadDto
        {
            DeviceId = "esp32-s3-001",
            Level = 2,
            RfLabel = 1,
            Prob = 0.48f
        };

        // Act
        var json = JsonSerializer.Serialize(dto);

        // Assert
        Assert.Equal("""{"device_id":"esp32-s3-001","level":2,"rf_label":1,"prob":0.48}""", json);
    }

    [Theory]
    [InlineData(0, FireRiskClass.Safe, 0, false, 0f, 28f, 120f, 0, false)]             // Level 0: An toàn
    [InlineData(0, FireRiskClass.Safe, 0, false, 0f, 42f, 200f, 1, false)]             // Level 1: Nhiệt độ cao bất thường (>= 40°C, không có lửa)
    [InlineData(0, FireRiskClass.Safe, 0, false, 0f, 30f, 1600f, 2, false)]            // Level 2: Rò rỉ gas (>= 1500 ppm)
    [InlineData(0, FireRiskClass.Safe, 0, false, 0f, 43f, 700f, 3, false)]             // Level 3: Tổ hợp nhiệt cao + khí tăng
    [InlineData(0, FireRiskClass.Safe, 2, true, 0.70f, 30f, 200f, 3, false)]           // Level 3: Khói từ vision
    [InlineData(0, FireRiskClass.HighRisk, 1, true, 0.88f, 28f, 310f, 0, true)]        // Anti-False-Alarm: Ảnh lửa giả trên điện thoại (nhiệt < 40, gas an toàn) -> ép 0
    [InlineData(1, FireRiskClass.MediumRisk, 1, true, 0.85f, 29f, 250f, 0, true)]      // Anti-False-Alarm: RF=1 + lửa giả nhưng cảm biến an toàn -> ép 0
    [InlineData(1, FireRiskClass.MediumRisk, 0, false, 0f, 35f, 650f, 4, false)]       // Level 4: RF=1 + khí vượt ngưỡng nguy hiểm (>= 600)
    [InlineData(0, FireRiskClass.LowRisk, 1, true, 0.55f, 54.5f, 450f, 4, false)]      // Level 4: YOLO lửa + nhiệt >= 40°C
    [InlineData(1, FireRiskClass.HighRisk, 1, true, 0.75f, 38f, 650f, 4, false)]       // Level 4: FinalLabel=1 + lửa vision + khí xác nhận
    [InlineData(1, FireRiskClass.FireConfirmed, 0, false, 0f, 55f, 1800f, 4, false)]   // Level 4: FireConfirmed + nhiệt/khí cực cao
    public void RfAlertLevelEvaluator_EvaluatesPriorityLevelsZeroToFour(
        int rfFinalLabel,
        FireRiskClass fusionClass,
        int yoloClass,
        bool visionDetected,
        float yoloConf,
        float tempC,
        float mqGasPpm,
        int expectedLevel,
        bool expectedAntiFalseAlarm)
    {
        // Act
        var result = RfAlertLevelEvaluator.EvaluateWithDetail(
            rfFinalLabel,
            fusionClass,
            yoloClass,
            visionDetected,
            yoloConf,
            tempC,
            mqGasPpm);

        // Assert
        Assert.Equal(expectedLevel, result.Level);
        Assert.Equal(expectedAntiFalseAlarm, result.IsAntiFalseAlarmTriggered);
        Assert.Equal(expectedLevel == 0 ? 0 : 1, result.Level == 0 ? 0 : 1);
    }
}
