import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../controllers/history_controller.dart';
import '../../../app/data/models/alert_log_model.dart';

class HistoryView extends GetView<HistoryController> {
  const HistoryView({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF121212),
      appBar: AppBar(
        title: const Text('Lịch sử & Thống kê'),
        backgroundColor: const Color(0xFF1E1E1E),
        elevation: 0,
      ),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          children: [
            // 1. Thẻ Thống kê sự cố
            _buildStatHeader(),
            const SizedBox(height: 16),

            // 2. Thanh Bộ lọc
            _buildFilterSection(context),
            const SizedBox(height: 16),

            // 3. Danh sách nhật ký sự cố
            Expanded(
              child: Obx(() {
                final logs = controller.filteredLogs;
                if (logs.isEmpty) {
                  return const Center(
                    child: Text(
                      'Không tìm thấy nhật ký sự cố phù hợp',
                      style: TextStyle(color: Colors.grey),
                    ),
                  );
                }
                return ListView.builder(
                  itemCount: logs.length,
                  itemBuilder: (context, index) {
                    return _buildLogCard(logs[index]);
                  },
                );
              }),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatHeader() {
    return Obx(() => Row(
      children: [
        _buildStatCard('Tổng số', controller.totalCount.toString(), Colors.blue),
        const SizedBox(width: 8),
        _buildStatCard('Nguy hiểm', controller.dangerCount.toString(), Colors.redAccent),
        const SizedBox(width: 8),
        _buildStatCard('Cảnh báo', controller.warningCount.toString(), Colors.orangeAccent),
      ],
    ));
  }

  Widget _buildStatCard(String title, String count, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
        decoration: BoxDecoration(
          color: const Color(0xFF1E1E1E),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: color.withValues(alpha: 0.4)),
        ),
        child: Column(
          children: [
            Text(title, style: const TextStyle(color: Colors.grey, fontSize: 12)),
            const SizedBox(height: 4),
            Text(
              count,
              style: TextStyle(color: color, fontSize: 22, fontWeight: FontWeight.bold),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFilterSection(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF1E1E1E),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Obx(() {
                  final dateText = controller.selectedDate.value == null
                      ? 'Tất cả các ngày'
                      : "${controller.selectedDate.value!.day}/${controller.selectedDate.value!.month}/${controller.selectedDate.value!.year}";
                  return OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: const BorderSide(color: Colors.grey),
                    ),
                    icon: const Icon(Icons.calendar_month, size: 18),
                    label: Text(dateText, style: const TextStyle(fontSize: 12)),
                    onPressed: () async {
                      DateTime? picked = await showDatePicker(
                        context: context,
                        initialDate: DateTime.now(),
                        firstDate: DateTime(2025),
                        lastDate: DateTime.now(),
                      );
                      if (picked != null) controller.setDateFilter(picked);
                    },
                  );
                }),
              ),
              const SizedBox(width: 8),
              IconButton(
                icon: const Icon(Icons.restart_alt, color: Colors.grey),
                onPressed: () => controller.clearFilters(),
                tooltip: 'Xóa bộ lọc',
              ),
            ],
          ),
          const SizedBox(height: 8),
          Obx(() => SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _buildFilterChip('Tất cả', 'ALL'),
                _buildFilterChip('Nguy hiểm', 'DANGER', Colors.redAccent),
                _buildFilterChip('Cảnh báo', 'WARNING', Colors.orangeAccent),
                _buildFilterChip('Bình thường', 'NORMAL', Colors.green),
              ],
            ),
          )),
        ],
      ),
    );
  }

  Widget _buildFilterChip(String label, String value, [Color? activeColor]) {
    final isSelected = controller.selectedSeverity.value == value;
    return Padding(
      padding: const EdgeInsets.only(right: 8.0),
      child: ChoiceChip(
        label: Text(label),
        selected: isSelected,
        selectedColor: activeColor ?? Colors.blue,
        backgroundColor: Colors.grey[800],
        labelStyle: TextStyle(
          color: isSelected ? Colors.white : Colors.grey,
          fontSize: 12,
        ),
        onSelected: (_) => controller.setSeverityFilter(value),
      ),
    );
  }

  Widget _buildLogCard(AlertLogModel log) {
    Color color;
    IconData icon;

    switch (log.severity) {
      case 'DANGER':
        color = Colors.redAccent;
        icon = Icons.warning_amber_rounded;
        break;
      case 'WARNING':
        color = Colors.orangeAccent;
        icon = Icons.error_outline;
        break;
      default:
        color = Colors.green;
        icon = Icons.check_circle_outline;
    }

    final formattedTime = "${log.timestamp.hour.toString().padLeft(2, '0')}:${log.timestamp.minute.toString().padLeft(2, '0')} - ${log.timestamp.day}/${log.timestamp.month}/${log.timestamp.year}";

    return Card(
      color: const Color(0xFF1E1E1E),
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: color.withValues(alpha: 0.2),
          child: Icon(icon, color: color),
        ),
        title: Text(
          "${log.alertType} (${log.value})",
          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          
          children: [
            const SizedBox(height: 4),
            Text(log.message, style: const TextStyle(color: Colors.white70, fontSize: 13)),
            const SizedBox(height: 6),
            Text(formattedTime, style: const TextStyle(color: Colors.grey, fontSize: 11)),
          ],
        ),
      ),
    );
  }
}