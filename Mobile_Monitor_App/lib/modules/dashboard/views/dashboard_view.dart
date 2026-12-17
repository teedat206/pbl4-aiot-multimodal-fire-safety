import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../../core/constants/app_constants.dart';
import '../../../routes/app_pages.dart';
import '../controllers/dashboard_controller.dart';
import 'ai_status_card.dart';
import 'video_stream_card.dart';

class DashboardView extends GetView<DashboardController> {
  const DashboardView({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF11141A),
      appBar: AppBar(
        backgroundColor: const Color(0xFF11141A),
        elevation: 0,
        titleSpacing: 12,
        title: Row(
          children: [
            const Text('🔥 ', style: TextStyle(fontSize: 16)),
            const Expanded(
              child: Text(
                'AIoT Fire Safety',
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                ),
              ),
            ),
            const SizedBox(width: 6),
            Obx(() {
              final isConnected = controller.isConnected.value;
              return Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                decoration: BoxDecoration(
                  color: isConnected
                      ? Colors.green.withValues(alpha: 0.15)
                      : Colors.red.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: isConnected
                        ? Colors.greenAccent.withValues(alpha: 0.5)
                        : Colors.redAccent.withValues(alpha: 0.5),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.circle,
                      color: isConnected ? Colors.greenAccent : Colors.redAccent,
                      size: 8,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      isConnected ? 'Online' : 'Offline',
                      style: TextStyle(
                        color: isConnected ? Colors.greenAccent : Colors.redAccent,
                        fontSize: 10,
                      ),
                    ),
                  ],
                ),
              );
            }),
          ],
        ),
        actions: [
          IconButton(
            onPressed: () => _showServerConfigDialog(context),
            icon: const Icon(Icons.settings_ethernet, color: Colors.white70, size: 20),
            tooltip: 'Cấu hình IP Server',
          ),
          IconButton(
            onPressed: () => Get.toNamed(Routes.HISTORY),
            icon: const Icon(Icons.notifications_active, color: Colors.amber, size: 20),
            tooltip: 'Lịch sử cảnh báo',
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 1. Thẻ trạng thái AI 5 cấp độ
            Obx(() => AiStatusCard(
                  aiClass: controller.currentAiClass.value,
                )),
            const SizedBox(height: 12),

            // Sub-status vision & environment
            Obx(() {
              final aiClass = controller.currentAiClass.value;
              final visionStatus = aiClass >= 3
                  ? 'Phát hiện nguy cơ cao'
                  : aiClass >= 1
                      ? 'Có dấu hiệu bất thường'
                      : 'An toàn (Class 0)';
              final visionColor = aiClass >= 3
                  ? Colors.redAccent
                  : aiClass >= 1
                      ? Colors.amber
                      : Colors.greenAccent;

              return Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: Row(
                      children: [
                        const Icon(Icons.remove_red_eye_outlined, color: Colors.grey, size: 14),
                        const SizedBox(width: 4),
                        const Text('AI Vision: ', style: TextStyle(color: Colors.grey, fontSize: 11)),
                        Flexible(
                          child: Text(
                            visionStatus,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: visionColor,
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Row(
                    children: [
                      const Icon(Icons.water_drop_outlined, color: Colors.blueAccent, size: 14),
                      const SizedBox(width: 4),
                      const Text('DHT20: ', style: TextStyle(color: Colors.grey, fontSize: 11)),
                      Text(
                        'Ẩm ${controller.humidity.value.toStringAsFixed(0)}%',
                        style: const TextStyle(color: Colors.white, fontSize: 11),
                      ),
                    ],
                  ),
                ],
              );
            }),
            const SizedBox(height: 16),

            // 2. Khung Video Stream Camera
            Obx(() => VideoStreamCard(
                  key: ValueKey(controller.cameraUrl),
                  streamUrl: controller.cameraUrl,
                  isRunning: controller.isCameraRunning.value,
                )),
            const SizedBox(height: 20),

            // 3. TIÊU ĐỀ CẢM BIẾN REALTIME
            const Text(
              'CHỈ SỐ THỜI GIAN THỰC',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: Colors.grey,
                letterSpacing: 1.1,
              ),
            ),
            const SizedBox(height: 12),

            // 4. Lưới hiển thị các thẻ cảm biến realtime (mỗi thẻ tự Obx độc lập)
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
              childAspectRatio: 1.1,
              children: [
                Obx(() {
                  final val = controller.temperature.value;
                  return _buildCustomSensorCard(
                    'Nhiệt độ (DHT20)',
                    _statusLabel(val, AppConstants.tempWarningThreshold, AppConstants.tempAlarmThreshold),
                    '${val.toStringAsFixed(1)} °C',
                    '(Ngưỡng: ${AppConstants.tempAlarmThreshold.toInt()}°C)',
                    Icons.thermostat,
                    const Color(0xFFFF7043),
                    controller.tempChartData.toList(),
                    () => _showSensorTrendModal(
                      context,
                      'NHIỆT ĐỘ (DHT20)',
                      val,
                      '°C',
                      const Color(0xFFFF7043),
                      AppConstants.tempAlarmThreshold,
                      controller.tempChartData.toList(),
                    ),
                  );
                }),
                Obx(() {
                  final val = controller.gasLevel.value;
                  return _buildCustomSensorCard(
                    'Khí Gas (MQ-2)',
                    _statusLabel(val, AppConstants.gasWarningThreshold, AppConstants.gasAlarmThreshold),
                    '${val.toStringAsFixed(0)} ppm',
                    '(Ngưỡng: ${AppConstants.gasAlarmThreshold.toInt()})',
                    Icons.local_fire_department,
                    const Color(0xFFFFA726),
                    controller.gasChartData.toList(),
                    () => _showSensorTrendModal(
                      context,
                      'KHÍ GAS (MQ-2)',
                      val,
                      'ppm',
                      const Color(0xFFFFA726),
                      AppConstants.gasAlarmThreshold,
                      controller.gasChartData.toList(),
                    ),
                  );
                }),
                Obx(() {
                  final val = controller.smokeLevel.value;
                  return _buildCustomSensorCard(
                    'Khói / Khét (MQ-135)',
                    _statusLabel(val, AppConstants.smokeWarningThreshold, AppConstants.smokeAlarmThreshold),
                    '${val.toStringAsFixed(0)} AQI',
                    '(Ngưỡng: ${AppConstants.smokeAlarmThreshold.toInt()})',
                    Icons.cloud,
                    const Color(0xFF42A5F5),
                    controller.smokeChartData.toList(),
                    () => _showSensorTrendModal(
                      context,
                      'KHÓI / KHÉT (MQ-135)',
                      val,
                      'AQI',
                      const Color(0xFF42A5F5),
                      AppConstants.smokeAlarmThreshold,
                      controller.smokeChartData.toList(),
                    ),
                  );
                }),
                Obx(() {
                  final val = controller.coLevel.value;
                  return _buildCustomSensorCard(
                    'Khí CO (MQ-7)',
                    _statusLabel(val, AppConstants.coWarningThreshold, AppConstants.coAlarmThreshold),
                    '${val.toStringAsFixed(1)} ppm',
                    '(Ngưỡng: ${AppConstants.coAlarmThreshold.toInt()})',
                    Icons.air,
                    const Color(0xFFEF5350),
                    controller.coChartData.toList(),
                    () => _showSensorTrendModal(
                      context,
                      'KHÍ CO (MQ-7)',
                      val,
                      'ppm',
                      const Color(0xFFEF5350),
                      AppConstants.coAlarmThreshold,
                      controller.coChartData.toList(),
                    ),
                  );
                }),
              ],
            ),
            const SizedBox(height: 24),

            // 5. CỤM NÚT ĐIỀU KHIỂN NHANH & ĐỘ NHẠY AI
            const Text(
              'ĐIỀU KHIỂN NHANH & ĐỘ NHẠY AI',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: Colors.grey,
                letterSpacing: 1.1,
              ),
            ),
            const SizedBox(height: 12),
            _buildQuickControlPanel(context),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  String _statusLabel(double value, double warnThreshold, double dangerThreshold) {
    if (value >= dangerThreshold) return 'Nguy hiểm';
    if (value >= warnThreshold) return 'Cảnh báo';
    return 'Bình thường';
  }

  // WIDGET THẺ CẢM BIẾN
  Widget _buildCustomSensorCard(
    String title,
    String subTitle,
    String value,
    String note,
    IconData icon,
    Color color,
    List<FlSpot> spots,
    VoidCallback onTap,
  ) {
    final isDanger = subTitle == 'Nguy hiểm';
    final isWarning = subTitle == 'Cảnh báo';
    final subTitleColor = isDanger
        ? Colors.redAccent
        : isWarning
            ? Colors.amber
            : Colors.grey;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color(0xFF181C24),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isDanger ? Colors.redAccent.withValues(alpha: 0.6) : Colors.white10,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: color, size: 16),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(left: 22.0),
              child: Text(
                subTitle,
                style: TextStyle(color: subTitleColor, fontSize: 10),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              value,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
            ),
            const Spacer(),
            SizedBox(
              height: 24,
              child: spots.isNotEmpty
                  ? LineChart(
                      LineChartData(
                        gridData: const FlGridData(show: false),
                        titlesData: const FlTitlesData(show: false),
                        borderData: FlBorderData(show: false),
                        lineBarsData: [
                          LineChartBarData(
                            spots: spots,
                            isCurved: true,
                            color: color,
                            barWidth: 2,
                            dotData: const FlDotData(show: false),
                            belowBarData: BarAreaData(
                              show: true,
                              color: color.withValues(alpha: 0.15),
                            ),
                          ),
                        ],
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: Text(note, style: const TextStyle(color: Colors.grey, fontSize: 10)),
            ),
          ],
        ),
      ),
    );
  }

  // KHUNG ĐIỀU KHIỂN CÒI & CÁC HÀNH ĐỘNG
  Widget _buildQuickControlPanel(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF181C24),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white10),
      ),
      child: Column(
        children: [
          Row(
            children: [
              const Text('Chế độ AI: ', style: TextStyle(color: Colors.grey, fontSize: 12)),
              const SizedBox(width: 8),
              Expanded(
                child: Obx(() {
                  final mode = controller.selectedAiMode.value;
                  return SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    physics: const BouncingScrollPhysics(),
                    child: Row(
                      children: [
                        _buildControlButton(
                          Icons.shield_outlined,
                          'Nhạy cao',
                          mode == AiSensitivityMode.high,
                          Colors.blueAccent,
                          () {
                            controller.setAiMode(AiSensitivityMode.high);
                            Get.snackbar(
                              'Chế độ AI',
                              'Đã chuyển sang chế độ AI Nhạy cao!',
                              backgroundColor: Colors.blueAccent,
                              colorText: Colors.white,
                            );
                          },
                        ),
                        const SizedBox(width: 6),
                        _buildControlButton(
                          Icons.home_outlined,
                          'Tiêu chuẩn',
                          mode == AiSensitivityMode.standard,
                          Colors.greenAccent,
                          () {
                            controller.setAiMode(AiSensitivityMode.standard);
                            Get.snackbar(
                              'Chế độ AI',
                              'Đã chuyển sang chế độ Tiêu chuẩn!',
                              backgroundColor: Colors.greenAccent,
                              colorText: Colors.black,
                            );
                          },
                        ),
                        const SizedBox(width: 6),
                        _buildControlButton(
                          Icons.soup_kitchen_outlined,
                          'Nấu ăn',
                          mode == AiSensitivityMode.cooking,
                          Colors.amber,
                          () {
                            controller.setAiMode(AiSensitivityMode.cooking);
                            Get.snackbar(
                              'Chế độ AI',
                              'Đã chuyển sang chế độ Nấu ăn (Giảm nhạy khói/gas)!',
                              backgroundColor: Colors.amber,
                              colorText: Colors.black,
                            );
                          },
                        ),
                      ],
                    ),
                  );
                }),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Divider(color: Colors.white12, height: 1),
          const SizedBox(height: 12),
          Row(
            children: [
              const Text('Hành động: ', style: TextStyle(color: Colors.grey, fontSize: 12)),
              const SizedBox(width: 8),
              Expanded(
                child: Obx(() {
                  final alarmOn = controller.isAlarmPlaying.value;
                  final camOn = controller.isCameraRunning.value;
                  return SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    physics: const BouncingScrollPhysics(),
                    child: Row(
                      children: [
                        _buildControlButton(
                          camOn ? Icons.refresh : Icons.videocam_outlined,
                          camOn ? 'Làm mới Cam' : 'Bật Camera',
                          camOn,
                          Colors.lightBlueAccent,
                          () {
                            controller.toggleOrRefreshCamera();
                            Get.snackbar(
                              'ESP32-CAM',
                              'Đang làm mới luồng video từ ${controller.cameraUrl}',
                              backgroundColor: Colors.blueGrey,
                              colorText: Colors.white,
                            );
                          },
                        ),
                        const SizedBox(width: 6),
                        _buildControlButton(
                          Icons.volume_up_outlined,
                          'Test Còi',
                          alarmOn,
                          Colors.orangeAccent,
                          () async {
                            await controller.testAlarm();
                            Get.snackbar(
                              'Còi báo động',
                              'Đang phát âm thanh & rung cảnh báo thử nghiệm!',
                              backgroundColor: Colors.orangeAccent,
                              colorText: Colors.black,
                            );
                          },
                        ),
                        const SizedBox(width: 6),
                        _buildControlButton(
                          Icons.notifications_off_outlined,
                          'Tắt Còi',
                          alarmOn,
                          Colors.redAccent,
                          () async {
                            await controller.stopAlarm();
                            Get.snackbar(
                              'Còi báo động',
                              'Đã tắt còi và rung báo động!',
                              backgroundColor: Colors.redAccent,
                              colorText: Colors.white,
                            );
                          },
                        ),
                        const SizedBox(width: 6),
                        _buildControlButton(
                          Icons.lan_outlined,
                          'Đổi IP',
                          false,
                          Colors.purpleAccent,
                          () => _showServerConfigDialog(context),
                        ),
                      ],
                    ),
                  );
                }),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildControlButton(
    IconData icon,
    String label,
    bool isActive,
    Color activeColor,
    VoidCallback onTap,
  ) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: isActive ? activeColor.withValues(alpha: 0.15) : const Color(0xFF232936),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: isActive ? activeColor : Colors.white10),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: isActive ? activeColor : Colors.white70),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                color: isActive ? activeColor : Colors.white70,
                fontSize: 12,
                fontWeight: isActive ? FontWeight.bold : FontWeight.normal,
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showServerConfigDialog(BuildContext context) {
    final textController = TextEditingController(text: controller.serverHost.value);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF181C24),
        title: const Text(
          'Cấu hình IP Backend / Camera',
          style: TextStyle(color: Colors.white, fontSize: 16),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              '• Máy ảo Emulator: 10.0.2.2\n• Máy thật cùng WiFi: IP máy tính (vd: 192.168.1.100)',
              style: TextStyle(color: Colors.grey, fontSize: 12),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: textController,
              style: const TextStyle(color: Colors.white),
              decoration: InputDecoration(
                hintText: '10.0.2.2 hoặc 192.168.1.100',
                hintStyle: const TextStyle(color: Colors.grey),
                filled: true,
                fillColor: const Color(0xFF11141A),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              textController.text = AppConstants.emulatorHost;
            },
            child: const Text('Emulator (10.0.2.2)'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Hủy', style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(ctx);
              await controller.updateServerHost(textController.text);
              Get.snackbar(
                'Đã cập nhật Server',
                'Đang kết nối tới ${controller.serverHost.value}',
                backgroundColor: Colors.blueAccent,
                colorText: Colors.white,
              );
            },
            child: const Text('Áp dụng'),
          ),
        ],
      ),
    );
  }

  // ── MODAL POPUP CHI TIẾT XU HƯỚNG TÍNH TOÁN ĐỘNG THEO TỪNG CẢM BIẾN ──
  void _showSensorTrendModal(
    BuildContext context,
    String sensorTitle,
    double currentValue,
    String unit,
    Color themeColor,
    double thresholdValue,
    List<FlSpot> chartSpots,
  ) {
    final List<FlSpot> spots = chartSpots.isNotEmpty
        ? chartSpots
        : [
            FlSpot(0, currentValue > 0 ? currentValue * 0.8 : 10),
            FlSpot(10, currentValue > 0 ? currentValue * 0.85 : 12),
            FlSpot(20, currentValue > 0 ? currentValue * 0.9 : 14),
            FlSpot(30, currentValue > 0 ? currentValue * 0.92 : 16),
            FlSpot(40, currentValue > 0 ? currentValue * 0.95 : 18),
            FlSpot(50, currentValue > 0 ? currentValue * 0.98 : 19),
            FlSpot(60, currentValue > 0 ? currentValue : 20),
          ];

    final double minValue = spots.map((s) => s.y).reduce((a, b) => a < b ? a : b);
    final double avgValue = spots.map((s) => s.y).reduce((a, b) => a + b) / spots.length;

    final double dx = spots.last.x - spots.first.x;
    final double speed = spots.length > 1 ? (spots.last.y - spots.first.y) / (dx == 0 ? 1 : dx) : 0.0;

    final String trendText = speed > 0.05
        ? '↗ Tăng'
        : speed < -0.05
            ? '↘ Giảm'
            : '→ Ổn định';

    final double lastX = spots.last.x;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        height: MediaQuery.of(context).size.height * 0.78,
        padding: const EdgeInsets.all(20),
        decoration: const BoxDecoration(
          color: Color(0xFF181C24),
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header Modal
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Row(
                    children: [
                      Icon(Icons.circle, color: themeColor, size: 12),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          'CHI TIẾT XU HƯỚNG: $sensorTitle',
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                InkWell(
                  onTap: () => Navigator.pop(context),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.redAccent.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Text(
                      '✕ Đóng lại',
                      style: TextStyle(
                        color: Colors.redAccent,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // Thông tin cửa sổ FIFO
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Cửa sổ FIFO: ${spots.length}/${DashboardController.maxDataPoints} mẫu gần nhất',
                  style: const TextStyle(color: Colors.grey, fontSize: 11),
                ),
                Text(
                  'Ngưỡng cảnh báo: ${thresholdValue.toStringAsFixed(0)} $unit',
                  style: const TextStyle(color: Colors.amber, fontSize: 11),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // Khung Đồ Thị Biểu Đồ
            Expanded(
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.only(top: 20, right: 16, bottom: 8, left: 6),
                decoration: BoxDecoration(
                  color: const Color(0xFF11141A),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Colors.white12),
                ),
                child: LineChart(
                  LineChartData(
                    gridData: FlGridData(
                      show: true,
                      drawVerticalLine: false,
                      getDrawingHorizontalLine: (val) => const FlLine(color: Colors.white10, strokeWidth: 1),
                    ),
                    extraLinesData: ExtraLinesData(
                      horizontalLines: [
                        HorizontalLine(
                          y: thresholdValue,
                          color: Colors.redAccent,
                          strokeWidth: 1.5,
                          dashArray: [5, 5],
                          label: HorizontalLineLabel(
                            show: true,
                            alignment: Alignment.topRight,
                            style: const TextStyle(color: Colors.redAccent, fontSize: 10),
                            labelResolver: (line) => '(Ngưỡng cảnh báo)',
                          ),
                        ),
                      ],
                    ),
                    titlesData: FlTitlesData(
                      leftTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          reservedSize: 48,
                          getTitlesWidget: (value, meta) => Text(
                            '${value.toInt()} $unit',
                            style: const TextStyle(color: Colors.grey, fontSize: 9),
                          ),
                        ),
                      ),
                      bottomTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          getTitlesWidget: (value, meta) {
                            final int offset = (lastX - value).round();
                            if (offset == 0) {
                              return const Text('Hiện tại', style: TextStyle(color: Colors.grey, fontSize: 9));
                            }
                            if (offset > 0 && offset % 10 == 0) {
                              return Text('-$offset', style: const TextStyle(color: Colors.grey, fontSize: 9));
                            }
                            return const SizedBox.shrink();
                          },
                        ),
                      ),
                      topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                      rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                    ),
                    borderData: FlBorderData(show: false),
                    lineBarsData: [
                      LineChartBarData(
                        spots: spots,
                        isCurved: true,
                        color: themeColor,
                        barWidth: 3,
                        dotData: const FlDotData(show: true),
                        belowBarData: BarAreaData(
                          show: true,
                          color: themeColor.withValues(alpha: 0.15),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Thẻ Thông Số Thống Kê
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFF232936),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Thấp nhất (Min)', style: TextStyle(color: Colors.grey, fontSize: 11)),
                        const SizedBox(height: 4),
                        Text(
                          '${minValue.toStringAsFixed(1)} $unit',
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15),
                        ),
                      ],
                    ),
                  ),
                  Container(width: 1, height: 30, color: Colors.white10),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(left: 12.0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Trung bình (Avg)', style: TextStyle(color: Colors.grey, fontSize: 11)),
                          const SizedBox(height: 4),
                          Text(
                            '${avgValue.toStringAsFixed(1)} $unit',
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF2C2),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Xu hướng',
                          style: TextStyle(color: Colors.black87, fontSize: 9, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          trendText,
                          style: const TextStyle(color: Colors.black, fontWeight: FontWeight.bold, fontSize: 13),
                        ),
                        Text(
                          '(${speed >= 0 ? '+' : ''}${speed.toStringAsFixed(2)} $unit/mẫu)',
                          style: const TextStyle(color: Colors.black54, fontSize: 9),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
