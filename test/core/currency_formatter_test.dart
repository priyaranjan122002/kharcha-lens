import 'package:flutter_test/flutter_test.dart';
import 'package:kharcha_lens/app/utils/currency_formatter.dart';

void main() {
  group('formatRupees', () {
    test('formats zero paise', () {
      expect(formatRupees(0), '₹0');
      expect(formatRupees(0, showZeroPaise: true), '₹0.00');
    });

    test('formats sub-rupee paise amounts', () {
      expect(formatRupees(5), '₹0.05');
      expect(formatRupees(50), '₹0.50');
      expect(formatRupees(99), '₹0.99');
    });

    test('formats whole rupees under 1,000 and strips .00 by default', () {
      expect(formatRupees(50000), '₹500');
      expect(formatRupees(50000, showZeroPaise: true), '₹500.00');
      expect(formatRupees(99900), '₹999');
    });

    test('formats using Indian 3-2-2 grouping', () {
      expect(formatRupees(100000), '₹1,000');
      expect(formatRupees(9999900), '₹99,999');
      expect(formatRupees(10000000), '₹1,00,000');
      expect(formatRupees(12450000), '₹1,24,500');
      expect(formatRupees(100000000), '₹10,00,000');
      expect(formatRupees(1000000000), '₹1,00,00,000');
      expect(formatRupees(12345678900), '₹12,34,56,789');
    });

    test('preserves 2-digit paise when non-zero', () {
      expect(formatRupees(4825050), '₹48,250.50');
      expect(formatRupees(12505), '₹125.05');
      expect(formatRupees(12550), '₹125.50');
      expect(formatRupees(12505, showZeroPaise: true), '₹125.05');
    });

    test('handles showSign and isIncome', () {
      expect(formatRupees(1500000, showSign: true, isIncome: true), '+₹15,000');
      expect(
        formatRupees(150050, showSign: true, isIncome: true),
        '+₹1,500.50',
      );
      expect(formatRupees(1500000, showSign: false, isIncome: true), '₹15,000');
      expect(formatRupees(50000, showSign: true, isIncome: false), '₹500');
    });

    test('handles negative paise', () {
      expect(formatRupees(-50000), '-₹500');
      expect(formatRupees(-12505), '-₹125.05');
      expect(formatRupees(-12450000), '-₹1,24,500');
    });

    test('handles masked mode', () {
      expect(formatRupees(12450000, masked: true), '₹•••••');
      expect(
        formatRupees(1500000, masked: true, showSign: true, isIncome: true),
        '+₹•••••',
      );
      expect(
        formatRupees(1500000, masked: true, showSign: false, isIncome: true),
        '₹•••••',
      );
      expect(
        formatRupees(50000, masked: true, showSign: true, isIncome: false),
        '₹•••••',
      );
    });
  });

  group('formatRupeesParts', () {
    test('returns parts for whole rupees with null fractional', () {
      expect(
        formatRupeesParts(12450000),
        (prefix: '₹', whole: '1,24,500', fractional: null),
      );
      expect(
        formatRupeesParts(0),
        (prefix: '₹', whole: '0', fractional: null),
      );
    });

    test('returns parts with dot-prefixed 2-digit fractional paise', () {
      expect(
        formatRupeesParts(4825050),
        (prefix: '₹', whole: '48,250', fractional: '.50'),
      );
      expect(
        formatRupeesParts(12505),
        (prefix: '₹', whole: '125', fractional: '.05'),
      );
      expect(
        formatRupeesParts(5),
        (prefix: '₹', whole: '0', fractional: '.05'),
      );
    });

    test('handles showSign, isIncome, and negative amounts', () {
      expect(
        formatRupeesParts(1500000, isIncome: true, showSign: true),
        (prefix: '+₹', whole: '15,000', fractional: null),
      );
      expect(
        formatRupeesParts(150050, isIncome: true, showSign: true),
        (prefix: '+₹', whole: '1,500', fractional: '.50'),
      );
      expect(
        formatRupeesParts(-4825050),
        (prefix: '-₹', whole: '48,250', fractional: '.50'),
      );
    });
  });

  group('formatCompactRupees', () {
    test('formats amounts under 1,000 rupees exactly', () {
      expect(formatCompactRupees(0), '₹0');
      expect(formatCompactRupees(85000), '₹850');
      expect(formatCompactRupees(99900), '₹999');
      expect(formatCompactRupees(50), '₹0.50');
    });

    test('formats thousands (K)', () {
      expect(formatCompactRupees(100000), '₹1K');
      expect(formatCompactRupees(150000), '₹1.5K');
      expect(formatCompactRupees(4820000), '₹48.2K');
    });

    test('formats lakhs (L)', () {
      expect(formatCompactRupees(10000000), '₹1L');
      expect(formatCompactRupees(12500000), '₹1.25L');
      expect(formatCompactRupees(15000000), '₹1.5L');
    });

    test('formats crores (Cr)', () {
      expect(formatCompactRupees(1000000000), '₹1Cr');
      expect(formatCompactRupees(2400000000), '₹2.4Cr');
      expect(formatCompactRupees(1250000000), '₹1.25Cr');
    });

    test('formats negative compact amounts', () {
      expect(formatCompactRupees(-4820000), '-₹48.2K');
      expect(formatCompactRupees(-12500000), '-₹1.25L');
    });
  });
}
