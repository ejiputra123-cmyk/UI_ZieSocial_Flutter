import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ziesocial/view/launch_view.dart';

void main() {
  testWidgets('LaunchView plays animation and replaces route to nextScreen', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: LaunchView(
          nextScreen: Scaffold(body: Center(child: Text('Next Screen'))),
        ),
      ),
    );

    expect(find.text('ziesocial'), findsOneWidget);
    expect(find.text('Next Screen'), findsNothing);

    // Selesaikan durasi animasi (1100ms) + transisi keluar (280ms)
    await tester.pump(const Duration(milliseconds: 1150));
    await tester.pumpAndSettle();

    expect(find.text('Next Screen'), findsOneWidget);
    expect(find.text('ziesocial'), findsNothing);

    // Pastikan tidak bisa kembali ke LaunchView (pushReplacement)
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    expect(navigator.canPop(), isFalse);
  });

  testWidgets('LaunchView respects Reduce Motion (disableAnimations)', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const MediaQuery(
        data: MediaQueryData(disableAnimations: true),
        child: MaterialApp(
          home: LaunchView(
            nextScreen: Scaffold(body: Center(child: Text('Next Screen'))),
          ),
        ),
      ),
    );

    expect(find.text('ziesocial'), findsOneWidget);

    // Hold singkat (320ms) + crossfade (180ms)
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();

    expect(find.text('Next Screen'), findsOneWidget);
  });
}
