import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kharcha_lens/app/theme/kharchalens_theme.dart';
import 'package:kharcha_lens/app/widgets/grouped_list.dart';
import 'package:kharcha_lens/app/widgets/pressable_scale.dart';
import 'package:kharcha_lens/app/widgets/wavy_meter.dart';

Widget _wrapWithTheme(Widget child, {Brightness brightness = Brightness.light}) {
  return MaterialApp(
    theme: brightness == Brightness.light
        ? KharchaTheme.light()
        : KharchaTheme.dark(),
    home: Scaffold(body: Center(child: child)),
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
  });
}
