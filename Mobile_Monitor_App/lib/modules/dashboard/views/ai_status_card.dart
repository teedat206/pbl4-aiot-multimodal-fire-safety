import 'package:flutter/material.dart';

class AiRiskLevel {
  final int classId;
  final String title;
  final String subtitle;
  final String actionGuide;
  final Color primaryColor;
  final Color secondaryColor;
  final IconData icon;

  const AiRiskLevel({
    required this.classId,
    required this.title,
    required this.subtitle,
    required this.actionGuide,
    required this.primaryColor,
    required this.secondaryColor,
    required this.icon,
  });

  static AiRiskLevel fromClass(int id) {
    switch (id) {
      case 0:
        return const AiRiskLevel(
          classId: 0,
          title: 'NORMAL',
          subtitle: 'Môi trường an toàn tuyệt đối',
          actionGuide: 'Các chỉ số khí và nhiệt độ ở ngưỡng ổn định.',
          primaryColor: Color(0xFF00E676), // Xanh lá sáng
          secondaryColor: Color(0xFF1B5E20),
          icon: Icons.shield_rounded,
        );
      case 1:
        return const AiRiskLevel(
          classId: 1,
          title: 'LOW RISK',
          subtitle: 'Khí gas hoặc nhiệt độ chớm tăng',
          actionGuide: 'Nên kiểm tra khu vực bếp hoặc thiết bị nhiệt gần đó.',
          primaryColor: Color(0xFFFFEB3B), // Vàng chanh
          secondaryColor: Color(0xFFF57F17),
          icon: Icons.info_outline_rounded,
        );
      case 2:
        return const AiRiskLevel(
          classId: 2,
          title: 'MODERATE RISK',
          subtitle: 'Cảnh báo: Khói và nồng độ khí CO tăng nhanh',
          actionGuide: 'Kiểm tra nguồn nhiệt ngay, mở cửa thông thoáng.',
          primaryColor: Color(0xFFFF9800), // Cam
          secondaryColor: Color(0xFFE65100),
          icon: Icons.warning_amber_rounded,
        );
      case 3:
        return const AiRiskLevel(
          classId: 3,
          title: 'HIGH DANGER',
          subtitle: 'Nguy hiểm cao: Nghi vấn bốc cháy hoặc rò rỉ khí gas lớn',
          actionGuide: 'Chuẩn bị bình chữa cháy, ngắt cầu dao điện tổng!',
          primaryColor: Color(0xFFFF5722), // Cam đỏ đậm
          secondaryColor: Color(0xFFBF360C),
          icon: Icons.local_fire_department_rounded,
        );
      case 4:
      default:
        return const AiRiskLevel(
          classId: 4,
          title: 'CRITICAL HAZARD',
          subtitle: 'BÁO ĐỘNG ĐỎ: ĐÃ BÙNG PHÁT HỎA HOẠN!',
          actionGuide: 'SƠ TÁN NGAY LẬP TỨC VÀ GỌI 114 CỨU HỎA!',
          primaryColor: Color(0xFFFF1744), // Đỏ rực
          secondaryColor: Color(0xFF880E4F),
          icon: Icons.emergency_rounded,
        );
    }
  }
}

class AiStatusCard extends StatefulWidget {
  final int aiClass;

  const AiStatusCard({
    super.key,
    required this.aiClass,
  });

  @override
  State<AiStatusCard> createState() => _AiStatusCardState();
}

class _AiStatusCardState extends State<AiStatusCard>
    with SingleTickerProviderStateMixin {
  late AnimationController _pulseController;
  late Animation<double> _scaleAnimation;
  late Animation<double> _glowAnimation;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat(reverse: true);

    _scaleAnimation = Tween<double>(begin: 1.0, end: 1.05).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );

    _glowAnimation = Tween<double>(begin: 4.0, end: 16.0).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final risk = AiRiskLevel.fromClass(widget.aiClass);
    final isHighHazard = widget.aiClass >= 3;

    return AnimatedBuilder(
      animation: _pulseController,
      builder: (context, child) {
        final glowBlur = isHighHazard ? _glowAnimation.value : 6.0;
        final iconScale = isHighHazard ? _scaleAnimation.value : 1.0;

        return AnimatedContainer(
          duration: const Duration(milliseconds: 600),
          curve: Curves.easeInOutCubic,
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: const Color(0xFF1E1E1E),
            borderRadius: BorderRadius.circular(16),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                risk.primaryColor.withValues(alpha: 0.18),
                const Color(0xFF161616),
              ],
            ),
            border: Border.all(
              color: risk.primaryColor.withValues(alpha: isHighHazard ? 0.9 : 0.6),
              width: isHighHazard ? 2.0 : 1.5,
            ),
            boxShadow: [
              BoxShadow(
                color: risk.primaryColor.withValues(
                  alpha: isHighHazard ? 0.45 : 0.2,
                ),
                blurRadius: glowBlur,
                spreadRadius: isHighHazard ? 1.5 : 0.5,
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Hàng trên: Icon nhấp nháy, Tiêu đề Class, Badge cấp độ
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Transform.scale(
                    scale: iconScale,
                    child: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: risk.primaryColor.withValues(alpha: 0.15),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: risk.primaryColor.withValues(alpha: 0.5),
                          width: 1.2,
                        ),
                      ),
                      child: Icon(
                        risk.icon,
                        color: risk.primaryColor,
                        size: 26,
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        AnimatedDefaultTextStyle(
                          duration: const Duration(milliseconds: 400),
                          style: TextStyle(
                            color: risk.primaryColor,
                            fontSize: 20,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 1.2,
                          ),
                          child: Text(risk.title),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'AI Evaluation Class ${risk.classId}',
                          style: TextStyle(
                            color: Colors.grey.shade400,
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                  // Badge hiển thị mức độ (1-5 thanh mini)
                  _buildHazardLevelIndicator(risk.classId, risk.primaryColor),
                ],
              ),
              const SizedBox(height: 14),

              // Dòng trạng thái mô tả
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 400),
                child: Text(
                  risk.subtitle,
                  key: ValueKey<String>(risk.subtitle),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(height: 6),

              // Dòng chỉ dẫn hành động (Action guide)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.black38,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.tips_and_updates_outlined,
                      color: risk.primaryColor,
                      size: 16,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        risk.actionGuide,
                        style: TextStyle(
                          color: Colors.grey.shade300,
                          fontSize: 12,
                          height: 1.3,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  // Widget hiển thị 5 vạch tín hiệu cấp độ nguy hiểm
  Widget _buildHazardLevelIndicator(int currentLevel, Color activeColor) {
    return Row(
      children: List.generate(5, (index) {
        final isActive = index <= currentLevel;
        return Container(
          margin: const EdgeInsets.symmetric(horizontal: 2),
          width: 6,
          height: 18,
          decoration: BoxDecoration(
            color: isActive ? activeColor : Colors.grey.withValues(alpha: 0.25),
            borderRadius: BorderRadius.circular(3),
            boxShadow: isActive && currentLevel >= 3
                ? [
                    BoxShadow(
                      color: activeColor.withValues(alpha: 0.6),
                      blurRadius: 4,
                    )
                  ]
                : null,
          ),
        );
      }),
    );
  }
}
