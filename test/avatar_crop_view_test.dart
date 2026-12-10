import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ziesocial/widget/avatar_crop_view.dart';

void main() {
  testWidgets(
    'AvatarCropView renders dark studio controls, circular mask, Reset, and Batal pops null',
    (tester) async {
      bool? poppedNull;

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () async {
                    final result = await AvatarCropView.open(
                      context,
                      imageFile: File('non_existent_avatar.jpg'),
                    );
                    poppedNull = result == null;
                  },
                  child: const Text('Open Cropper'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Cropper'));
      await tester.pumpAndSettle();

      expect(find.text('Sesuaikan Foto'), findsOneWidget);
      expect(find.text('Batal'), findsOneWidget);
      expect(find.text('Reset'), findsOneWidget);
      expect(find.text('Gunakan Foto'), findsOneWidget);
      expect(
        find.text('Geser dan cubit untuk menyesuaikan posisi foto'),
        findsOneWidget,
      );
      expect(find.byType(InteractiveViewer), findsOneWidget);
      expect(find.byType(CustomPaint), findsWidgets);

      await tester.tap(find.text('Reset'));
      await tester.pump();
      expect(find.text('Sesuaikan Foto'), findsOneWidget);

      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();

      expect(poppedNull, isTrue);
      expect(find.text('Sesuaikan Foto'), findsNothing);
      expect(find.text('Open Cropper'), findsOneWidget);
    },
  );
}
