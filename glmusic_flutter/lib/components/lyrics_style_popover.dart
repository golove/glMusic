import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/app_theme.dart';
import '../providers/lyrics_style_provider.dart';
import '../providers/player_provider.dart';
import '../providers/theme_provider.dart';
import 'shared_ui.dart';
import '../l10n/app_strings.dart';
import '../providers/language_provider.dart';

/// Popover panel matching glMusic LyricsStyleSettingsPopover.
class LyricsStylePopover extends StatelessWidget {
  const LyricsStylePopover({super.key});

  @override
  Widget build(BuildContext context) {
    context.watch<LanguageProvider>();
    final style = context.watch<LyricsStyleProvider>();
    final accent = context.select<ThemeProvider, Color>((t) => t.primaryColor);
    final isWordSynced = context.select<PlayerProvider, bool>(
      (p) => p.lyrics.any((line) => line.isWordSynced),
    );
    final player = context.read<PlayerProvider>();

    return GlassSurface(
      borderRadius: 18,
      blurSigma: 32,
      tintColor: AppColors.surfaceElevated.withValues(alpha: 0.94),
      padding: const EdgeInsets.all(16),
      child: SizedBox(
        width: 274,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.text_fields_rounded, size: 17, color: accent),
                const SizedBox(width: 8),
                Text(
                  S.lyricsStyle,
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Divider(color: AppColors.borderSubtle, height: 1),
            const SizedBox(height: 12),

            // 1. Alignment
            Text(
              S.textAlignment,
              style: TextStyle(
                color: AppColors.textMuted,
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            _SegmentedRow<LyricsAlignment>(
              values: LyricsAlignment.values,
              selected: style.alignment,
              accent: accent,
              labelBuilder: (v) => v.label,
              iconBuilder: (v) => v == LyricsAlignment.leading
                  ? Icons.format_align_left_rounded
                  : Icons.format_align_center_rounded,
              onSelect: style.setAlignment,
            ),

            const SizedBox(height: 12),

            // 2. Font Size
            Text(
              S.fontSize,
              style: TextStyle(
                color: AppColors.textMuted,
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            _SegmentedRow<LyricsFontSize>(
              values: LyricsFontSize.values,
              selected: style.fontSize,
              accent: accent,
              labelBuilder: (v) => v.label,
              onSelect: style.setFontSize,
            ),

            const SizedBox(height: 12),

            // 3. Animation Mode
            Text(
              S.animationMode,
              style: TextStyle(
                color: AppColors.textMuted,
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            _SegmentedRow<LyricsAnimationMode>(
              values: LyricsAnimationMode.values,
              selected: style.animationMode,
              accent: accent,
              labelBuilder: (v) => v.label,
              iconBuilder: (v) => v == LyricsAnimationMode.karaoke
                  ? Icons.auto_awesome_rounded
                  : Icons.light_mode_rounded,
              onSelect: style.setAnimationMode,
            ),
            if (style.animationMode == LyricsAnimationMode.karaoke) ...[
              const SizedBox(height: 6),
              Row(
                children: [
                  Icon(
                    isWordSynced
                        ? Icons.check_circle_rounded
                        : Icons.info_outline_rounded,
                    size: 12,
                    color: isWordSynced ? accent : AppColors.textMuted,
                  ),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      isWordSynced
                          ? S.karaokeTimelineMatched
                          : S.standardLyricsRendering,
                      style: TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 10.5,
                      ),
                    ),
                  ),
                ],
              ),
            ],

            const SizedBox(height: 12),
            Divider(color: AppColors.borderSubtle, height: 1),
            const SizedBox(height: 12),

            // 4. Timing Offset
            Row(
              children: [
                Text(
                  S.timingOffset,
                  style: TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const Spacer(),
                if (style.lyricOffsetMs != 0)
                  GestureDetector(
                    onTap: () {
                      style.setOffsetMs(0);
                      player.updateLyricOffsetMs(0);
                    },
                    child: MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: Text(
                        S.reset,
                        style: TextStyle(
                          color: accent,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(9),
              ),
              child: Row(
                children: [
                  _StepButton(
                    icon: Icons.remove_rounded,
                    tooltip: S.advance50ms,
                    onTap: () {
                      style.adjustOffsetMs(-50);
                      player.updateLyricOffsetMs(style.lyricOffsetMs);
                    },
                  ),
                  Expanded(
                    child: Text(
                      _formatOffset(style.lyricOffsetMs),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: style.lyricOffsetMs == 0
                            ? AppColors.textSecondary
                            : accent,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                  _StepButton(
                    icon: Icons.add_rounded,
                    tooltip: S.delay50ms,
                    onTap: () {
                      style.adjustOffsetMs(50);
                      player.updateLyricOffsetMs(style.lyricOffsetMs);
                    },
                  ),
                ],
              ),
            ),

            const SizedBox(height: 12),
            Divider(color: AppColors.borderSubtle, height: 1),
            const SizedBox(height: 8),

            // 5. Switches
            _ToggleTile(
              title: S.depthBlur,
              subtitle: S.depthBlurHint,
              value: style.isDepthBlurEnabled,
              accent: accent,
              onChanged: style.setDepthBlurEnabled,
            ),
            _ToggleTile(
              title: S.showTranslation,
              subtitle: S.showTranslationHint,
              value: style.showTranslation,
              accent: accent,
              onChanged: style.setShowTranslation,
            ),
            _ToggleTile(
              title: S.fluidBackground,
              subtitle: S.fluidBackgroundHint,
              value: style.isFluidMotionEnabled,
              accent: accent,
              onChanged: style.setFluidMotionEnabled,
            ),
          ],
        ),
      ),
    );
  }

  String _formatOffset(double offsetMs) {
    if (offsetMs.abs() < 1) return S.timingExact;
    if (offsetMs > 0) return S.timingDelayed(offsetMs.round());
    return S.timingAdvanced(offsetMs.round());
  }
}

class _SegmentedRow<T> extends StatelessWidget {
  final List<T> values;
  final T selected;
  final Color accent;
  final String Function(T) labelBuilder;
  final IconData Function(T)? iconBuilder;
  final ValueChanged<T> onSelect;

  const _SegmentedRow({
    required this.values,
    required this.selected,
    required this.accent,
    required this.labelBuilder,
    this.iconBuilder,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    context.watch<LanguageProvider>();
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: values.map((v) {
          final isSel = v == selected;
          return Expanded(
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                onTap: () => onSelect(v),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  decoration: BoxDecoration(
                    color: isSel
                        ? accent.withValues(alpha: 0.9)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(7),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (iconBuilder != null) ...[
                        Icon(
                          iconBuilder!(v),
                          size: 13,
                          color: isSel ? Colors.white : AppColors.textMuted,
                        ),
                        const SizedBox(width: 4),
                      ],
                      Flexible(
                        child: Text(
                        labelBuilder(v),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: isSel ? Colors.white : AppColors.textSecondary,
                          fontSize: 11.5,
                          fontWeight: isSel ? FontWeight.w600 : FontWeight.w400,
                        ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

class _StepButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  const _StepButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    context.watch<LanguageProvider>();
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: Container(
          width: 28,
          height: 26,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Icon(icon, size: 15, color: AppColors.textPrimary),
        ),
      ),
    );
  }
}

class _ToggleTile extends StatelessWidget {
  final String title;
  final String subtitle;
  final bool value;
  final Color accent;
  final ValueChanged<bool> onChanged;

  const _ToggleTile({
    required this.title,
    required this.subtitle,
    required this.value,
    required this.accent,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    context.watch<LanguageProvider>();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                Text(
                  subtitle,
                  style: TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 10,
                  ),
                ),
              ],
            ),
          ),
          Transform.scale(
            scale: 0.78,
            child: Switch(
              value: value,
              activeThumbColor: Colors.white,
              activeTrackColor: accent,
              onChanged: onChanged,
            ),
          ),
        ],
      ),
    );
  }
}
