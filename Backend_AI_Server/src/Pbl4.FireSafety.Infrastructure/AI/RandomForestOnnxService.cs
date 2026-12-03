using System.Diagnostics;
using System.Globalization;
using Microsoft.Extensions.Hosting;
using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Options;
using Microsoft.ML.OnnxRuntime;
using Microsoft.ML.OnnxRuntime.Tensors;
using Pbl4.FireSafety.Application.Contracts.Services;
using Pbl4.FireSafety.Application.Options;
using Pbl4.FireSafety.Domain.Enums;

namespace Pbl4.FireSafety.Infrastructure.AI;

/// <summary>
/// Thực thi suy luận mô hình Random Forest qua ONNX Runtime với cơ chế Hot-Reloading thread-safe.
/// Cho phép nhóm AI thay thế nóng file rf_model.onnx mà không cần khởi động lại Server.
/// </summary>
public class RandomForestOnnxService : IRandomForestService, IHostedService, IDisposable
{
    private readonly ILogger<RandomForestOnnxService> _logger;
    private readonly AiModelOptions _options;
    private readonly string _modelAbsolutePath;

    private InferenceSession? _session;
    private readonly ReaderWriterLockSlim _sessionLock = new();

    private FileSystemWatcher? _fileWatcher;
    private CancellationTokenSource? _debounceCts;
    private readonly object _debounceLock = new();

    public bool IsModelLoaded
    {
        get
        {
            _sessionLock.EnterReadLock();
            try
            {
                return _session != null;
            }
            finally
            {
                _sessionLock.ExitReadLock();
            }
        }
    }

    public RandomForestOnnxService(
        ILogger<RandomForestOnnxService> logger,
        IOptions<AiModelOptions> options)
    {
        _logger = logger;
        _options = options.Value;
        _modelAbsolutePath = ResolveModelPath(_options.RandomForestOnnxPath);
    }

    private static string ResolveModelPath(string configuredPath)
    {
        if (Path.IsPathRooted(configuredPath))
        {
            return configuredPath;
        }

        var baseCandidate = Path.GetFullPath(Path.Combine(AppContext.BaseDirectory, configuredPath));
        if (File.Exists(baseCandidate))
        {
            return baseCandidate;
        }

        var cwdCandidate = Path.GetFullPath(Path.Combine(Directory.GetCurrentDirectory(), configuredPath));
        if (File.Exists(cwdCandidate))
        {
            return cwdCandidate;
        }

        // Tìm ngược lên tối đa 7 cấp thư mục (hỗ trợ chạy trực tiếp từ src/... hoặc tests/.../bin/Debug/net10.0)
        foreach (var root in new[] { AppContext.BaseDirectory, Directory.GetCurrentDirectory() })
        {
            var dir = new DirectoryInfo(root);
            for (var depth = 0; depth < 7 && dir != null; depth++, dir = dir.Parent)
            {
                var candidate = Path.GetFullPath(Path.Combine(dir.FullName, configuredPath));
                if (File.Exists(candidate))
                {
                    return candidate;
                }
            }
        }

        return baseCandidate;
    }

    public Task StartAsync(CancellationToken cancellationToken)
    {
        _logger.LogInformation("Khởi tạo RandomForestOnnxService. Đường dẫn model: {Path}", _modelAbsolutePath);

        // 1. Thử nạp model lần đầu
        LoadModelInternal();

        // 2. Kích hoạt Hot-Reloading nếu được bật trong cấu hình
        if (_options.EnableHotReload)
        {
            SetupFileSystemWatcher();
        }

        return Task.CompletedTask;
    }

    public Task StopAsync(CancellationToken cancellationToken)
    {
        _logger.LogInformation("Đang dừng RandomForestOnnxService...");
        _fileWatcher?.Dispose();
        _fileWatcher = null;
        return Task.CompletedTask;
    }

    /// <summary>
    /// Thực hiện suy luận dự đoán nguy cơ cháy nổ từ dữ liệu cảm biến và đặc trưng thị giác.
    /// Hỗ trợ tự động cả mô hình 4 đặc trưng [smoke, gas, co, temp] và mô hình 6 đặc trưng
    /// [detected, yolo_conf, bbox_area, temp, humidity, gas/aqi].
    /// Thread-safe hoàn toàn, không xung đột khi đang reload model.
    /// </summary>
    public SensorInferenceResult Predict(
        float smoke,
        float gas,
        float co,
        float temp,
        float humidity = 60f,
        float aqi = 0f,
        bool detected = false,
        int yoloClass = 0,
        float yoloConf = 0f,
        float bboxArea = 0f)
    {
        _sessionLock.EnterReadLock();
        try
        {
            if (_session != null)
            {
                return RunOnnxInference(
                    _session,
                    smoke,
                    gas,
                    co,
                    temp,
                    humidity,
                    aqi,
                    detected,
                    yoloClass,
                    yoloConf,
                    bboxArea);
            }
        }
        catch (Exception ex)
        {
            _logger.LogError(ex, "Lỗi xảy ra trong quá trình thực thi ONNX Inference. Chuyển sang Fallback");
        }
        finally
        {
            _sessionLock.ExitReadLock();
        }

        // Nếu session chưa nạp hoặc có lỗi, sử dụng Fallback dự phòng
        return RunFallbackInference(smoke, gas, co, temp);
    }

    /// <summary>
    /// Nạp lại model theo yêu cầu từ bên ngoài (Manual Hot-Reload).
    /// </summary>
    public Task<bool> ReloadModelAsync()
    {
        return Task.FromResult(LoadModelInternal());
    }

    private bool LoadModelInternal()
    {
        if (!File.Exists(_modelAbsolutePath))
        {
            _logger.LogWarning(
                "Chưa tìm thấy file mô hình Random Forest tại '{Path}'. Đang kích hoạt chế độ Fallback Rule-Based dự phòng cho đến khi nhóm AI nạp file vào",
                _modelAbsolutePath);
            return false;
        }

        try
        {
            _logger.LogInformation("Đang nạp file mô hình ONNX từ: {Path}...", _modelAbsolutePath);
            var sw = Stopwatch.StartNew();

            var sessionOptions = new SessionOptions
            {
                GraphOptimizationLevel = GraphOptimizationLevel.ORT_ENABLE_ALL,
                ExecutionMode = ExecutionMode.ORT_SEQUENTIAL
            };

            // Tạo session mới độc lập
            var newSession = new InferenceSession(_modelAbsolutePath, sessionOptions);
            sw.Stop();

            // Hoán đổi nóng thread-safe (Atomic Swap)
            InferenceSession? oldSession;
            _sessionLock.EnterWriteLock();
            try
            {
                oldSession = _session;
                _session = newSession;
            }
            finally
            {
                _sessionLock.ExitWriteLock();
            }

            // Giải phóng session cũ
            oldSession?.Dispose();

            var inputDesc = string.Join(", ", newSession.InputMetadata.Select(kv => $"{kv.Key}[{string.Join("x", kv.Value.Dimensions)}]"));
            var outputDesc = string.Join(", ", newSession.OutputMetadata.Select(kv => $"{kv.Key}[{string.Join("x", kv.Value.Dimensions)}]"));

            _logger.LogInformation(
                "Nạp thành công mô hình Random Forest ONNX trong {Elapsed}ms. Inputs: {Inputs} | Outputs: {Outputs}",
                sw.ElapsedMilliseconds,
                inputDesc,
                outputDesc);

            return true;
        }
        catch (Exception ex)
        {
            _logger.LogError(ex, "Không thể nạp file ONNX tại '{Path}'. Giữ nguyên trạng thái hiện tại", _modelAbsolutePath);
            return false;
        }
    }

    private void SetupFileSystemWatcher()
    {
        try
        {
            var directory = Path.GetDirectoryName(_modelAbsolutePath);
            var fileName = Path.GetFileName(_modelAbsolutePath);

            if (string.IsNullOrEmpty(directory) || string.IsNullOrEmpty(fileName))
            {
                return;
            }

            if (!Directory.Exists(directory))
            {
                Directory.CreateDirectory(directory);
            }

            _fileWatcher = new FileSystemWatcher(directory, fileName)
            {
                NotifyFilter = NotifyFilters.LastWrite | NotifyFilters.FileName | NotifyFilters.Size | NotifyFilters.CreationTime,
                EnableRaisingEvents = true
            };

            _fileWatcher.Changed += OnModelFileChanged;
            _fileWatcher.Created += OnModelFileChanged;
            _fileWatcher.Renamed += OnModelFileChanged;

            _logger.LogInformation(
                "Cơ chế Hot-Reloading ONNX đã kích hoạt. Đang giám sát file: '{Directory}/{FileName}'",
                directory,
                fileName);
        }
        catch (Exception ex)
        {
            _logger.LogWarning(ex, "Không thể khởi tạo FileSystemWatcher cho Hot-Reloading");
        }
    }

    private void OnModelFileChanged(object sender, FileSystemEventArgs e)
    {
        _logger.LogInformation("Phát hiện thay đổi trên file mô hình: {Path}. Chuẩn bị Hot-Reload...", e.FullPath);

        lock (_debounceLock)
        {
            _debounceCts?.Cancel();
            _debounceCts = new CancellationTokenSource();
            var token = _debounceCts.Token;

            // Debounce 500ms để hệ điều hành hoàn tất việc ghi file
            Task.Delay(500, token).ContinueWith(t =>
            {
                if (t.IsCanceled) return;

                // Thử mở file xem file đã hoàn tất ghi chưa
                if (WaitForFileAvailable(e.FullPath, TimeSpan.FromSeconds(3)))
                {
                    LoadModelInternal();
                }
                else
                {
                    _logger.LogWarning("File model vẫn đang bị khóa bởi tiến trình khác, bỏ qua lần reload này");
                }
            }, TaskScheduler.Default);
        }
    }

    private static bool WaitForFileAvailable(string filePath, TimeSpan timeout)
    {
        var sw = Stopwatch.StartNew();
        while (sw.Elapsed < timeout)
        {
            try
            {
                using var stream = File.Open(filePath, FileMode.Open, FileAccess.Read, FileShare.ReadWrite);
                if (stream.Length > 0)
                {
                    return true;
                }
            }
            catch (IOException)
            {
                Thread.Sleep(100);
            }
        }
        return false;
    }

    private SensorInferenceResult RunOnnxInference(
        InferenceSession session,
        float smoke,
        float gas,
        float co,
        float temp,
        float humidity,
        float aqi,
        bool detected,
        int yoloClass,
        float yoloConf,
        float bboxArea)
    {
        var inputMeta = session.InputMetadata.First();
        var inputName = inputMeta.Key;
        var expectedFeatureCount = inputMeta.Value.Dimensions.Length >= 2 && inputMeta.Value.Dimensions[1] > 0
            ? inputMeta.Value.Dimensions[1]
            : 4;

        // Xây dựng vector đầu vào khớp với số lượng đặc trưng mà model ONNX yêu cầu (4 hoặc 6+)
        var inputValues = BuildInputVector(
            expectedFeatureCount,
            smoke,
            gas,
            co,
            temp,
            humidity,
            aqi,
            detected,
            yoloClass,
            yoloConf,
            bboxArea);
        var dimensions = new[] { 1, expectedFeatureCount };
        var tensor = new DenseTensor<float>(inputValues, dimensions);

        var inputs = new List<NamedOnnxValue>
        {
            NamedOnnxValue.CreateFromTensor(inputName, tensor)
        };

        using var results = session.Run(inputs);

        var rawLabel = 0;
        var detectedClassCount = 0;
        var rawProbabilities = new float[5];

        // Duyệt các output của ONNX (zipmap=False: Output 0 = label Int64, Output 1 = probabilities float[1, 2])
        foreach (var result in results)
        {
            // Output 0: nhãn dự đoán (int64 hoặc int32)
            if (result.Value is Tensor<long> labelTensor)
            {
                rawLabel = (int)labelTensor.GetValue(0);
            }
            else if (result.Value is Tensor<int> labelInt32Tensor)
            {
                rawLabel = labelInt32Tensor.GetValue(0);
            }
            // Output 1: mảng xác suất Tensor<float> shape [1, 2] khi zipmap=False
            else if (result.Value is Tensor<float> probTensor)
            {
                detectedClassCount = probTensor.Rank == 2
                    ? probTensor.Dimensions[1]
                    : (int)probTensor.Length;
                var length = Math.Min(5, detectedClassCount);
                for (var i = 0; i < length; i++)
                {
                    rawProbabilities[i] = probTensor.Rank == 2
                        ? probTensor[0, i]
                        : probTensor.GetValue(i);
                }
            }
            // Fallback tương thích mô hình cũ dùng ZipMap (Sequence of Maps)
            else if (result.Value is IEnumerable<IDictionary<long, float>> mapSeq)
            {
                var firstMap = mapSeq.FirstOrDefault();
                if (firstMap != null)
                {
                    detectedClassCount = firstMap.Count;
                    foreach (var (k, v) in firstMap)
                    {
                        if (k >= 0 && k < 5)
                        {
                            rawProbabilities[k] = v;
                        }
                    }
                }
            }
        }

        // Ghi log chẩn đoán & 1 dòng tổng hợp Sensor Fusion ngay sau khi chạy rf_model.onnx
        var hasBinaryProbabilities = detectedClassCount == 2 && (rawProbabilities[0] > 0f || rawProbabilities[1] > 0f);
        var fireProbability = detectedClassCount == 2
            ? rawProbabilities[1]
            : (rawProbabilities.Any(p => p > 0) ? rawProbabilities[Math.Clamp(rawLabel, 0, 4)] : 0.85f);
        var rfThreshold = Math.Clamp(_options.RfFireThreshold, 0.01f, 0.99f);
        var effectiveLabel = detectedClassCount == 2
            ? (hasBinaryProbabilities ? (fireProbability >= rfThreshold ? 1 : 0) : rawLabel)
            : Math.Clamp(rawLabel, 0, 4);

        var mqGasPpm = Math.Max(gas, co);
        var effectiveYoloClass = detected ? yoloClass : (int)YoloVisionClass.None;
        var yoloLabel = YoloVisionClassExtensions.ToDisplayLabel(effectiveYoloClass);

        if (_options.EnableRfDiagnosticLogging)
        {
            _logger.LogInformation(
                "[RF-DIAG] {InputName}[1x{Count}]=[{Vector}] | RawONNX(Label={RawLabel}, P0={P0:F4}, P1={P1:F4}) | RfFireThreshold={Threshold:F2} => FinalLabel={FinalLabel}",
                inputName,
                expectedFeatureCount,
                string.Join(", ", inputValues.Select(v => v.ToString("F4", CultureInfo.InvariantCulture))),
                rawLabel,
                rawProbabilities[0],
                rawProbabilities[1],
                rfThreshold,
                effectiveLabel);
        }

        _logger.LogInformation(
            "[FUSION] Sensor(T={Temp:F1}, H={Humidity:F1}, Gas={Gas:F1}, CO={Co:F1}, MqGas={MqGas:F1}, AQI={Aqi:F1}) | YOLO(Class={YoloClass} [{YoloLabel}], Detected={Detected}, Conf={YoloConf:F2}, Area={BboxArea:F4}) => RF_Result: Label={Label} (Prob={Prob:F2})",
            temp,
            humidity,
            gas,
            co,
            mqGasPpm,
            aqi,
            effectiveYoloClass,
            yoloLabel,
            detected,
            detected ? yoloConf : 0f,
            detected ? bboxArea : 0f,
            effectiveLabel,
            fireProbability);

        // Quy đổi đầu ra nhị phân (2 class: 0 = Không cháy, 1 = Cháy) sang thang 5 cấp độ của hệ thống
        if (detectedClassCount == 2)
        {
            return MapBinaryOutputToRiskResult(effectiveLabel, rawProbabilities[0], rawProbabilities[1]);
        }

        // Mô hình 5 class chuẩn [0..4]
        var predictedClass = Math.Clamp(rawLabel, 0, 4);
        var confidence = rawProbabilities.Any(p => p > 0)
            ? rawProbabilities[predictedClass]
            : 0.85f;

        if (!rawProbabilities.Any(p => p > 0))
        {
            rawProbabilities[predictedClass] = confidence;
        }

        return new SensorInferenceResult
        {
            RiskClass = (FireRiskClass)predictedClass,
            Confidence = confidence,
            Probabilities = rawProbabilities,
            ModelSource = "ONNX-RandomForest",
            RawLabel = rawLabel,
            FireProbability = fireProbability
        };
    }

    private static float[] BuildInputVector(
        int expectedFeatureCount,
        float smoke,
        float gas,
        float co,
        float temp,
        float humidity,
        float aqi,
        bool detected,
        int yoloClass,
        float yoloConf,
        float bboxArea)
    {
        // Chuẩn hóa khí gas cho Random Forest: Math.Max(gas_smoke_ppm, co_ppm); KHÔNG đưa aqi_ppm vào ONNX
        var mqGasPpm = Math.Max(gas, co);
        var effectiveYoloClass = detected ? yoloClass : (int)YoloVisionClass.None;
        var effectiveYoloConf = detected ? yoloConf : 0f;
        var effectiveBboxArea = detected ? bboxArea : 0f;

        // Thứ tự chuẩn 6 cột của rf_model.onnx mới:
        // [ (float)yolo_class, yolo_conf, bbox_area, temp_c, humidity_pct, mqGasPpm ]
        var baseFeatures = expectedFeatureCount <= 4
            ? new[] { smoke, gas, co, temp }
            : new[]
            {
                (float)effectiveYoloClass,
                effectiveYoloConf,
                effectiveBboxArea,
                temp,
                humidity,
                mqGasPpm
            };

        if (baseFeatures.Length == expectedFeatureCount)
        {
            return baseFeatures;
        }

        var vector = new float[expectedFeatureCount];
        Array.Copy(baseFeatures, vector, Math.Min(baseFeatures.Length, expectedFeatureCount));
        return vector;
    }

    private static SensorInferenceResult MapBinaryOutputToRiskResult(
        int rawLabel,
        float safeProb,
        float fireProb)
    {
        var mappedClass = FireRiskClass.Safe;
        float confidence;

        if (rawLabel >= 1)
        {
            confidence = fireProb > 0 ? fireProb : 0.85f;
            mappedClass = confidence >= 0.85f
                ? FireRiskClass.FireConfirmed
                : confidence >= 0.70f
                    ? FireRiskClass.HighRisk
                    : FireRiskClass.MediumRisk;
        }
        else
        {
            confidence = safeProb > 0 ? safeProb : 0.85f;
        }

        var mappedProbs = new float[5];
        mappedProbs[0] = safeProb;
        if (mappedClass != FireRiskClass.Safe)
        {
            mappedProbs[(int)mappedClass] = confidence;
        }

        return new SensorInferenceResult
        {
            RiskClass = mappedClass,
            Confidence = confidence,
            Probabilities = mappedProbs,
            ModelSource = "ONNX-RandomForest",
            RawLabel = rawLabel,
            FireProbability = fireProb
        };
    }

    /// <summary>
    /// Chế độ suy luận dự phòng nếu chưa có file ONNX trên đĩa.
    /// Dựa trên các ngưỡng an toàn để tính toán giả lập chuẩn xác.
    /// </summary>
    private static SensorInferenceResult RunFallbackInference(float smoke, float gas, float co, float temp)
    {
        var riskScore = 0;

        if (smoke > 0.8f || gas > 500f || co > 200f || temp > 55f)
        {
            riskScore = 4; // Cháy xác nhận
        }
        else if (smoke > 0.6f || gas > 350f || co > 120f || temp > 45f)
        {
            riskScore = 3; // Nguy hiểm cao
        }
        else if (smoke > 0.4f || gas > 200f || co > 70f || temp > 38f)
        {
            riskScore = 2; // Nguy hiểm trung bình
        }
        else if (smoke > 0.2f || gas > 100f || co > 40f || temp > 32f)
        {
            riskScore = 1; // Nguy cơ thấp
        }
        else
        {
            riskScore = 0; // An toàn
        }

        var probs = new float[5];
        probs[riskScore] = 0.90f;

        return new SensorInferenceResult
        {
            RiskClass = (FireRiskClass)riskScore,
            Confidence = 0.90f,
            Probabilities = probs,
            ModelSource = "Fallback-RuleBased"
        };
    }

    private bool _disposed;

    public void Dispose()
    {
        if (_disposed) return;
        _disposed = true;

        try { _debounceCts?.Dispose(); } catch {}
        try { _fileWatcher?.Dispose(); } catch {}

        try
        {
            _sessionLock.EnterWriteLock();
            try
            {
                _session?.Dispose();
                _session = null;
            }
            finally
            {
                _sessionLock.ExitWriteLock();
            }
        }
        catch {}

        try { _sessionLock.Dispose(); } catch {}
        GC.SuppressFinalize(this);
    }
}
