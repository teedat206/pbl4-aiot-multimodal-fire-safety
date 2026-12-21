import '../modules/dashboard/controllers/dashboard_controller.dart';

/// Bộ lọc nguồn phát sinh cảnh báo (A4).
enum AlertSourceFilter { all, sensor, aiVision }

/// Bộ lọc khoảng thời gian cho Nhật ký cảnh báo (A4).
enum AlertTimeRangeFilter { all, last5m, last15m, last60m }

/// Một nhóm sự kiện hiển thị trên Nhật ký cảnh báo (B5).
/// - Sự kiện đã ghim luôn đứng riêng lẻ ở đầu danh sách (`isPinned = true`).
/// - Các sự kiện thường liên tiếp trùng cấp độ + nội dung + nguồn trong cùng 1 phút được gộp thành 1 nhóm (`count > 1`).
class GroupedAlertLog {
  final DashboardEventItem primary;
  final List<DashboardEventItem> items;
  final bool isPinned;
  final String groupKey;

  const GroupedAlertLog({
    required this.primary,
    required this.items,
    required this.isPinned,
    required this.groupKey,
  });

  int get count => items.length;
  bool get isGroup => items.length > 1;
}

/// Bộ xử lý thuần logic (dễ unit test trên Dart VM) cho bộ lọc/tìm kiếm (A4)
/// và ghim + gộp trùng theo phút (B5).
class AlertLogProcessor {
  static bool isAiVisionSource(String source) {
    final s = source.toLowerCase();
    return s.contains('ai') ||
        s.contains('vision') ||
        s.contains('camera') ||
        s.contains('yolo');
  }

  static Duration? durationForTimeRange(AlertTimeRangeFilter range) {
    switch (range) {
      case AlertTimeRangeFilter.all:
        return null;
      case AlertTimeRangeFilter.last5m:
        return const Duration(minutes: 5);
      case AlertTimeRangeFilter.last15m:
        return const Duration(minutes: 15);
      case AlertTimeRangeFilter.last60m:
        return const Duration(minutes: 60);
    }
  }

  /// Lọc danh sách sự kiện theo cấp độ (T0–T4), nguồn, khoảng thời gian và từ khóa.
  static List<DashboardEventItem> filterEvents({
    required List<DashboardEventItem> events,
    int? levelFilter,
    AlertSourceFilter sourceFilter = AlertSourceFilter.all,
    AlertTimeRangeFilter timeRangeFilter = AlertTimeRangeFilter.all,
    String query = '',
    DateTime? now,
  }) {
    final trimmedQuery = query.trim().toLowerCase();
    final maxAge = durationForTimeRange(timeRangeFilter);
    final refNow = now ?? DateTime.now();

    return events.where((ev) {
      if (levelFilter != null && ev.level != levelFilter) {
        return false;
      }

      if (sourceFilter == AlertSourceFilter.aiVision &&
          !isAiVisionSource(ev.source)) {
        return false;
      }
      if (sourceFilter == AlertSourceFilter.sensor &&
          isAiVisionSource(ev.source)) {
        return false;
      }

      if (maxAge != null) {
        final age = refNow.difference(ev.timestamp);
        if (age > maxAge) return false;
      }

      if (trimmedQuery.isNotEmpty) {
        final haystack =
            '${ev.title} ${ev.source} t${ev.level}'.toLowerCase();
        if (!haystack.contains(trimmedQuery)) return false;
      }

      return true;
    }).toList();
  }

  static String _minuteBucketKey(DashboardEventItem ev) {
    final t = ev.timestamp.toLocal();
    final normTitle = ev.title.trim().toLowerCase();
    final normSource = ev.source.trim().toLowerCase();
    return '${t.year}-${t.month}-${t.day}-${t.hour}-${t.minute}|${ev.level}|$normSource|$normTitle';
  }

  /// Kết hợp danh sách đã ghim (đứng đầu) và danh sách thường đã gộp các dòng liên tiếp
  /// cùng cấp độ, cùng nội dung/nguồn trong cùng 1 phút.
  static List<GroupedAlertLog> buildGroupedLogs({
    required List<DashboardEventItem> pinnedFiltered,
    required List<DashboardEventItem> regularFiltered,
  }) {
    final result = <GroupedAlertLog>[];
    final pinnedIds = <String>{};

    for (final p in pinnedFiltered) {
      pinnedIds.add(p.id);
      result.add(
        GroupedAlertLog(
          primary: p,
          items: [p],
          isPinned: true,
          groupKey: 'pin_${p.id}',
        ),
      );
    }

    final remaining =
        regularFiltered.where((e) => !pinnedIds.contains(e.id)).toList();

    int i = 0;
    while (i < remaining.length) {
      final first = remaining[i];
      final bucketKey = _minuteBucketKey(first);
      final cluster = <DashboardEventItem>[first];

      int j = i + 1;
      while (j < remaining.length &&
          _minuteBucketKey(remaining[j]) == bucketKey) {
        cluster.add(remaining[j]);
        j++;
      }

      result.add(
        GroupedAlertLog(
          primary: first,
          items: cluster,
          isPinned: false,
          groupKey: 'grp_${first.id}_$bucketKey',
        ),
      );
      i = j;
    }

    return result;
  }
}
