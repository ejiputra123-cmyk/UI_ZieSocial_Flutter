import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ziesocial/widget/typing_indicator_bubble.dart';

void main() {
  testWidgets(
    'TypingIndicatorBubble renders animated dots with liveRegion semantics and disposes cleanly',
    (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: TypingIndicatorBubble(isVisible: true, userName: 'Alexandra'),
          ),
        ),
      );

      // Pastikan liveRegion semantics terbaca screen reader
      expect(
        find.bySemanticsLabel('Alexandra sedang mengetik'),
        findsOneWidget,
      );
      expect(find.text('Sedang mengetik...'), findsNothing);

      // Pump beberapa frame animasi 3 titik
      await tester.pump(const Duration(milliseconds: 250));
      await tester.pump(const Duration(milliseconds: 250));

      // Sembunyikan bubble & pastikan transisi keluar selesai mulus
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: TypingIndicatorBubble(
              isVisible: false,
              userName: 'Alexandra',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Unmount untuk memastikan tidak ada ticker/controller leak
      await tester.pumpWidget(const MaterialApp(home: Scaffold()));
      expect(find.byType(TypingIndicatorBubble), findsNothing);
    },
  );

  testWidgets(
    'TypingIndicatorBubble respects Reduce Motion (disableAnimations)',
    (WidgetTester tester) async {
      await tester.pumpWidget(
        const MediaQuery(
          data: MediaQueryData(disableAnimations: true),
          child: MaterialApp(
            home: Scaffold(
              body: TypingIndicatorBubble(isVisible: true, userName: 'Marcus'),
            ),
          ),
        ),
      );

      expect(find.text('Sedang mengetik...'), findsOneWidget);
      expect(find.bySemanticsLabel('Marcus sedang mengetik'), findsOneWidget);

      await tester.pumpWidget(const MaterialApp(home: Scaffold()));
      expect(find.byType(TypingIndicatorBubble), findsNothing);
    },
  );
}
