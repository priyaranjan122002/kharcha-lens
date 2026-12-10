import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kharcha_lens/app/theme/kharchalens_theme.dart';

void main() {
  test('KharchaTheme uses D:\\aa clean light-mode palette', () {
    final theme = KharchaTheme.light();
    expect(theme.scaffoldBackgroundColor, const Color(0xFFF7F8FA));
    expect(theme.colorScheme.primary, const Color(0xFF2563EB));
  });
}
