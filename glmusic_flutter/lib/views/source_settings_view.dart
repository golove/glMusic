import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';

import '../l10n/app_strings.dart';
import '../models/app_theme.dart';
import '../providers/language_provider.dart';
import '../providers/player_provider.dart';
import '../providers/source_settings_provider.dart';
import '../providers/theme_provider.dart';

/// 音源与试听设置 — mirrors the native settings panel: auto-unblock
/// toggle, ordered source queue, cache size, restore defaults.
class SourceSettingsView extends StatefulWidget {
  const SourceSettingsView({super.key});

  @override
  State<SourceSettingsView> createState() => _SourceSettingsViewState();
}

class _SourceSettingsViewState extends State<SourceSettingsView> {
  int _cacheBytes = 0;

  @override
  void initState() {
    super.initState();
    _measureCache();
  }

  Future<List<Directory>> _cacheDirs() async {
    final dirs = <Directory>[];
    try {
      dirs.add(await getTemporaryDirectory());
    } catch (_) {}
    try {
      final support = await getApplicationSupportDirectory();
      final cache = Directory('${support.path}/cache');
      if (await cache.exists()) dirs.add(cache);
    } catch (_) {}
    return dirs;
  }

  Future<void> _measureCache() async {
    var total = 0;
    for (final dir in await _cacheDirs()) {
      try {
        await for (final entity in dir.list(recursive: true)) {
          if (entity is File) {
            try {
              total += await entity.length();
            } catch (e) { debugPrint('[SourceSettings] import fetch failed: $e'); }
          }
        }
      } catch (e) { debugPrint('[SourceSettings] import fetch failed: $e'); }
    }
    if (mounted) setState(() => _cacheBytes = total);
  }

  Future<void> _clearCache() async {
    for (final dir in await _cacheDirs()) {
      try {
        await for (final entity in dir.list()) {
          try {
            await entity.delete(recursive: true);
          } catch (e) { debugPrint('[SourceSettings] import fetch failed: $e'); }
        }
      } catch (e) { debugPrint('[SourceSettings] import fetch failed: $e'); }
    }
    await _measureCache();
  }

  String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / 1024 / 1024).toStringAsFixed(0)} MB';
    }
    return '${(bytes / 1024 / 1024 / 1024).toStringAsFixed(2)} GB';
  }

  @override
  Widget build(BuildContext context) {
    context.watch<LanguageProvider>();
    final accent = context.select<ThemeProvider, Color>((t) => t.primaryColor);
    final settings = context.watch<SourceSettingsProvider>();
    final player = context.read<PlayerProvider>();

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(32, 2, 32, 120),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 860),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(Icons.sensors_rounded, color: accent, size: 28),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          S.sourceSettingsTitle,
                          style: TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 24,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          S.sourceSettingsSubtitle,
                          style: TextStyle(
                              color: AppColors.textMuted, fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              Divider(color: AppColors.borderSubtle, height: 1),
              const SizedBox(height: 18),
              _card(
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            S.autoUnblock,
                            style: TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            S.autoUnblockHint,
                            style: TextStyle(
                                color: AppColors.textMuted, fontSize: 12.5),
                          ),
                        ],
                      ),
                    ),
                    Switch(
                      value: settings.autoUnblock,
                      activeTrackColor: accent,
                      onChanged: settings.setAutoUnblock,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 22),
              Row(
                children: [
                  Text(
                    S.sourceQueue,
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const Spacer(),
                  _actionButton(
                    icon: Icons.description_outlined,
                    label: S.importJsScript,
                    accent: accent,
                    onTap: () => _promptAdd(context, accent, isJs: true),
                  ),
                  const SizedBox(width: 10),
                  _actionButton(
                    icon: Icons.link_rounded,
                    label: S.addServiceAddress,
                    accent: accent,
                    onTap: () => _promptAdd(context, accent, isJs: false),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _card(
                padding: const EdgeInsets.all(10),
                child: Column(
                  children: [
                    for (var i = 0; i < settings.sources.length; i++) ...[
                      if (i > 0) const SizedBox(height: 8),
                      _sourceRow(context, settings, settings.sources[i], i,
                          accent),
                    ],
                    const SizedBox(height: 26),
                  ],
                ),
              ),
              const SizedBox(height: 22),
              _card(
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${S.streamCache}：${_formatBytes(_cacheBytes)}',
                            style: TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            S.streamCacheHint,
                            style: TextStyle(
                                color: AppColors.textMuted, fontSize: 12.5),
                          ),
                        ],
                      ),
                    ),
                    _actionButton(
                      label: S.clearAudioCache,
                      accent: accent,
                      onTap: _clearCache,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 22),
              Row(
                children: [
                  _actionButton(
                    label: S.restoreDefaults,
                    accent: accent,
                    onTap: settings.restoreDefaults,
                  ),
                  const Spacer(),
                  ElevatedButton(
                    onPressed: player.navigateBack,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: accent,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 26, vertical: 12),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10)),
                      elevation: 0,
                    ),
                    child: const Text('Done',
                        style: TextStyle(
                            fontSize: 14, fontWeight: FontWeight.w600)),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _card({required Widget child, EdgeInsets? padding}) {
    return Container(
      width: double.infinity,
      padding: padding ?? const EdgeInsets.fromLTRB(18, 16, 18, 16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.borderSubtle, width: 0.8),
      ),
      child: child,
    );
  }

  Widget _actionButton({
    IconData? icon,
    required String label,
    required Color accent,
    required VoidCallback onTap,
  }) {
    return Material(
      color: accent.withValues(alpha: 0.14),
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 16, color: accent),
                const SizedBox(width: 6),
              ],
              Text(
                label,
                style: TextStyle(
                    color: accent, fontSize: 13, fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _sourceRow(
    BuildContext context,
    SourceSettingsProvider settings,
    MusicSource source,
    int index,
    Color accent,
  ) {
    final badge = switch (source.kind) {
      'builtin' => S.sourceBuiltin,
      'js' => 'JS',
      _ => 'HTTP',
    };
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 10, 12),
      decoration: BoxDecoration(
        color: AppColors.surfaceElevated,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Text(
            '#${index + 1}',
            style: TextStyle(
                color: AppColors.textMuted,
                fontSize: 13,
                fontWeight: FontWeight.w600),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        source.name,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        badge,
                        style: TextStyle(
                            color: accent,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  source.url,
                  overflow: TextOverflow.ellipsis,
                  style:
                      TextStyle(color: AppColors.textMuted, fontSize: 12.5),
                ),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(Icons.keyboard_arrow_up_rounded, size: 20),
            color: AppColors.textMuted,
            onPressed:
                index == 0 ? null : () => settings.move(source, -1),
          ),
          IconButton(
            icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 20),
            color: AppColors.textMuted,
            onPressed: index == settings.sources.length - 1
                ? null
                : () => settings.move(source, 1),
          ),
          Switch(
            value: source.enabled,
            activeTrackColor: accent,
            onChanged: (v) => settings.setEnabled(source, v),
          ),
          if (!source.isBuiltin)
            IconButton(
              icon: const Icon(Icons.delete_outline_rounded, size: 19),
              color: Colors.redAccent,
              onPressed: () => settings.remove(source),
            )
          else
            const SizedBox(width: 40),
        ],
      ),
    );
  }

  /// Custom-overlay prompt (Material dialog routes crash the macOS
  /// accessibility bridge in this app, see showGlassConfirm).
  Future<void> _promptAdd(BuildContext context, Color accent,
      {required bool isJs}) async {
    final settings = context.read<SourceSettingsProvider>();
    final nameController = TextEditingController();
    final urlController = TextEditingController();
    var nameText = '';
    var urlText = '';
    final overlay = Overlay.of(context);
    late OverlayEntry entry;
    final completer = Completer<bool>();
    void finish(bool value) {
      if (completer.isCompleted) return;
      if (entry.mounted) entry.remove();
      completer.complete(value);
    }

    entry = OverlayEntry(
      builder: (_) => Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              onTap: () => finish(false),
              child: Container(color: Colors.black.withValues(alpha: 0.45)),
            ),
          ),
          Center(
            child: Material(
              color: AppColors.surfaceElevated,
              borderRadius: BorderRadius.circular(16),
              child: Container(
                width: 460,
                padding: const EdgeInsets.fromLTRB(22, 20, 22, 18),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isJs ? S.importJsScript : S.addServiceAddress,
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 14),
                    if (!isJs) ...[
                      _field(nameController, S.sourceNameHint, accent, (v) => nameText = v),
                      const SizedBox(height: 10),
                    ],
                    _field(
                      urlController,
                      isJs ? S.jsScriptUrlHint : S.serviceUrlHint,
                      accent,
                      (v) => urlText = v,
                    ),
                    const SizedBox(height: 18),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        TextButton(
                          onPressed: () => finish(false),
                          child: Text(S.cancel,
                              style:
                                  TextStyle(color: AppColors.textMuted)),
                        ),
                        const SizedBox(width: 8),
                        ElevatedButton(
                          onPressed: () => finish(true),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: accent,
                            foregroundColor: Colors.white,
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10)),
                          ),
                          child: Text(S.confirm),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
    overlay.insert(entry);
    final ok = await completer.future;
    debugPrint('[SourceSettings] prompt ok=$ok url=${urlController.text}');
    if (!ok) return;
    final url = urlText.trim().isNotEmpty ? urlText.trim() : urlController.text.trim();
    if (url.isEmpty) return;

    if (isJs) {
      // Fetch the script to read its @name; the script body is kept
      // for the LX runner. Execution lands with the JS engine step.
      var name = 'JS 音源';
      try {
        final resp = await http
            .get(Uri.parse(url))
            .timeout(const Duration(seconds: 15));
        final match =
            RegExp(r'@name\s+(.+)').firstMatch(resp.body);
        if (match != null) name = match.group(1)!.trim();
        final support = await getApplicationSupportDirectory();
        final dir = Directory('${support.path}/sources');
        await dir.create(recursive: true);
        final file = File(
            '${dir.path}/${DateTime.now().millisecondsSinceEpoch}.js');
        await file.writeAsString(resp.body);
      } catch (e) { debugPrint('[SourceSettings] import fetch failed: $e'); }
      settings.addSource(MusicSource(
        id: 'js-${DateTime.now().millisecondsSinceEpoch}',
        name: name,
        kind: 'js',
        url: url,
      ));
    } else {
      final name = nameText.trim();
      settings.addSource(MusicSource(
        id: 'svc-${DateTime.now().millisecondsSinceEpoch}',
        name: name.isEmpty ? '自定义服务' : name,
        kind: 'service',
        url: url,
      ));
    }
  }

  Widget _field(TextEditingController controller, String hint, Color accent,
      ValueChanged<String> onChanged) {
    return TextField(
      controller: controller,
      onChanged: onChanged,
      style: TextStyle(color: AppColors.textPrimary, fontSize: 13.5),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(color: AppColors.textSubtle, fontSize: 13),
        filled: true,
        fillColor: AppColors.surface,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: AppColors.borderLight),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: AppColors.borderLight),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: accent),
        ),
        isDense: true,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      ),
    );
  }
}
