import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kharcha_lens/app/theme/kharchalens_theme.dart';

void main() {
  test('KharchaTheme uses Warm Alabaster light-mode palette', () {
    final theme = KharchaTheme.light();
    expect(theme.scaffoldBackgroundColor, const Color(0xFFF6F5F1));
    expect(theme.colorScheme.primary, const Color(0xFF0F7656));
  });
}
