import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:ziesocial/core/network.dart';
import 'package:ziesocial/model/user_model.dart';
import 'package:ziesocial/view/create_post_view.dart';
import 'package:ziesocial/viewmodel/create_post_viewmodel.dart';
import 'package:ziesocial/viewmodel/login_viewmodel.dart';

class _FakeImagePicker extends ImagePicker {
  final XFile? result;

  _FakeImagePicker(this.result);

  @override
  Future<XFile?> pickImage({
    required ImageSource source,
    double? maxWidth,
    double? maxHeight,
    int? imageQuality,
    CameraDevice preferredCameraDevice = CameraDevice.rear,
    bool requestFullMetadata = true,
  }) async {
    return result;
  }
}

Widget _buildTestHarness({
  ImagePicker? picker,
  UserModel? user,
}) {
  final apiClient = ApiClient();
  final loginVM = LoginViewModel(apiClient)
    ..updateUser(
      user ??
          UserModel(
            id: '1',
            username: 'alexandra',
            email: 'alexandra@ziesocial.test',
            name: 'Alexandra Chen',
            avatar: '',
            bio: '',
          ),
    );
  final createPostVM = CreatePostViewModel(apiClient);

  return MultiProvider(
    providers: [
      ChangeNotifierProvider<LoginViewModel>.value(value: loginVM),
      ChangeNotifierProvider<CreatePostViewModel>.value(value: createPostVM),
    ],
    child: MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => CreatePostView(imagePicker: picker),
                  ),
                );
              },
              child: const Text('Open Composer'),
            ),
          ),
        ),
      ),
    ),
  );
}

Future<void> _openCreatePostView(
  WidgetTester tester, {
  ImagePicker? picker,
}) async {
  await tester.pumpWidget(_buildTestHarness(picker: picker));
  await tester.tap(find.text('Open Composer'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'renders empty state and disables Posting button before photo selection',
    (tester) async {
      await _openCreatePostView(tester);

      expect(find.text('Postingan Baru'), findsOneWidget);
      expect(find.text('Alexandra Chen'), findsOneWidget);
      expect(find.text('@alexandra'), findsOneWidget);
      expect(find.text('Tambahkan Foto'), findsOneWidget);
      expect(find.text('Format JPG/JPEG • Maks 5MB'), findsOneWidget);
      expect(find.text('Pilih Galeri'), findsOneWidget);
      expect(find.text('Ambil Kamera'), findsOneWidget);
      expect(find.text('0 / 500'), findsOneWidget);

      final postingButton = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Posting'),
      );
      expect(postingButton.onPressed, isNull);
    },
  );

  testWidgets(
    'updates caption character counter and turns error red when exceeding 500',
    (tester) async {
      await _openCreatePostView(tester);

      final captionField = find.byType(TextField);
      await tester.enterText(captionField, 'Halo semua!');
      await tester.pump();

      expect(find.text('11 / 500'), findsOneWidget);

      final longText = List.filled(505, 'a').join();
      await tester.enterText(captionField, longText);
      await tester.pump();

      final counterFinder = find.text('505 / 500');
      expect(counterFinder, findsOneWidget);
      final counterText = tester.widget<Text>(counterFinder);
      expect(counterText.style?.color, const Color(0xFFBA1A1A));
    },
  );

  testWidgets(
    'shows draft discard dialog on close when caption has text and handles actions',
    (tester) async {
      await _openCreatePostView(tester);

      await tester.enterText(find.byType(TextField), 'Draf caption');
      await tester.pump();

      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pumpAndSettle();

      expect(find.text('Buang draf postingan?'), findsOneWidget);

      await tester.tap(find.text('Lanjut Edit'));
      await tester.pumpAndSettle();

      expect(find.text('Buang draf postingan?'), findsNothing);
      expect(find.text('Postingan Baru'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Buang'));
      await tester.pumpAndSettle();

      expect(find.text('Postingan Baru'), findsNothing);
      expect(find.text('Open Composer'), findsOneWidget);
    },
  );

  testWidgets(
    'shows inline error when selected file is not JPG or JPEG',
    (tester) async {
      final picker = _FakeImagePicker(XFile('sample_photo.png'));
      await _openCreatePostView(tester, picker: picker);

      await tester.tap(find.text('Pilih Galeri'));
      await tester.pumpAndSettle();

      expect(find.text('Format foto harus JPG atau JPEG.'), findsOneWidget);
      final postingButton = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Posting'),
      );
      expect(postingButton.onPressed, isNull);
    },
  );
}
