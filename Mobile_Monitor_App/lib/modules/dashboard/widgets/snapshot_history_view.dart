import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_theme.dart';
import '../controllers/dashboard_controller.dart';
import 'enterprise_controls.dart';

/// Trang Lịch sử Snapshot độc lập trên Sidebar (tối đa 50 ảnh, lọc theo cấp T1–T4)
class SnapshotHistoryView extends StatefulWidget {
  final DashboardController controller;
  final String? initialSnapshotId;

  const SnapshotHistoryView({
    super.key,
    required this.controller,
    this.initialSnapshotId,
  });

  @override
  State<SnapshotHistoryView> createState() => _SnapshotHistoryViewState();
}

class _SnapshotHistoryViewState extends State<SnapshotHistoryView> {
  final ScrollController _timelineScroll = ScrollController();
  String? _selectedId;
  int? _filterLevel; // null = Tất cả

  @override
  void initState() {
    super.initState();
    _selectedId = widget.initialSnapshotId;
  }

  @override
  void dispose() {
    _timelineScroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final p = context.palette;
      final reduced = widget.controller.reducedMotion.value ||
          MediaQuery.disableAnimationsOf(context);
      final allItems = widget.controller.snapshotHistory.toList();
      final items = _filterLevel == null
          ? allItems
          : allItems.where((e) => e.level == _filterLevel).toList();

      SnapshotItem? current;
      if (items.isNotEmpty) {
        if (_selectedId != null) {
          final match = items.where((e) => e.id == _selectedId);
          current = match.isNotEmpty ? match.first : items.first;
        } else {
          current = items.first;
        }
      }
      final tier = current != null ? RiskTierInfo.fromLevel(current.level) : null;

      return LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth >= 900;

          final headerBar = Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _FilterTab(
                      label: 'Tất cả (${allItems.length})',
                      selected: _filterLevel == null,
                      color: p.accent,
                      reducedMotion: reduced,
                      onTap: () => setState(() => _filterLevel = null),
                    ),
                    for (final lvl in [1, 2, 3, 4])
                      _FilterTab(
                        label: RiskTierInfo.fromLevel(lvl).code,
                        selected: _filterLevel == lvl,
                        color: RiskTierInfo.fromLevel(lvl).accentColor,
                        reducedMotion: reduced,
                        onTap: () => setState(() => _filterLevel = lvl),
                      ),
                  ],
                ),
              ),
              Text(
                'Tối đa ${DashboardController.maxEventHistory} mốc · UTC+7',
                style: AppTextStyles.subtitle(
                  fontSize: 11,
                  color: p.textMuted,
                  tabularFigures: true,
                ),
              ),
            ],
          );

          final viewerCard = _buildViewerCard(context, current, tier, reduced);
          final timelineCard = _buildTimelineCard(
            context,
            items: items,
            selectedId: current?.id,
            reducedMotion: reduced,
            fillHeight: isWide,
          );

          if (isWide) {
            return Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  headerBar,
                  const SizedBox(height: 14),
                  Expanded(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(flex: 64, child: viewerCard),
                        const SizedBox(width: 16),
                        Expanded(flex: 36, child: timelineCard),
                      ],
                    ),
                  ),
                ],
              ),
            );
          }

          return SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                headerBar,
                const SizedBox(height: 14),
                viewerCard,
                const SizedBox(height: 14),
                SizedBox(height: 360, child: timelineCard),
              ],
            ),
          );
        },
      );
    });
  }

  Widget _buildViewerCard(
    BuildContext context,
    SnapshotItem? current,
    RiskTierInfo? tier,
    bool reduced,
  ) {
    final p = context.palette;

    return ExecutiveCard(
      padding: const EdgeInsets.all(16),
      glowColor: tier != null && tier.level >= 2 ? tier.accentColor : null,
      reducedMotion: reduced,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                'Khung hình hiện trường',
                style: AppTextStyles.cardTitle(color: p.textPrimary),
              ),
              const Spacer(),
              if (current != null && tier != null)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: tier.bgFor(p),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: tier.borderFor(p)),
                  ),
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text:
                              DashboardController.formatHms(current.timestamp),
                          style: AppTextStyles.mono(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                            color: tier.textFor(p),
                          ),
                        ),
                        TextSpan(
                          text: ' · ${tier.badgeLabel}',
                          style: AppTextStyles.sans(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                            color: tier.textFor(p),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          AspectRatio(
            aspectRatio: 16 / 9,
            child: Container(
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: p.pageBg,
                borderRadius: BorderRadius.circular(AppRadius.md),
                border: Border.all(color: p.border),
              ),
              child: _buildImageContent(context, current),
            ),
          ),
          const SizedBox(height: 12),
          if (current != null && tier != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: p.subtleSurface,
                borderRadius: BorderRadius.circular(AppRadius.md),
                border: Border.all(color: p.border),
              ),
              child: Row(
                children: [
                  Icon(tier.icon, size: 17, color: tier.accentColor),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          current.note.isNotEmpty
                              ? current.note
                              : tier.bannerTitle,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.sans(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: p.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(
                                text: 'Nguồn: ${current.source} · Thời gian: ',
                                style: AppTextStyles.subtitle(
                                  fontSize: 10.5,
                                  color: p.textSecondary,
                                ),
                              ),
                              TextSpan(
                                text: DashboardController.formatHms(
                                    current.timestamp),
                                style: AppTextStyles.mono(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w500,
                                  color: p.textPrimary,
                                ),
                              ),
                              TextSpan(
                                text: ' UTC+7',
                                style: AppTextStyles.subtitle(
                                  fontSize: 10.5,
                                  color: p.textSecondary,
                                ),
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
        ],
      ),
    );
  }

  Widget _buildTimelineCard(
    BuildContext context, {
    required List<SnapshotItem> items,
    required String? selectedId,
    required bool reducedMotion,
    required bool fillHeight,
  }) {
    final p = context.palette;

    return ExecutiveCard(
      padding: const EdgeInsets.all(16),
      reducedMotion: reducedMotion,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                'Mốc thời gian',
                style: AppTextStyles.cardTitle(color: p.textPrimary),
              ),
              const Spacer(),
              Text(
                '${items.length} ảnh',
                style: AppTextStyles.numeric(
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  color: p.textSecondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Divider(height: 1, color: p.divider),
          const SizedBox(height: 10),
          Expanded(
            child: items.isEmpty
                ? Center(
                    child: Text(
                      'Chưa có ảnh snapshot phù hợp bộ lọc.',
                      style: AppTextStyles.sans(
                        fontSize: 12,
                        color: p.textSecondary,
                      ),
                    ),
                  )
                : Scrollbar(
                    controller: _timelineScroll,
                    thumbVisibility: true,
                    thickness: 4,
                    radius: const Radius.circular(6),
                    child: ListView.separated(
                      controller: _timelineScroll,
                      padding: const EdgeInsets.only(right: 6),
                      itemCount: items.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (_, idx) {
                        final item = items[idx];
                        final selected = item.id == selectedId;
                        final tier = RiskTierInfo.fromLevel(item.level);
                        return _TimelineItemTile(
                          item: item,
                          tier: tier,
                          selected: selected,
                          reducedMotion: reducedMotion,
                          onTap: () => setState(() => _selectedId = item.id),
                        );
                      },
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildImageContent(BuildContext context, SnapshotItem? item) {
    final p = context.palette;
    if (item != null &&
        item.snapshotBytes != null &&
        item.snapshotBytes!.isNotEmpty) {
      return Image.memory(
        item.snapshotBytes!,
        fit: BoxFit.contain,
        gaplessPlayback: true,
      );
    }

    final resolvedUrl = AppConstants.resolveSnapshotUrl(item?.snapshotUrl);
    if (resolvedUrl != null && resolvedUrl.isNotEmpty) {
      return Image.network(
        resolvedUrl,
        fit: BoxFit.contain,
        gaplessPlayback: true,
        loadingBuilder: (_, child, progress) {
          if (progress == null) return child;
          return Center(
            child: SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(
                strokeWidth: 2.2,
                color: p.accent,
              ),
            ),
          );
        },
        errorBuilder: (_, __, ___) => _emptyStage(context),
      );
    }

    return _emptyStage(context);
  }

  Widget _emptyStage(BuildContext context) {
    final p = context.palette;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.image_not_supported_outlined,
              size: 32,
              color: p.textMuted,
            ),
            const SizedBox(height: 10),
            Text(
              'Chưa có ảnh snapshot cho mốc này',
              style: AppTextStyles.sans(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: p.textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Ảnh chỉ được chụp tự động từ AI Server khi trạng thái đạt T1–T4.',
              textAlign: TextAlign.center,
              style: AppTextStyles.sans(
                fontSize: 11.5,
                color: p.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FilterTab extends StatelessWidget {
  final String label;
  final bool selected;
  final Color color;
  final bool reducedMotion;
  final VoidCallback onTap;

  const _FilterTab({
    required this.label,
    required this.selected,
    required this.color,
    required this.reducedMotion,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return SegmentedChannelTab(
      label: label,
      color: color,
      selected: selected,
      reducedMotion: reducedMotion,
      onTap: onTap,
    );
  }
}

class _TimelineItemTile extends StatefulWidget {
  final SnapshotItem item;
  final RiskTierInfo tier;
  final bool selected;
  final bool reducedMotion;
  final VoidCallback onTap;

  const _TimelineItemTile({
    required this.item,
    required this.tier,
    required this.selected,
    required this.reducedMotion,
    required this.onTap,
  });

  @override
  State<_TimelineItemTile> createState() => _TimelineItemTileState();
}

class _TimelineItemTileState extends State<_TimelineItemTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final tier = widget.tier;
    final selected = widget.selected;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: widget.reducedMotion
              ? Duration.zero
              : const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
          decoration: BoxDecoration(
            color: selected
                ? tier.subtleTintFor(p)
                : (_hovered ? p.hoverSurface : p.subtleSurface),
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(
              color: selected
                  ? tier.accentColor
                  : (_hovered ? p.borderHover : p.border),
              width: selected ? 1.25 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    DashboardController.formatHms(widget.item.timestamp),
                    style: AppTextStyles.mono(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: p.textPrimary,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: tier.bgFor(p),
                      borderRadius: BorderRadius.circular(5),
                      border: Border.all(color: tier.borderFor(p)),
                    ),
                    child: Text(
                      tier.code,
                      style: AppTextStyles.mono(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w600,
                        color: tier.textFor(p),
                      ),
                    ),
                  ),
                  const Spacer(),
                  Icon(
                    widget.item.hasImage
                        ? Icons.image_outlined
                        : Icons.image_not_supported_outlined,
                    size: 13.5,
                    color: widget.item.hasImage ? tier.accentColor : p.textMuted,
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                widget.item.note.isNotEmpty
                    ? widget.item.note
                    : widget.item.source,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.sans(
                  fontSize: 11.5,
                  color: p.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
