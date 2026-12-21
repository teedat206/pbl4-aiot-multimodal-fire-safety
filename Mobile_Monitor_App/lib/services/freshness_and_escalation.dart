/// Thông tin độ trễ dữ liệu (D1) hiển thị gọn gàng trên Topbar.
class DataFreshnessInfo {
  final bool hasData;
  final int ageSeconds;
  final bool isStale;
  final String label;

  const DataFreshnessInfo({
    required this.hasData,
    required this.ageSeconds,
    required this.isStale,
    required this.label,
  });
}

/// Bộ tính độ trễ dữ liệu thuần logic (D1):
/// - `< staleThresholdSeconds` (mặc định 12s): `"Cập nhật Xs trước"`
/// - `>= staleThresholdSeconds`: `"Dữ liệu cũ Xs trước"` (cảnh báo vàng dịu)
class DataFreshnessCalculator {
  static const int defaultStaleThresholdSeconds = 12;

  static DataFreshnessInfo evaluate({
    required bool hasData,
    required DateTime? lastReceivedAt,
    DateTime? now,
    int staleThresholdSeconds = defaultStaleThresholdSeconds,
  }) {
    if (!hasData || lastReceivedAt == null) {
      return const DataFreshnessInfo(
        hasData: false,
        ageSeconds: 0,
        isStale: false,
        label: 'Chưa có dữ liệu',
      );
    }

    final refNow = now ?? DateTime.now();
    final rawSec = refNow.difference(lastReceivedAt).inSeconds;
    final ageSec = rawSec < 0 ? 0 : rawSec;
    final stale = ageSec >= staleThresholdSeconds;

    return DataFreshnessInfo(
      hasData: true,
      ageSeconds: ageSec,
      isStale: stale,
      label: stale
          ? 'Dữ liệu cũ ${ageSec}s trước'
          : 'Cập nhật ${ageSec}s trước',
    );
  }
}

/// Sự kiện leo thang cấp độ lên T3 hoặc T4 (B1).
class EscalationEvent {
  final int fromLevel;
  final int toLevel;
  final DateTime timestamp;

  const EscalationEvent({
    required this.fromLevel,
    required this.toLevel,
    required this.timestamp,
  });

  String get toastMessage => 'Leo thang T$fromLevel → T$toLevel';
}

/// Bộ phát hiện leo thang cấp độ (B1):
/// - CHỈ kích hoạt khi mức cảnh báo TĂNG LÊN `T3` hoặc `T4` (`toLevel >= 3 && toLevel > previousLevel`).
/// - KHÔNG lặp lại khi các gói tin tiếp theo giữ nguyên mức T3/T4 hoặc giảm mức.
class EscalationDetector {
  int _lastLevel = 0;

  int get lastLevel => _lastLevel;

  EscalationEvent? evaluate({
    required bool hasData,
    required int level,
    DateTime? at,
  }) {
    final clamped = hasData ? level.clamp(0, 4) : 0;
    final prev = _lastLevel;
    _lastLevel = clamped;

    if (!hasData) return null;
    if (clamped >= 3 && clamped > prev) {
      return EscalationEvent(
        fromLevel: prev,
        toLevel: clamped,
        timestamp: at ?? DateTime.now(),
      );
    }
    return null;
  }

  void reset() {
    _lastLevel = 0;
  }
}
