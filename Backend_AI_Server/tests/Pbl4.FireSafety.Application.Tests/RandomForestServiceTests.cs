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

        // Act: kiểm tra inference an toàn & cháy thật trên rf_model.onnx 5 lớp
        var safeResult = realService.Predict(
            smoke: 0f, gas: 280f, co: 0f, temp: 28f, humidity: 62f, aqi: 4f,
            detected: false, yoloClass: 0, yoloConf: 0f, bboxArea: 0f);
        var fireResult = realService.Predict(
            smoke: 0f, gas: 1800f, co: 120f, temp: 46f, humidity: 55f, aqi: 300f,
            detected: true, yoloClass: 1, yoloConf: 0.88f, bboxArea: 0.18f);

        // Assert
        Assert.Equal("ONNX-RandomForest", safeResult.ModelSource);
        Assert.Equal(0, safeResult.PredictedLevel);
        Assert.Equal(0, safeResult.RfLabel);
        Assert.Equal(FireRiskClass.Safe, safeResult.RiskClass);
        Assert.Equal(5, safeResult.Probabilities.Length);

        Assert.Equal("ONNX-RandomForest", fireResult.ModelSource);
        Assert.Equal(4, fireResult.PredictedLevel);
        Assert.Equal(1, fireResult.RfLabel);
        Assert.Equal(FireRiskClass.FireConfirmed, fireResult.RiskClass);
        Assert.Contains(logs, msg => msg.StartsWith("[FUSION] Sensor(") && msg.Contains("YOLO(Class=") && msg.Contains("=> RF_Result: Level="));
    }

    [Fact]
    public async Task Predict_WithRealFiveClassOnnxModel_VerifiesFourRequiredVectorsAndFusionGate()
    {
        // Arrange
        var logs = new List<string>();
        var options = Microsoft.Extensions.Options.Options.Create(new AiModelOptions
        {
            RandomForestOnnxPath = "models/rf_model.onnx",
            EnableRfDiagnosticLogging = true,
            EnableHotReload = false
        });

        using var realService = new RandomForestOnnxService(
            new XunitLogger<RandomForestOnnxService>(_output, logs),
            options);

        await realService.StartAsync(CancellationToken.None);
        Assert.True(realService.IsModelLoaded);

        var fusionService = new FusionDecisionService();
        var evalOptions = options.Value;

        // 1) Ảnh lửa giả dưới 40°C: [1, 0.92, 0.25, 35.5, 88.0, 285.0] -> level = 0, rf_label = 0
        var v1 = realService.Predict(smoke: 0f, gas: 285.0f, co: 0f, temp: 35.5f, humidity: 88.0f, aqi: 0f,
            detected: true, yoloClass: 1, yoloConf: 0.92f, bboxArea: 0.25f);
        var gate1 = fusionService.EvaluateFinalLevel(v1.PredictedLevel, FireRiskClass.Safe, 1, true, 0.92f, 35.5f, 285.0f, evalOptions);
        _output.WriteLine($"Vector 1 (Fake fire <40C): RF={v1.PredictedLevel}, Prob={v1.Confidence:F4} => Gate Level={gate1.Level}, RfLabel={gate1.RfLabel}, AntiFalseAlarm={gate1.IsAntiFalseAlarmTriggered}");

        // 2) Nhiệt độ cao không ảnh: [0, 0.0, 0.0, 44.0, 60.0, 320.0] -> level = 1, rf_label = 1
        var v2 = realService.Predict(smoke: 0f, gas: 320.0f, co: 0f, temp: 44.0f, humidity: 60.0f, aqi: 0f,
            detected: false, yoloClass: 0, yoloConf: 0.0f, bboxArea: 0.0f);
        var gate2 = fusionService.EvaluateFinalLevel(v2.PredictedLevel, FireRiskClass.LowRisk, 0, false, 0.0f, 44.0f, 320.0f, evalOptions);
        _output.WriteLine($"Vector 2 (High temp no vision): RF={v2.PredictedLevel}, Prob={v2.Confidence:F4} => Gate Level={gate2.Level}, RfLabel={gate2.RfLabel}");

        // 3) Rò rỉ gas không ảnh: [0, 0.0, 0.0, 30.0, 85.0, 2700.0] -> level = 2, rf_label = 1
        var v3 = realService.Predict(smoke: 0f, gas: 2700.0f, co: 0f, temp: 30.0f, humidity: 85.0f, aqi: 0f,
            detected: false, yoloClass: 0, yoloConf: 0.0f, bboxArea: 0.0f);
        var gate3 = fusionService.EvaluateFinalLevel(v3.PredictedLevel, FireRiskClass.MediumRisk, 0, false, 0.0f, 30.0f, 2700.0f, evalOptions);
        _output.WriteLine($"Vector 3 (Gas leak no vision): RF={v3.PredictedLevel}, Prob={v3.Confidence:F4} => Gate Level={gate3.Level}, RfLabel={gate3.RfLabel}");

        // 4) Cháy thật: [1, 0.88, 0.18, 46.0, 55.0, 1800.0] -> level = 4, rf_label = 1
        var v4 = realService.Predict(smoke: 0f, gas: 1800.0f, co: 0f, temp: 46.0f, humidity: 55.0f, aqi: 0f,
            detected: true, yoloClass: 1, yoloConf: 0.88f, bboxArea: 0.18f);
        var gate4 = fusionService.EvaluateFinalLevel(v4.PredictedLevel, FireRiskClass.FireConfirmed, 1, true, 0.88f, 46.0f, 1800.0f, evalOptions);
        _output.WriteLine($"Vector 4 (Real fire): RF={v4.PredictedLevel}, Prob={v4.Confidence:F4} => Gate Level={gate4.Level}, RfLabel={gate4.RfLabel}");

        // Assert
        Assert.Equal(0, v1.PredictedLevel);
        Assert.Equal(0, gate1.Level);
        Assert.Equal(0, gate1.RfLabel);
        Assert.True(gate1.IsAntiFalseAlarmTriggered);

        Assert.Equal(1, v2.PredictedLevel);
        Assert.Equal(1, gate2.Level);
        Assert.Equal(1, gate2.RfLabel);

        Assert.Equal(2, v3.PredictedLevel);
        Assert.Equal(2, gate3.Level);
        Assert.Equal(1, gate3.RfLabel);

        Assert.Equal(4, v4.PredictedLevel);
        Assert.Equal(4, gate4.Level);
        Assert.Equal(1, gate4.RfLabel);

        Assert.Contains(logs, m => m.StartsWith("[RF-DIAG] float_input[1x6]=[") && m.Contains("Probs=[P0=") && m.Contains("PredictedLevel="));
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

        // Assert: với model 5 lớp mới, log [RF-DIAG] in đầy đủ mảng 5 xác suất P0..P4 và PredictedLevel
        Assert.Contains(defaultLogs, m => m.StartsWith("[RF-DIAG] float_input[1x6]=[") && m.Contains("Probs=[P0=") && m.Contains("PredictedLevel="));
        Assert.Contains(demoLogs, m => m.StartsWith("[RF-DIAG] float_input[1x6]=[") && m.Contains("PredictedLevel="));
        Assert.Equal(defaultResult.PredictedLevel, demoResult.PredictedLevel);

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
    [InlineData(1, FireRiskClass.LowRisk, 0, false, 0f, 42f, 200f, 1, false)]          // Level 1: Nhiệt độ cao (>= 40°C, không lửa)
    [InlineData(2, FireRiskClass.MediumRisk, 0, false, 0f, 30f, 1600f, 2, false)]      // Level 2: Rò rỉ gas (>= 1000 ppm)
    [InlineData(3, FireRiskClass.HighRisk, 2, true, 0.70f, 30f, 200f, 3, false)]       // Level 3: Khói từ vision
    [InlineData(3, FireRiskClass.HighRisk, 0, false, 0f, 43f, 700f, 3, false)]         // Level 3: Tổ hợp nhiệt cao + khí tăng
    [InlineData(0, FireRiskClass.HighRisk, 1, true, 0.92f, 35.5f, 285f, 0, true)]      // Anti-False-Alarm: Ảnh lửa giả (< 40°C và < 1000 ppm) -> ép 0
    [InlineData(4, FireRiskClass.FireConfirmed, 1, true, 0.85f, 29f, 250f, 0, true)]   // Anti-False-Alarm: RF=4 + YOLO lửa nhưng cảm biến an toàn -> ép 0
    [InlineData(4, FireRiskClass.HighRisk, 0, false, 0f, 35f, 650f, 3, false)]         // Cổng bảo vệ Level 4: thiếu xác nhận vật lý (>=40°C hoặc >=1000ppm) -> hạ 3
    [InlineData(4, FireRiskClass.FireConfirmed, 1, true, 0.88f, 46f, 1800f, 4, false)] // Level 4: Cháy thật có xác nhận vật lý (>=40°C & >=1000ppm)
    [InlineData(4, FireRiskClass.HighRisk, 1, true, 0.75f, 42f, 400f, 4, false)]       // Level 4: Cháy thật có nhiệt >= 40°C xác nhận
    [InlineData(4, FireRiskClass.HighRisk, 1, true, 0.80f, 30f, 1050f, 4, false)]      // Level 4: Cháy thật có gas >= 1000 ppm xác nhận
    public void RfAlertLevelEvaluator_EvaluatesPriorityLevelsZeroToFour(
        int rfPredictedLevel,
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
            rfPredictedLevel,
            fusionClass,
            yoloClass,
            visionDetected,
            yoloConf,
            tempC,
            mqGasPpm);

        // Assert
        Assert.Equal(expectedLevel, result.Level);
        Assert.Equal(expectedAntiFalseAlarm, result.IsAntiFalseAlarmTriggered);
        Assert.Equal(expectedLevel == 0 ? 0 : 1, result.RfLabel);
    }

    [Theory]
    [InlineData(39.6f, 0, null, 0, "An toàn", false)]
    [InlineData(39.6f, 1, null, 1, "Nhiệt độ 39,6 °C tăng cao (cảnh báo sớm T1)", false)]
    [InlineData(39.9f, 0, null, 0, "An toàn", false)]
    [InlineData(39.9f, 1, null, 1, "Nhiệt độ 39,9 °C tăng cao (cảnh báo sớm T1)", false)]
    [InlineData(39.96f, 1, 0, 1, "cảnh báo sớm T1", false)] // Không làm tròn lên 40 trước khi so sánh
    [InlineData(40.0f, 0, null, 1, "Nhiệt độ 40,0 °C vượt mốc 40 °C", true)]
    [InlineData(40.0f, 1, 0, 1, "Nhiệt độ 40,0 °C vượt mốc 40 °C", true)]
    [InlineData(40.7f, 1, 0, 1, "Nhiệt độ 40,7 °C vượt mốc 40 °C", true)]
    public void BuildDecisionText_TemperatureBoundaries_NeverClaimsOver40BelowThreshold(
        float tempC,
        int rfPredictedLevel,
        int? previousLevel,
        int expectedLevel,
        string expectedDecisionSubstring,
        bool expectOver40Phrase)
    {
        var result = RfAlertLevelEvaluator.EvaluateWithDetail(
            rfPredictedLevel,
            FireRiskClass.Safe,
            yoloClass: 0,
            visionDetected: false,
            yoloConf: 0f,
            tempC: tempC,
            mqGasPpm: 395f,
            options: null,
            previousLevel: previousLevel);

        var decision = RfAlertLevelEvaluator.BuildDecisionText(
            result,
            tempC,
            395f,
            "Không phát hiện lửa");

        Assert.Equal(expectedLevel, result.Level);
        Assert.Contains(expectedDecisionSubstring, decision);
        if (expectOver40Phrase)
        {
            Assert.Contains("vượt mốc 40 °C", decision);
        }
        else
        {
            Assert.DoesNotContain("vượt mốc 40", decision);
        }
    }

    [Fact]
    public void EvaluateWithDetail_T1Hysteresis_PreventsFlipFlopAround40AndReleasesBelow38()
    {
        // 1. 40.7°C -> bật T1 vượt mốc 40°C
        var step1 = RfAlertLevelEvaluator.EvaluateWithDetail(1, FireRiskClass.LowRisk, 0, false, 0f, 40.7f, 396.3f, previousLevel: null);
        Assert.Equal(1, step1.Level);
        Assert.Equal(T1TriggerReason.TempThresholdExceeded, step1.T1Reason);
        Assert.Equal("Nhiệt độ 40,7 °C vượt mốc 40 °C", RfAlertLevelEvaluator.BuildDecisionText(step1, 40.7f, 396.3f, "Không phát hiện lửa"));

        // 2. Hạ về 39.2°C (RF=0) -> giữ T1 nhờ hysteresis (không nhảy xuống T0)
        var step2 = RfAlertLevelEvaluator.EvaluateWithDetail(0, FireRiskClass.Safe, 0, false, 0f, 39.2f, 388.1f, previousLevel: step1.Level);
        Assert.Equal(1, step2.Level);
        Assert.Equal(T1TriggerReason.HysteresisHold, step2.T1Reason);
        var decision2 = RfAlertLevelEvaluator.BuildDecisionText(step2, 39.2f, 388.1f, "Không phát hiện lửa");
        Assert.DoesNotContain("vượt mốc 40", decision2);
        Assert.Contains("duy trì cảnh báo T1", decision2);

        // 3. Nhích lên 39.6°C (RF=1) -> vẫn T1 nhưng ghi đúng lý do cảnh báo sớm, không ghi vượt mốc 40°C
        var step3 = RfAlertLevelEvaluator.EvaluateWithDetail(1, FireRiskClass.LowRisk, 0, false, 0f, 39.6f, 395.6f, previousLevel: step2.Level);
        Assert.Equal(1, step3.Level);
        Assert.Equal(T1TriggerReason.AiModelEarlyWarning, step3.T1Reason);
        Assert.Equal("Nhiệt độ 39,6 °C tăng cao (cảnh báo sớm T1)", RfAlertLevelEvaluator.BuildDecisionText(step3, 39.6f, 395.6f, "Không phát hiện lửa"));

        // 4. Tại biên 38.0°C (RF=0) -> vẫn giữ T1
        var step4 = RfAlertLevelEvaluator.EvaluateWithDetail(0, FireRiskClass.Safe, 0, false, 0f, 38.0f, 350f, previousLevel: step3.Level);
        Assert.Equal(1, step4.Level);
        Assert.Equal(T1TriggerReason.HysteresisHold, step4.T1Reason);

        // 5. Hạ dưới 38.0°C (37.9°C, RF=0) -> nhả về T0 An toàn
        var step5 = RfAlertLevelEvaluator.EvaluateWithDetail(0, FireRiskClass.Safe, 0, false, 0f, 37.9f, 350f, previousLevel: step4.Level);
        Assert.Equal(0, step5.Level);
        Assert.Equal("An toàn", RfAlertLevelEvaluator.BuildDecisionText(step5, 37.9f, 350f, "Không phát hiện lửa"));
    }

    [Fact]
    public void EvaluateWithDetail_T1Hysteresis_DoesNotAffectT2ToT4OrAntiFalseAlarm()
    {
        // Gas >= 1000 ppm dù temp < 40 và prev=1 vẫn lên T2 bình thường
        var t2 = RfAlertLevelEvaluator.EvaluateWithDetail(2, FireRiskClass.MediumRisk, 0, false, 0f, 39.0f, 1600f, previousLevel: 1);
        Assert.Equal(2, t2.Level);

        // Ảnh lửa giả khi < 40°C & gas an toàn vẫn bị chặn về T0 dù prev=1
        var fakeFire = RfAlertLevelEvaluator.EvaluateWithDetail(4, FireRiskClass.FireConfirmed, 1, true, 0.90f, 39.2f, 250f, previousLevel: 1);
        Assert.Equal(0, fakeFire.Level);
        Assert.True(fakeFire.IsAntiFalseAlarmTriggered);

        // Cháy thật T4 khi >= 40°C + YOLO Fire
        var t4 = RfAlertLevelEvaluator.EvaluateWithDetail(4, FireRiskClass.FireConfirmed, 1, true, 0.85f, 41.7f, 387.1f, previousLevel: 1);
        Assert.Equal(4, t4.Level);
    }

    [Fact]
    public void GasThresholds_RoomBaseline280_T2Above1000_AndDropToT0_AreConsistent()
    {
        var thresholds = RfAlertLevelEvaluator.GetActiveThresholds();
        Assert.Equal(1000.0f, thresholds.GasLeakThresholdPpm);
        Assert.Equal(40.0f, thresholds.TempThresholdC);

        // 1. Nền phòng ~280 ppm và các mức < 1000 ppm (kể cả biên 999.9 ppm) khi RF=0 -> T0 An toàn
        foreach (var safeGas in new[] { 280.0f, 507.1f, 859.7f, 999.9f })
        {
            var resSafe = RfAlertLevelEvaluator.EvaluateWithDetail(0, FireRiskClass.Safe, 0, false, 0f, 27.6f, safeGas, previousLevel: null);
            var decSafe = RfAlertLevelEvaluator.BuildDecisionText(resSafe, 27.6f, safeGas, "Không phát hiện lửa");

            Assert.Equal(0, resSafe.Level);
            Assert.Equal("An toàn", decSafe);
            Assert.DoesNotContain("vượt ngưỡng", decSafe, StringComparison.OrdinalIgnoreCase);
            Assert.DoesNotContain("vượt mốc", decSafe, StringComparison.OrdinalIgnoreCase);
        }

        // 2. Vượt ngưỡng T2 (>= 1000 ppm, ví dụ 1000.0, 1227.3 & 3103.1 ppm; kể cả khi RF=0) -> T2 + đúng mốc 1000 ppm
        foreach (var leakGas in new[] { 1000.0f, 1227.3f, 3103.1f })
        {
            var resLeak = RfAlertLevelEvaluator.EvaluateWithDetail(0, FireRiskClass.Safe, 0, false, 0f, 27.5f, leakGas, previousLevel: 0);
            var decLeak = RfAlertLevelEvaluator.BuildDecisionText(resLeak, 27.5f, leakGas, "Không phát hiện lửa");

            Assert.Equal(2, resLeak.Level);
            Assert.Contains("vượt mốc 1000 ppm", decLeak);
        }

        // Safeguard: Nếu RF=2 khi gas < 1000 ppm thì KHÔNG được ghi "vượt mốc 1000 ppm"
        var earlyT2 = RfAlertLevelEvaluator.EvaluateWithDetail(2, FireRiskClass.MediumRisk, 0, false, 0f, 27.5f, 950.0f, previousLevel: 0);
        var decEarlyT2 = RfAlertLevelEvaluator.BuildDecisionText(earlyT2, 27.5f, 950.0f, "Không phát hiện lửa");
        Assert.Equal(2, earlyT2.Level);
        Assert.DoesNotContain("vượt mốc 1000", decEarlyT2);
        Assert.Contains("cảnh báo sớm T2", decEarlyT2);

        // 3. Khi gas hạ từ T2 (3103.1 ppm) về T0 (280 ppm, nhiệt < 38°C) -> quay về T0 An toàn, sạch chuỗi "vượt ngưỡng"
        var resDrop = RfAlertLevelEvaluator.EvaluateWithDetail(0, FireRiskClass.Safe, 0, false, 0f, 27.5f, 280.0f, previousLevel: 2);
        var decDrop = RfAlertLevelEvaluator.BuildDecisionText(resDrop, 27.5f, 280.0f, "Không phát hiện lửa");
        Assert.Equal(0, resDrop.Level);
        Assert.Equal("An toàn", decDrop);
        Assert.DoesNotContain("vượt ngưỡng", decDrop, StringComparison.OrdinalIgnoreCase);
        Assert.DoesNotContain("vượt mốc", decDrop, StringComparison.OrdinalIgnoreCase);
    }

    [Fact]
    public void ApplyAlertHold_PreventsT3ToT0Flapping_AndReleasesAfterHoldWindow()
    {
        var t0 = new DateTime(2026, 12, 22, 9, 0, 0, DateTimeKind.Utc);
        var hold = TimeSpan.FromSeconds(5);

        // 1. Đang ở T3 (lúc t0), 2 giây sau có 1 gói T0 thoáng qua -> giữ nguyên T3
        var transientSafe = new RfAlertLevelResult(0, RfLabel: 0, IsAntiFalseAlarmTriggered: false);
        var held = RfAlertLevelEvaluator.ApplyAlertHold(transientSafe, activeLevel: 3, lastAlertUtc: t0, nowUtc: t0.AddSeconds(2), holdDuration: hold);
        Assert.Equal(3, held.Level);
        Assert.Equal(1, held.RfLabel);

        // 2. Sau đủ 5 giây liên tiếp an toàn -> nhả về T0
        var released = RfAlertLevelEvaluator.ApplyAlertHold(transientSafe, activeLevel: 3, lastAlertUtc: t0, nowUtc: t0.AddSeconds(5), holdDuration: hold);
        Assert.Equal(0, released.Level);
        Assert.Equal(0, released.RfLabel);

        // 3. Nếu là Anti-False-Alarm (ảnh lửa giả, cảm biến bình thường) -> KHÔNG giữ T3, ép ngay T0
        var antiFalseAlarm = new RfAlertLevelResult(0, RfLabel: 0, IsAntiFalseAlarmTriggered: true);
        var blocked = RfAlertLevelEvaluator.ApplyAlertHold(antiFalseAlarm, activeLevel: 3, lastAlertUtc: t0, nowUtc: t0.AddSeconds(1), holdDuration: hold);
        Assert.Equal(0, blocked.Level);
        Assert.True(blocked.IsAntiFalseAlarmTriggered);

        // 4. Leo thang T3 -> T4 lập tức (không bị trễ)
        var escalate = new RfAlertLevelResult(4, RfLabel: 1, IsAntiFalseAlarmTriggered: false);
        var escalated = RfAlertLevelEvaluator.ApplyAlertHold(escalate, activeLevel: 3, lastAlertUtc: t0, nowUtc: t0.AddSeconds(1), holdDuration: hold);
        Assert.Equal(4, escalated.Level);
    }
}
