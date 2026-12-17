import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';

class AiStatusCard extends StatelessWidget {
  final RxInt aiClass;

  const AiStatusCard({super.key, required this.aiClass});

  Color _getStatusColor(int statusClass) {
    switch (statusClass) {
      case 0:
        return AppColors.class0Safe;
      case 1:
        return AppColors.class1Notice;
      case 2:
        return AppColors.class2Warning;
      case 3:
        return AppColors.class3Danger;
      case 4:
        return AppColors.class4Emergency;
      default:
        return AppColors.class0Safe;
    }
  }

  String _getStatusText(int statusClass) {
    switch (statusClass) {
      case 0:
        return 'NORMAL';
      case 1:
        return 'NOTICE';
      case 2:
        return 'WARNING';
      case 3:
        return 'DANGER';
      case 4:
        return 'EMERGENCY';
      default:
        return 'NORMAL';
    }
  }

  String _getStatusSubtext(int statusClass) {
    switch (statusClass) {
      case 0:
        return 'All sensors are operating in normal range.';
      case 1:
        return 'Slight anomaly detected. Monitoring closely.';
      case 2:
        return 'Elevated readings. Please check the area.';
      case 3:
        return 'High risk! Immediate inspection required.';
      case 4:
        return 'FIRE DETECTED! Evacuate immediately!';
      default:
        return 'System active and monitoring.';
    }
  }

  IconData _getStatusIcon(int statusClass) {
    switch (statusClass) {
      case 0:
        return Icons.check_circle_outline;
      case 1:
        return Icons.info_outline;
      case 2:
        return Icons.warning_amber_rounded;
      case 3:
        return Icons.error_outline;
      case 4:
        return Icons.local_fire_department;
      default:
        return Icons.check_circle_outline;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final currentClass = aiClass.value;
      final currentColor = _getStatusColor(currentClass);
      
      return AnimatedContainer(
        duration: const Duration(milliseconds: 500),
        curve: Curves.easeInOut,
        width: double.infinity,
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
            color: currentColor.withValues(alpha: 0.5),
            width: 2,
          ),
          boxShadow: [
            BoxShadow(
              color: currentColor.withValues(alpha: currentClass >= 3 ? 0.3 : 0.1),
              blurRadius: currentClass >= 3 ? 30 : 15,
              spreadRadius: currentClass >= 3 ? 5 : 2,
            ),
          ],
        ),
        child: Column(
          children: [
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 300),
              transitionBuilder: (Widget child, Animation<double> animation) {
                return ScaleTransition(scale: animation, child: child);
              },
              child: Icon(
                _getStatusIcon(currentClass),
                key: ValueKey<int>(currentClass),
                size: 64,
                color: currentColor,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              _getStatusText(currentClass),
              style: AppTypography.heading1.copyWith(
                color: currentColor,
                letterSpacing: 2,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              _getStatusSubtext(currentClass),
              textAlign: TextAlign.center,
              style: AppTypography.body.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
      );
    });
  }
}
