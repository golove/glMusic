import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../l10n/app_strings.dart';

/// UI language (Chinese / English), persisted like the theme.
///
/// First launch (nothing saved yet) follows the system language,
/// falling back to Chinese; after the user toggles, the saved choice
/// in SharedPreferences (`glmusic_language`) always wins.
class LanguageProvider extends ChangeNotifier {
  static const String _key = 'glmusic_language';

  AppLanguage _language = _systemLanguage();

  LanguageProvider() {
    AppStrings.setCurrent(_language);
    _loadLanguage();
  }

  AppLanguage get language => _language;
  bool get isEnglish => _language == AppLanguage.en;

  /// Strings for the current language.
  AppStrings get s => AppStrings(_language);

  static AppLanguage _systemLanguage() {
    final code = ui.PlatformDispatcher.instance.locale.languageCode;
    return code == 'en' ? AppLanguage.en : AppLanguage.zh;
  }

  Future<void> _loadLanguage() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = AppLanguage.fromCode(prefs.getString(_key));
      if (saved != null && saved != _language) {
        _language = saved;
        AppStrings.setCurrent(_language);
        notifyListeners();
      }
    } catch (_) {}
  }

  Future<void> setLanguage(AppLanguage language) async {
    if (_language == language) return;
    _language = language;
    AppStrings.setCurrent(_language);
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_key, language.code);
    } catch (_) {}
  }

  Future<void> toggle() =>
      setLanguage(isEnglish ? AppLanguage.zh : AppLanguage.en);
}
