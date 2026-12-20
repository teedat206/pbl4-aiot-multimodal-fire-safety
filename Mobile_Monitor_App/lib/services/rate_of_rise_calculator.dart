import 'dart:collection';

/// Một mẫu telemetry dùng để tính tốc độ biến thiên.
class RateSample {
  final DateTime time;
  final double temp;
  final double gas;

  const RateSample({
    required this.time,
    required this.temp,
    required this.gas,
  });
}

/// Kết quả tốc độ biến thiên (Rate-of-Rise) trong cửa sổ trượt.
class RateOfRiseResult {
  /// Tốc độ nhiệt độ `°C / 10 giây`. `null` khi chưa đủ dữ liệu.
  final double? tempRatePer10s;

  /// Tốc độ khí gas `ppm / giây`. `null` khi chưa đủ dữ liệu.
  final double? gasRatePerSec;

  /// Nhiệt độ tăng nhanh (`tempRatePer10s >= ngưỡng`).
  final bool isTempRapid;

  /// Khí gas tăng nhanh (`gasRatePerSec >= ngưỡng`).
  final bool isGasRapid;

  const RateOfRiseResult({
    required this.tempRatePer10s,
    required this.gasRatePerSec,
    required this.isTempRapid,
    required this.isGasRapid,
  });

  const RateOfRiseResult.insufficient()
      : tempRatePer10s = null,
        gasRatePerSec = null,
        isTempRapid = false,
        isGasRapid = false;

  bool get hasEnoughData => tempRatePer10s != null && gasRatePerSec != null;

  /// Cờ tổng: bất kỳ kênh nào tăng nhanh.
  bool get isRapidRise => isTempRapid || isGasRapid;
}

/// Bộ tính toán thuần logic (không phụ thuộc Flutter) cho chỉ báo Rate-of-Rise.
///
/// - Giữ bộ đệm trượt các mẫu trong [windowSeconds] giây gần nhất (mặc định 10s).
/// - Chỉ tính khi có ít nhất 2 mẫu và khoảng cách thời gian giữa mẫu cũ nhất
///   và mới nhất trong cửa sổ `>= minSpanSeconds` (mặc định 2s) để tránh nhiễu.
/// - Nhiệt độ: `tempRatePer10s >= tempRapidThresholdPer10s` (mặc định 1.5 °C/10s).
/// - Khí gas: `gasRatePerSec >= gasRapidThresholdPerSec` (mặc định 50 ppm/s).
class RateOfRiseCalculator {
  final double windowSeconds;
  final double minSpanSeconds;
  final double tempRapidThresholdPer10s;
  final double gasRapidThresholdPerSec;

  RateOfRiseCalculator({
    this.windowSeconds = 10,
    this.minSpanSeconds = 2,
    this.tempRapidThresholdPer10s = 1.5,
    this.gasRapidThresholdPerSec = 50,
  });

  final Queue<RateSample> _samples = Queue<RateSample>();

  int get sampleCount => _samples.length;

  /// Thêm mẫu mới. Mẫu có thời gian không lớn hơn mẫu gần nhất sẽ bị bỏ qua
  /// (chống trùng lặp / đảo thứ tự gói tin).
  void addSample(DateTime time, double temp, double gas) {
    if (!temp.isFinite || !gas.isFinite) return;
    if (_samples.isNotEmpty && !time.isAfter(_samples.last.time)) return;

    _samples.addLast(RateSample(time: time, temp: temp, gas: gas));

    final cutoffMs = (windowSeconds * 1000).round();
    while (_samples.length > 2 &&
        time.difference(_samples.first.time).inMilliseconds > cutoffMs) {
      _samples.removeFirst();
    }
  }

  /// Xóa toàn bộ bộ đệm (mất kết nối, đổi thiết bị, bật/tắt Demo...).
  void reset() => _samples.clear();

  RateOfRiseResult compute() {
    if (_samples.length < 2) return const RateOfRiseResult.insufficient();

    final first = _samples.first;
    final last = _samples.last;
    final spanSec = last.time.difference(first.time).inMilliseconds / 1000.0;
    if (spanSec < minSpanSeconds) return const RateOfRiseResult.insufficient();

    final tempRate = (last.temp - first.temp) / spanSec * 10.0;
    final gasRate = (last.gas - first.gas) / spanSec;

    return RateOfRiseResult(
      tempRatePer10s: tempRate,
      gasRatePerSec: gasRate,
      isTempRapid: tempRate >= tempRapidThresholdPer10s,
      isGasRapid: gasRate >= gasRapidThresholdPerSec,
    );
  }

  // ─── Định dạng hiển thị (tabular-nums, theo chuẩn thẻ cảm biến) ──────────

  static const double tempStableEpsilon = 0.3; // °C/10s
  static const double gasStableEpsilon = 5.0; // ppm/s

  /// `▲ +1.8 °C/10s` · `▼ -0.6 °C/10s` · `— Ổn định`
  static String formatTempRate(double? ratePer10s) {
    if (ratePer10s == null || !ratePer10s.isFinite) return '— Đang đo xu hướng';
    if (ratePer10s.abs() < tempStableEpsilon) return '— Ổn định';
    final arrow = ratePer10s > 0 ? '▲ +' : '▼ -';
    return '$arrow${ratePer10s.abs().toStringAsFixed(1)} °C/10s';
  }

  /// `▲ +120 ppm/s` · `▼ -15 ppm/s` · `— Ổn định`
  static String formatGasRate(double? ratePerSec) {
    if (ratePerSec == null || !ratePerSec.isFinite) return '— Đang đo xu hướng';
    if (ratePerSec.abs() < gasStableEpsilon) return '— Ổn định';
    final arrow = ratePerSec > 0 ? '▲ +' : '▼ -';
    return '$arrow${ratePerSec.abs().toStringAsFixed(0)} ppm/s';
  }

  /// `1` tăng, `-1` giảm, `0` ổn định / chưa đủ dữ liệu.
  static int directionOfTemp(double? ratePer10s) {
    if (ratePer10s == null || !ratePer10s.isFinite) return 0;
    if (ratePer10s.abs() < tempStableEpsilon) return 0;
    return ratePer10s > 0 ? 1 : -1;
  }

  static int directionOfGas(double? ratePerSec) {
    if (ratePerSec == null || !ratePerSec.isFinite) return 0;
    if (ratePerSec.abs() < gasStableEpsilon) return 0;
    return ratePerSec > 0 ? 1 : -1;
  }
}
