import 'package:flutter_test/flutter_test.dart';
import 'package:glmusic/models/app_theme.dart';

void main() {
  test('All 6 AppTheme palettes resolve cleanly with unique keys', () {
    final keys = AppTheme.values.map((t) => t.key).toSet();
    expect(keys.length, 6);
    for (final theme in AppTheme.values) {
      expect(AppTheme.fromKey(theme.key), theme);
      expect(theme.lyricSoftGradient.colors.length, 4);
    }
  });
}
