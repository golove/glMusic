import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/app_theme.dart';
import '../models/music.dart';
import '../providers/player_provider.dart';
import '../providers/theme_provider.dart';
import 'shared_ui.dart';
import '../l10n/app_strings.dart';
import '../providers/language_provider.dart';

/// Apple Music & glMusic style Audio Quality Badge with interactive audiophile spec popover.
class AudioQualityBadge extends StatefulWidget {
  final bool compact;

  const AudioQualityBadge({
    super.key,
    this.compact = false,
  });

  @override
  State<AudioQualityBadge> createState() => _AudioQualityBadgeState();
}

class _AudioQualityBadgeState extends State<AudioQualityBadge> {
  final LayerLink _layerLink = LayerLink();
  OverlayEntry? _overlayEntry;
  bool _hover = false;

  @override
  void dispose() {
    _removePopover();
    super.dispose();
  }

  void _togglePopover() {
    if (_overlayEntry != null) {
      _removePopover();
    } else {
      _showPopover();
    }
  }

  void _removePopover() {
    _overlayEntry?.remove();
    _overlayEntry = null;
  }

  void _showPopover() {
    final overlay = Overlay.of(context);
    _overlayEntry = OverlayEntry(
      builder: (ctx) => Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: _removePopover,
              child: const SizedBox.expand(),
            ),
          ),
          CompositedTransformFollower(
            link: _layerLink,
            targetAnchor: Alignment.topCenter,
            followerAnchor: Alignment.bottomCenter,
            offset: const Offset(0, -10),
            child: Material(
              color: Colors.transparent,
              child: _AudioQualityPopoverContent(
                onClose: _removePopover,
              ),
            ),
          ),
        ],
      ),
    );
    overlay.insert(_overlayEntry!);
  }

  @override
  Widget build(BuildContext context) {
    context.watch<LanguageProvider>();
    final quality =
        context.select<PlayerProvider, SoundQuality>((p) => p.soundQuality);
    final currentSpec = context
        .select<PlayerProvider, AudioQualitySpec?>((p) => p.currentAudioSpec);
    final spec = currentSpec ?? AudioQualitySpec.fromFallback(quality);

    final isTrial = spec.isTrial;
    final isHiRes = !isTrial && (spec.isHiRes || quality.isHiRes);
    final isLossless = !isTrial && (spec.isLossless || quality.isLossless);

    final label = isTrial
        ? S.trial30s
        : isHiRes
            ? 'Hi-Res'
            : isLossless
                ? S.lossless
                : (spec.bitrate >= 300000 ? '320K' : '128K');

    final Color textColor = isTrial
        ? const Color(0xFFFFB340)
        : isHiRes
            ? const Color(0xFFFFE085)
            : isLossless
                ? Colors.white
                : AppColors.textSecondary;

    final Color borderColor = isTrial
        ? const Color(0xFFFF9F0A).withValues(alpha: _hover ? 0.7 : 0.45)
        : isHiRes
            ? const Color(0xFFFFD66B).withValues(alpha: _hover ? 0.85 : 0.55)
            : isLossless
                ? Colors.white.withValues(alpha: _hover ? 0.5 : 0.28)
                : Colors.white.withValues(alpha: _hover ? 0.24 : 0.12);

    final Gradient? bgGradient = isHiRes
        ? LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              const Color(0xFFFFD159).withValues(alpha: 0.26),
              const Color(0xFFEB9926).withValues(alpha: 0.12),
            ],
          )
        : null;

    final Color bgColor = isTrial
        ? const Color(0xFFFF9F0A).withValues(alpha: 0.16)
        : isLossless
            ? Colors.white.withValues(alpha: 0.12)
            : Colors.white.withValues(alpha: 0.06);

    return CompositedTransformTarget(
      link: _layerLink,
      child: Tooltip(
        message: S.audioQualityTooltip,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hover = true),
          onExit: (_) => setState(() => _hover = false),
          child: GestureDetector(
            onTap: _togglePopover,
            child: AnimatedScale(
              scale: _hover ? 1.04 : 1.0,
              duration: const Duration(milliseconds: 140),
              child: Container(
                padding: EdgeInsets.symmetric(
                  horizontal: widget.compact ? 6.5 : 8.5,
                  vertical: widget.compact ? 2.5 : 4,
                ),
                decoration: BoxDecoration(
                  color: bgGradient == null ? bgColor : null,
                  gradient: bgGradient,
                  borderRadius: BorderRadius.circular(99),
                  border: Border.all(color: borderColor, width: 0.8),
                  boxShadow: isHiRes
                      ? [
                          BoxShadow(
                            color: const Color(0xFFFF9F0A)
                                .withValues(alpha: _hover ? 0.35 : 0.18),
                            blurRadius: _hover ? 8 : 4,
                          ),
                        ]
                      : null,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (isTrial) ...[
                      Icon(
                        Icons.access_time_filled_rounded,
                        size: widget.compact ? 9.5 : 11,
                        color: const Color(0xFFFFB340),
                      ),
                      const SizedBox(width: 3),
                    ] else if (isHiRes) ...[
                      Icon(
                        Icons.auto_awesome_rounded,
                        size: widget.compact ? 9.5 : 11,
                        color: const Color(0xFFFFDE7A),
                      ),
                      const SizedBox(width: 3),
                    ] else if (isLossless) ...[
                      Icon(
                        Icons.graphic_eq_rounded,
                        size: widget.compact ? 9.5 : 11,
                        color: Colors.white.withValues(alpha: 0.9),
                      ),
                      const SizedBox(width: 3),
                    ],
                    Text(
                      label,
                      style: TextStyle(
                        color: textColor,
                        fontSize: widget.compact ? 9.5 : 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.2,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AudioQualityPopoverContent extends StatelessWidget {
  final VoidCallback onClose;
  const _AudioQualityPopoverContent({required this.onClose});

  static const List<SoundQuality> _tiers = [
    SoundQuality.hires,
    SoundQuality.lossless,
    SoundQuality.exhigh,
    SoundQuality.standard,
  ];

  @override
  Widget build(BuildContext context) {
    context.watch<LanguageProvider>();
    final quality =
        context.select<PlayerProvider, SoundQuality>((p) => p.soundQuality);
    final currentSpec = context
        .select<PlayerProvider, AudioQualitySpec?>((p) => p.currentAudioSpec);
    final spec = currentSpec ?? AudioQualitySpec.fromFallback(quality);
    final accent = context.select<ThemeProvider, Color>((t) => t.primaryColor);
    final player = context.read<PlayerProvider>();

    final headline = spec.isHiRes
        ? S.hiResLossless
        : spec.isLossless
            ? S.cdLossless
            : S.compressedAudio;

    return GlassSurface(
      borderRadius: 18,
      blurSigma: 32,
      tintColor: AppColors.surfaceElevated.withValues(alpha: 0.94),
      padding: const EdgeInsets.all(16),
      child: SizedBox(
        width: 312,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header
            Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: (spec.isHiRes
                            ? const Color(0xFFFF9F0A)
                            : spec.isLossless
                                ? accent
                                : Colors.white)
                        .withValues(alpha: 0.16),
                  ),
                  child: Icon(
                    spec.isHiRes
                        ? Icons.auto_awesome_rounded
                        : spec.isLossless
                            ? Icons.graphic_eq_rounded
                            : Icons.music_note_rounded,
                    size: 18,
                    color: spec.isHiRes
                        ? const Color(0xFFFFD159)
                        : spec.isLossless
                            ? accent
                            : AppColors.textSecondary,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        headline,
                        style: TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        spec.technicalSummary,
                        style: TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 11,
                          fontFamily: 'monospace',
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),

            const SizedBox(height: 12),

            // Specs Table
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.045),
                borderRadius: BorderRadius.circular(11),
              ),
              child: Column(
                children: [
                  _specRow(S.specCodec, spec.format.toUpperCase()),
                  const SizedBox(height: 5),
                  _specRow(S.specSampleRate, spec.formattedSampleRate),
                  const SizedBox(height: 5),
                  _specRow(S.specBitDepth, spec.formattedBitDepth),
                  const SizedBox(height: 5),
                  _specRow(S.specBitrate, spec.formattedBitrate),
                  if (spec.size > 0) ...[
                    const SizedBox(height: 5),
                    _specRow(S.specFileSize, spec.formattedSize),
                  ],
                ],
              ),
            ),

            const SizedBox(height: 10),

            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  spec.isTrial
                      ? Icons.warning_amber_rounded
                      : spec.isHiRes
                          ? Icons.headphones_rounded
                          : Icons.info_outline_rounded,
                  size: 13,
                  color: spec.isTrial || spec.isHiRes
                      ? const Color(0xFFFFB340)
                      : AppColors.textMuted,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    spec.isTrial
                        ? S.trialNotice
                        : spec.isHiRes
                            ? S.hiResNotice
                            : spec.isLossless
                                ? S.losslessNotice
                                : S.compressedNotice,
                    style: TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 11,
                      height: 1.35,
                    ),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 12),
            Divider(color: AppColors.borderSubtle, height: 1),
            const SizedBox(height: 10),

            Text(
              S.qualitySettings,
              style: TextStyle(
                color: AppColors.textMuted,
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),

            for (final tier in _tiers)
              _QualityTierRow(
                tier: tier,
                isSelected: tier == quality,
                accent: accent,
                onTap: () {
                  player.setSoundQuality(tier);
                  onClose();
                },
              ),
          ],
        ),
      ),
    );
  }

  Widget _specRow(String label, String value) {
    return Row(
      children: [
        Text(
          label,
          style: TextStyle(color: AppColors.textMuted, fontSize: 11),
        ),
        const Spacer(),
        Text(
          value,
          style: TextStyle(
            color: AppColors.textPrimary,
            fontSize: 11,
            fontWeight: FontWeight.w600,
            fontFamily: 'monospace',
          ),
        ),
      ],
    );
  }
}

class _QualityTierRow extends StatefulWidget {
  final SoundQuality tier;
  final bool isSelected;
  final Color accent;
  final VoidCallback onTap;

  const _QualityTierRow({
    required this.tier,
    required this.isSelected,
    required this.accent,
    required this.onTap,
  });

  @override
  State<_QualityTierRow> createState() => _QualityTierRowState();
}

class _QualityTierRowState extends State<_QualityTierRow> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    context.watch<LanguageProvider>();
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          margin: const EdgeInsets.symmetric(vertical: 2),
          decoration: BoxDecoration(
            color: widget.isSelected
                ? widget.accent.withValues(alpha: 0.12)
                : (_hover ? Colors.white.withValues(alpha: 0.05) : Colors.transparent),
            borderRadius: BorderRadius.circular(9),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          widget.tier.label,
                          style: TextStyle(
                            color: widget.isSelected
                                ? widget.accent
                                : AppColors.textPrimary,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (widget.tier.isHiRes) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 5,
                              vertical: 1,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFF9F0A).withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(99),
                            ),
                            child: const Text(
                              'HI-RES',
                              style: TextStyle(
                                color: Color(0xFFFFB340),
                                fontSize: 8.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 1),
                    Text(
                      widget.tier.subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 10,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                widget.isSelected
                    ? Icons.check_circle_rounded
                    : Icons.radio_button_unchecked_rounded,
                size: 16,
                color: widget.isSelected ? widget.accent : Colors.white24,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
