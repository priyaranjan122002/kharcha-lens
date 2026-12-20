import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kharcha_lens/app/theme/kharchalens_theme.dart';
import 'package:kharcha_lens/app/widgets/grouped_list.dart';
import 'package:kharcha_lens/app/widgets/pressable_scale.dart';
import 'package:kharcha_lens/app/widgets/transaction_row.dart';
import 'package:kharcha_lens/app/widgets/wavy_meter.dart';

Widget _wrapWithTheme(
  Widget child, {
  Brightness brightness = Brightness.light,
  bool disableAnimations = false,
}) {
  return MaterialApp(
    theme: brightness == Brightness.light
        ? KharchaTheme.light()
        : KharchaTheme.dark(),
    home: MediaQuery(
      data: MediaQueryData(disableAnimations: disableAnimations),
      child: Scaffold(body: Center(child: child)),
    ),
  );
}

void main() {
  group('WavyMeter', () {
    testWidgets('renders CustomPaint with default height 14', (tester) async {
      await tester.pumpWidget(
        _wrapWithTheme(
          const SizedBox(
            width: 200,
            child: WavyMeter(value: 0.6),
          ),
        ),
      );

      final customPaintFinder = find.descendant(
        of: find.byType(WavyMeter),
        matching: find.byType(CustomPaint),
      );
      expect(customPaintFinder, findsOneWidget);

      final size = tester.getSize(find.byType(WavyMeter));
      expect(size.height, 14.0);
    });

    testWidgets('clamps value at 0.0 and 1.0 without throwing', (tester) async {
      await tester.pumpWidget(
        _wrapWithTheme(
          const Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(width: 180, child: WavyMeter(value: -0.2)),
              SizedBox(width: 180, child: WavyMeter(value: 1.5)),
            ],
          ),
        ),
      );

      expect(find.byType(WavyMeter), findsNWidgets(2));
    });

    testWidgets('renders in dark theme using KharchaColors', (tester) async {
      await tester.pumpWidget(
        _wrapWithTheme(
          const SizedBox(
            width: 200,
            child: WavyMeter(value: 0.45),
          ),
          brightness: Brightness.dark,
        ),
      );

      expect(find.byType(WavyMeter), findsOneWidget);
    });

    testWidgets('renders today pace label and semanticLabel when configured',
        (tester) async {
      await tester.pumpWidget(
        _wrapWithTheme(
          const SizedBox(
            width: 200,
            child: WavyMeter(
              value: 0.45,
              paceProgress: 0.6,
              semanticLabel: 'Budget spend pace 45%',
            ),
          ),
        ),
      );

      expect(find.text('today'), findsOneWidget);
      expect(
        find.bySemanticsLabel('Budget spend pace 45%'),
        findsOneWidget,
      );
    });
  });

  group('GroupedList', () {
    testWidgets('renders multiple items with 2.0 gutter and 22/8 radii',
        (tester) async {
      await tester.pumpWidget(
        _wrapWithTheme(
          const SizedBox(
            width: 320,
            child: GroupedList(
              children: [
                SizedBox(height: 48, child: Text('First')),
                SizedBox(height: 48, child: Text('Second')),
                SizedBox(height: 48, child: Text('Third')),
              ],
            ),
          ),
        ),
      );

      expect(find.text('First'), findsOneWidget);
      expect(find.text('Second'), findsOneWidget);
      expect(find.text('Third'), findsOneWidget);
      expect(find.byType(Divider), findsNothing);

      final firstRect = tester.getRect(find.text('First'));
      final secondRect = tester.getRect(find.text('Second'));
      expect(secondRect.top - firstRect.bottom, 2.0);

      final clips = tester.widgetList<ClipRRect>(find.byType(ClipRRect)).toList();
      expect(clips.length, 3);

      expect(
        clips[0].borderRadius,
        const BorderRadius.vertical(
          top: Radius.circular(22.0),
          bottom: Radius.circular(8.0),
        ),
      );
      expect(
        clips[1].borderRadius,
        const BorderRadius.all(Radius.circular(8.0)),
      );
      expect(
        clips[2].borderRadius,
        const BorderRadius.vertical(
          top: Radius.circular(8.0),
          bottom: Radius.circular(22.0),
        ),
      );
    });

    testWidgets('renders single item with 22.0 radius on all corners',
        (tester) async {
      await tester.pumpWidget(
        _wrapWithTheme(
          const SizedBox(
            width: 320,
            child: GroupedList(
              children: [
                SizedBox(height: 48, child: Text('Only')),
              ],
            ),
          ),
        ),
      );

      final clip = tester.widget<ClipRRect>(find.byType(ClipRRect));
      expect(
        clip.borderRadius,
        const BorderRadius.all(Radius.circular(22.0)),
      );
    });

    testWidgets('applies 1px borderHairline, itemBorderColorBuilder, and padding',
        (tester) async {
      await tester.pumpWidget(
        _wrapWithTheme(
          SizedBox(
            width: 320,
            child: GroupedList(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemBorderColorBuilder: (index) =>
                  index == 0 ? KharchaColors.light.semanticWarning : null,
              children: const [
                SizedBox(height: 48, child: Text('Warn')),
                SizedBox(height: 48, child: Text('Normal')),
              ],
            ),
          ),
        ),
      );

      final decoratedBoxes =
          tester.widgetList<DecoratedBox>(
            find.descendant(
              of: find.byType(GroupedList),
              matching: find.byType(DecoratedBox),
            ),
          ).toList();
      expect(decoratedBoxes.length, 2);
      final firstDec = decoratedBoxes[0].decoration as BoxDecoration;
      final secondDec = decoratedBoxes[1].decoration as BoxDecoration;
      expect(firstDec.border?.top.color, KharchaColors.light.semanticWarning);
      expect(firstDec.border?.top.width, 1.0);
      expect(secondDec.border?.top.color, KharchaColors.light.borderHairline);
      expect(secondDec.border?.top.width, 1.0);

      final listRect = tester.getRect(find.byType(GroupedList));
      final firstRect = tester.getRect(find.text('Warn'));
      expect(firstRect.left - listRect.left, 16.0);
    });
  });

  group('PressableScale', () {
    testWidgets('scales to 0.97 on press down and triggers onTap',
        (tester) async {
      var tapped = false;
      await tester.pumpWidget(
        _wrapWithTheme(
          PressableScale(
            onTap: () => tapped = true,
            child: const SizedBox(
              width: 120,
              height: 48,
              child: Text('Tap me'),
            ),
          ),
        ),
      );

      final animatedScaleFinder = find.descendant(
        of: find.byType(PressableScale),
        matching: find.byType(AnimatedScale),
      );
      expect(animatedScaleFinder, findsOneWidget);
      expect(tester.widget<AnimatedScale>(animatedScaleFinder).scale, 1.0);
      expect(
        tester.widget<AnimatedScale>(animatedScaleFinder).duration,
        const Duration(milliseconds: 90),
      );
      expect(
        tester.widget<AnimatedScale>(animatedScaleFinder).curve,
        Curves.easeOut,
      );

      final gesture =
          await tester.startGesture(tester.getCenter(find.text('Tap me')));
      await tester.pump();
      expect(tester.widget<AnimatedScale>(animatedScaleFinder).scale, 0.97);

      await gesture.up();
      await tester.pumpAndSettle();
      expect(tester.widget<AnimatedScale>(animatedScaleFinder).scale, 1.0);
      expect(tapped, isTrue);
    });

    testWidgets('supports PressableMode.tint with 60ms/90ms fade and zero scale',
        (tester) async {
      var tapped = false;
      await tester.pumpWidget(
        _wrapWithTheme(
          PressableScale(
            mode: PressableMode.tint,
            onTap: () => tapped = true,
            child: const SizedBox(
              width: 240,
              height: 52,
              child: Text('Full-width row'),
            ),
          ),
        ),
      );

      expect(
        find.descendant(
          of: find.byType(PressableScale),
          matching: find.byType(AnimatedScale),
        ),
        findsNothing,
      );

      final opacityFinder = find.descendant(
        of: find.byType(PressableScale),
        matching: find.byType(AnimatedOpacity),
      );
      expect(opacityFinder, findsOneWidget);
      expect(tester.widget<AnimatedOpacity>(opacityFinder).opacity, 0.0);

      final gesture = await tester.startGesture(
        tester.getCenter(find.text('Full-width row')),
      );
      await tester.pump();

      final pressedOpacity = tester.widget<AnimatedOpacity>(opacityFinder);
      expect(pressedOpacity.opacity, greaterThan(0.0));
      expect(pressedOpacity.duration, const Duration(milliseconds: 60));

      await gesture.up();
      await tester.pump();
      final releasedOpacity = tester.widget<AnimatedOpacity>(opacityFinder);
      expect(releasedOpacity.opacity, 0.0);
      expect(releasedOpacity.duration, const Duration(milliseconds: 90));
      await tester.pumpAndSettle();
      expect(tapped, isTrue);
    });

    testWidgets('respects MediaQuery.disableAnimationsOf', (tester) async {
      await tester.pumpWidget(
        _wrapWithTheme(
          PressableScale(
            mode: PressableMode.scale,
            onTap: () {},
            child: const SizedBox(width: 100, height: 40, child: Text('Fast')),
          ),
          disableAnimations: true,
        ),
      );

      final animatedScale = tester.widget<AnimatedScale>(
        find.descendant(
          of: find.byType(PressableScale),
          matching: find.byType(AnimatedScale),
        ),
      );
      expect(animatedScale.duration, Duration.zero);
    });
  });

  group('TransactionRow', () {
    testWidgets(
        'defaults to iconCircle: true, showDivider: false, PressableMode.tint, and 40x40 squircle',
        (tester) async {
      await tester.pumpWidget(
        _wrapWithTheme(
          SizedBox(
            width: 360,
            child: TransactionRow(
              merchant: 'Blue Tokai Coffee',
              category: 'Food & Dining',
              paymentRail: 'UPI • HDFC',
              date: DateTime.now().subtract(const Duration(minutes: 5)),
              amountPaise: 32000,
              onTap: () {},
            ),
          ),
        ),
      );

      final pressable = tester.widget<PressableScale>(find.byType(PressableScale));
      expect(pressable.mode, PressableMode.tint);
      expect(find.byType(Divider), findsNothing);
      expect(
        find.text('Food & Dining · 5m ago · UPI • HDFC'),
        findsOneWidget,
      );
      expect(find.text('UPI'), findsOneWidget);

      final squircle = find.byKey(const Key('transaction_row_squircle'));
      expect(squircle, findsOneWidget);
      expect(tester.getSize(squircle), const Size(40, 40));
    });

    testWidgets('renders Review pill and warning corner badge when needsReview is true',
        (tester) async {
      await tester.pumpWidget(
        _wrapWithTheme(
          const SizedBox(
            width: 360,
            child: TransactionRow(
              merchant: 'Unknown Merchant',
              category: 'Uncategorized',
              amountPaise: 45000,
              needsReview: true,
            ),
          ),
        ),
      );

      expect(find.text('Review'), findsOneWidget);
      expect(
        find.byKey(const Key('transaction_row_review_badge')),
        findsOneWidget,
      );
    });

    testWidgets('renders selected state check icon and income semanticCredit',
        (tester) async {
      await tester.pumpWidget(
        _wrapWithTheme(
          const SizedBox(
            width: 360,
            child: TransactionRow(
              merchant: 'Acme Payroll',
              category: 'Income',
              paymentRail: 'Card',
              amountPaise: 500000,
              isIncome: true,
              isSelected: true,
            ),
          ),
        ),
      );

      expect(find.byIcon(Icons.check_rounded), findsOneWidget);
      expect(find.text('+₹5,000'), findsOneWidget);
      final amountText = tester.widget<Text>(find.text('+₹5,000'));
      expect(amountText.style?.color, KharchaColors.light.semanticCredit);
    });
  });
}
