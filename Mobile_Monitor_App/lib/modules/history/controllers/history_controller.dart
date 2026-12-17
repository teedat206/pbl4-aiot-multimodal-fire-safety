import 'package:get/get.dart';
import '../../../app/data/models/alert_log_model.dart';
import '../../../app/services/signalr_service.dart';

class HistoryController extends GetxController {
  // Danh sách gốc chứa toàn bộ lịch sử
  final allLogs = <AlertLogModel>[].obs;

  // Biến lưu trạng thái bộ lọc
  final selectedSeverity = 'ALL'.obs; // 'ALL', 'DANGER', 'WARNING', 'NORMAL'
  final selectedDate = Rxn<DateTime>();

  Worker? _alertWorker;

  @override
  void onInit() {
    super.onInit();
    loadLogs();
  }

  @override
  void onClose() {
    _alertWorker?.dispose();
    super.onClose();
  }

  void loadLogs() {
    final mockLogs = _buildMockLogs();
    if (Get.isRegistered<SignalRService>()) {
      final signalR = Get.find<SignalRService>();
      allLogs.assignAll([...signalR.recentAlerts, ...mockLogs]);
      _alertWorker?.dispose();
      _alertWorker = ever<List<AlertLogModel>>(signalR.recentAlerts, (liveAlerts) {
        allLogs.assignAll([...liveAlerts, ...mockLogs]);
      });
    } else {
      allLogs.assignAll(mockLogs);
    }
  }

  List<AlertLogModel> _buildMockLogs() {
    return [
      AlertLogModel(
        id: '1',
        timestamp: DateTime.now().subtract(const Duration(minutes: 20)),
        alertType: 'Cảnh báo AI',
        severity: 'DANGER',
        value: 'Phát hiện Lửa',
        message: 'Phát hiện ngọn lửa qua Live Camera ESP32-CAM',
      ),
      AlertLogModel(
        id: '2',
        timestamp: DateTime.now().subtract(const Duration(hours: 3)),
        alertType: 'Khí Gas',
        severity: 'WARNING',
        value: '420 ppm',
        message: 'Nồng độ khí Gas vượt ngưỡng an toàn',
      ),
      AlertLogModel(
        id: '3',
        timestamp: DateTime.now().subtract(const Duration(days: 1)),
        alertType: 'Nhiệt độ',
        severity: 'DANGER',
        value: '68 °C',
        message: 'Nhiệt độ phòng tăng cao đột biến',
      ),
      AlertLogModel(
        id: '4',
        timestamp: DateTime.now().subtract(const Duration(days: 2)),
        alertType: 'Hệ thống',
        severity: 'NORMAL',
        value: 'Khởi động',
        message: 'Kết nối thiết bị IoT hoàn tất',
      ),
    ];
  }

  // Danh sách sau khi lọc Realtime
  List<AlertLogModel> get filteredLogs {
    return allLogs.where((log) {
      final bool matchSeverity =
          selectedSeverity.value == 'ALL' || log.severity == selectedSeverity.value;

      bool matchDate = true;
      if (selectedDate.value != null) {
        matchDate = log.timestamp.year == selectedDate.value!.year &&
            log.timestamp.month == selectedDate.value!.month &&
            log.timestamp.day == selectedDate.value!.day;
      }

      return matchSeverity && matchDate;
    }).toList();
  }

  // Đếm chỉ số Thống kê
  int get totalCount => allLogs.length;
  int get dangerCount => allLogs.where((e) => e.severity == 'DANGER').length;
  int get warningCount => allLogs.where((e) => e.severity == 'WARNING').length;

  void setSeverityFilter(String severity) {
    selectedSeverity.value = severity;
  }

  void setDateFilter(DateTime? date) {
    selectedDate.value = date;
  }

  void clearFilters() {
    selectedSeverity.value = 'ALL';
    selectedDate.value = null;
  }
}
