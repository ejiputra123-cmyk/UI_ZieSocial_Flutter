import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:ziesocial/core/network.dart';
import 'package:ziesocial/model/user_model.dart';
import 'package:ziesocial/view/edit_profile_view.dart';
import 'package:ziesocial/viewmodel/login_viewmodel.dart';
import 'package:ziesocial/viewmodel/post_viewmodel.dart';
import 'package:ziesocial/viewmodel/profile_viewmodel.dart';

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

class _FakeProfileApiClient extends ApiClient {
  final List<String> checkedUsernames = [];
  final Map<String, Completer<Map<String, dynamic>>> pendingCompleters = {};
  final Set<String> takenUsernames;
  bool shouldThrowOnCheck = false;

  _FakeProfileApiClient({Set<String>? takenUsernames})
    : takenUsernames = takenUsernames ?? {'taken_user'};

  @override
  Future<Map<String, dynamic>> get(
    String url, {
    Map<String, String>? headers,
    Duration? timeout,
  }) async {
    final uri = Uri.parse(url);
    final username = (uri.queryParameters['username'] ?? '').toLowerCase();
    checkedUsernames.add(username);

    if (pendingCompleters.containsKey(username)) {
      return pendingCompleters[username]!.future;
    }

    if (shouldThrowOnCheck) {
      throw Exception('Network unreachable');
    }

    final isTaken = takenUsernames.contains(username);
    return {
      'available': !isTaken,
      'username': username,
      'message': isTaken
          ? 'Username sudah digunakan oleh pengguna lain.'
          : 'Username tersedia.',
    };
  }
}

UserModel _sampleUser({
  String avatar = '',
  String bio = 'Fotografer & desainer produk.',
}) {
  return UserModel(
    id: '1',
    username: 'alexandra',
    email: 'alexandra@ziesocial.test',
    name: 'Alexandra Chen',
    avatar: avatar,
    bio: bio,
  );
}

Future<void> _openEditProfile(
  WidgetTester tester, {
  UserModel? user,
  ImagePicker? picker,
  _FakeProfileApiClient? apiClient,
}) async {
  final targetUser = user ?? _sampleUser();
  final api = apiClient ?? _FakeProfileApiClient();
  final loginVM = LoginViewModel(api)..updateUser(targetUser);
  final postVM = PostViewModel(api);
  final profileVM = ProfileViewModel(api);

  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<LoginViewModel>.value(value: loginVM),
        ChangeNotifierProvider<PostViewModel>.value(value: postVM),
        ChangeNotifierProvider<ProfileViewModel>.value(value: profileVM),
      ],
      child: MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => EditProfileView(
                        user: targetUser,
                        imagePicker: picker,
                      ),
                    ),
                  );
                },
                child: const Text('Open Edit Profile'),
              ),
            ),
          ),
        ),
      ),
    ),
  );

  await tester.tap(find.text('Open Edit Profile'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'renders initial Nama, Username, Bio, read-only Email, and disabled Simpan',
    (tester) async {
      await _openEditProfile(tester);

      expect(find.text('Edit Profil'), findsOneWidget);
      expect(find.text('Identitas Publik'), findsOneWidget);
      expect(find.text('Informasi Akun'), findsOneWidget);
      expect(find.text('Alexandra Chen'), findsOneWidget);
      expect(find.text('alexandra'), findsOneWidget);
      expect(find.text('Fotografer & desainer produk.'), findsOneWidget);
      expect(find.text('alexandra@ziesocial.test'), findsOneWidget);
      expect(
        find.text('Email tidak dapat diubah di halaman ini'),
        findsOneWidget,
      );
      expect(find.byIcon(Icons.lock_outline), findsOneWidget);

      final simpanButton = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Simpan'),
      );
      expect(simpanButton.onPressed, isNull);
    },
  );

  testWidgets(
    'Simpan button reflects dirty state and reverts when text returns to initial',
    (tester) async {
      await _openEditProfile(tester);

      FilledButton simpanButton() => tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Simpan'),
      );

      final fields = find.byType(TextField);
      final nameField = fields.at(0);
      final bioField = fields.at(2);

      // Edit bio -> Simpan enabled
      await tester.enterText(bioField, 'Bio baru yang diperbarui');
      await tester.pump();
      expect(simpanButton().onPressed, isNotNull);

      // Revert bio -> Simpan disabled again
      await tester.enterText(bioField, 'Fotografer & desainer produk.');
      await tester.pump();
      expect(simpanButton().onPressed, isNull);

      // Edit name -> Simpan enabled
      await tester.enterText(nameField, 'Alexandra Tan');
      await tester.pump();
      expect(simpanButton().onPressed, isNotNull);
    },
  );

  testWidgets(
    'validates username inline, skips API for initial/invalid, and debounces valid check',
    (tester) async {
      final api = _FakeProfileApiClient();
      await _openEditProfile(tester, apiClient: api);

      FilledButton simpanButton() => tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Simpan'),
      );
      final usernameField = find.byType(TextField).at(1);

      await tester.enterText(usernameField, 'alex chen');
      await tester.pump(const Duration(milliseconds: 450));
      expect(find.text('Username tidak boleh mengandung spasi.'), findsOneWidget);
      expect(simpanButton().onPressed, isNull);

      await tester.enterText(usernameField, 'al');
      await tester.pump(const Duration(milliseconds: 450));
      expect(find.text('Username minimal 3 karakter.'), findsOneWidget);
      expect(simpanButton().onPressed, isNull);

      await tester.enterText(usernameField, 'Alex_123');
      await tester.pump(const Duration(milliseconds: 450));
      expect(
        find.text('Hanya boleh huruf kecil, angka, titik, atau garis bawah.'),
        findsOneWidget,
      );
      expect(simpanButton().onPressed, isNull);

      // Same as initial username -> idle, no API call
      await tester.enterText(usernameField, 'alexandra');
      await tester.pump(const Duration(milliseconds: 450));
      expect(api.checkedUsernames, isEmpty);
      expect(simpanButton().onPressed, isNull);

      // Valid new username -> checking during debounce, then available after 400ms
      await tester.enterText(usernameField, 'alex.chen_99');
      await tester.pump();
      expect(find.text('Memeriksa ketersediaan...'), findsOneWidget);
      expect(simpanButton().onPressed, isNull);
      expect(api.checkedUsernames, isEmpty);

      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(api.checkedUsernames, ['alex.chen_99']);
      expect(find.text('Username tersedia'), findsOneWidget);
      expect(find.byIcon(Icons.check_circle_outline), findsOneWidget);
      expect(simpanButton().onPressed, isNotNull);
    },
  );

  testWidgets(
    'disables Simpan and shows inline error when username is taken',
    (tester) async {
      final api = _FakeProfileApiClient(takenUsernames: {'taken_user'});
      await _openEditProfile(tester, apiClient: api);

      final usernameField = find.byType(TextField).at(1);
      await tester.enterText(usernameField, 'taken_user');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();

      expect(
        find.text('Username sudah digunakan oleh pengguna lain.'),
        findsOneWidget,
      );
      expect(find.byIcon(Icons.cancel_outlined), findsOneWidget);

      final simpanButton = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Simpan'),
      );
      expect(simpanButton.onPressed, isNull);
    },
  );

  testWidgets(
    'ignores stale username check responses arriving out of order',
    (tester) async {
      final slowCompleter = Completer<Map<String, dynamic>>();
      final fastCompleter = Completer<Map<String, dynamic>>();
      final api = _FakeProfileApiClient()
        ..pendingCompleters['user_one'] = slowCompleter
        ..pendingCompleters['user_two'] = fastCompleter;

      await _openEditProfile(tester, apiClient: api);
      final usernameField = find.byType(TextField).at(1);

      // Request 1: user_one
      await tester.enterText(usernameField, 'user_one');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump();
      expect(api.checkedUsernames, ['user_one']);

      // Request 2: user_two supersedes user_one
      await tester.enterText(usernameField, 'user_two');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump();
      expect(api.checkedUsernames, ['user_one', 'user_two']);

      // Fast response arrives first -> available
      fastCompleter.complete({
        'available': true,
        'username': 'user_two',
        'message': 'Username tersedia.',
      });
      await tester.pumpAndSettle();
      expect(find.text('Username tersedia'), findsOneWidget);

      // Slow stale response resolves late as taken -> must be ignored
      slowCompleter.complete({
        'available': false,
        'username': 'user_one',
        'message': 'Username sudah digunakan oleh pengguna lain.',
      });
      await tester.pumpAndSettle();

      expect(find.text('Username tersedia'), findsOneWidget);
      expect(
        find.text('Username sudah digunakan oleh pengguna lain.'),
        findsNothing,
      );
      final simpanButton = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Simpan'),
      );
      expect(simpanButton.onPressed, isNotNull);
    },
  );

  testWidgets(
    'does not block Simpan button when live username check fails offline',
    (tester) async {
      final api = _FakeProfileApiClient()..shouldThrowOnCheck = true;
      await _openEditProfile(tester, apiClient: api);

      final usernameField = find.byType(TextField).at(1);
      await tester.enterText(usernameField, 'offline_ok_user');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();

      expect(
        find.text(
          'Tidak dapat memeriksa saat ini; akan diverifikasi saat menyimpan.',
        ),
        findsOneWidget,
      );
      final simpanButton = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Simpan'),
      );
      expect(simpanButton.onPressed, isNotNull);
    },
  );

  testWidgets(
    'updates bio progressive counter and disables Simpan past 150 chars',
    (tester) async {
      await _openEditProfile(tester);

      final bioField = find.byType(TextField).at(2);

      final nearLimit = List.filled(135, 'a').join();
      await tester.enterText(bioField, nearLimit);
      await tester.pump();

      final warningCounter = find.text('135 / 150');
      expect(warningCounter, findsOneWidget);
      expect(
        tester.widget<Text>(warningCounter).style?.color,
        const Color(0xFFB45309),
      );

      final overLimit = List.filled(155, 'b').join();
      await tester.enterText(bioField, overLimit);
      await tester.pump();

      final errorCounter = find.text('155 / 150');
      expect(errorCounter, findsOneWidget);
      expect(
        tester.widget<Text>(errorCounter).style?.color,
        const Color(0xFFBA1A1A),
      );
      expect(find.text('Bio maksimal 150 karakter.'), findsOneWidget);

      final simpanButton = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Simpan'),
      );
      expect(simpanButton.onPressed, isNull);
    },
  );

  testWidgets(
    'shows unsaved changes confirmation sheet when closing dirty form',
    (tester) async {
      await _openEditProfile(tester);

      // Clean -> immediate pop
      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pumpAndSettle();
      expect(find.text('Edit Profil'), findsNothing);

      // Reopen & dirty Bio
      await tester.tap(find.text('Open Edit Profile'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).at(2), 'Bio berubah');
      await tester.pump();

      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pumpAndSettle();

      expect(find.text('Buang perubahan profil?'), findsOneWidget);

      await tester.tap(find.text('Lanjut Edit'));
      await tester.pumpAndSettle();
      expect(find.text('Buang perubahan profil?'), findsNothing);
      expect(find.text('Edit Profil'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Buang Perubahan'));
      await tester.pumpAndSettle();

      expect(find.text('Edit Profil'), findsNothing);
      expect(find.text('Open Edit Profile'), findsOneWidget);
    },
  );

  testWidgets(
    'opens avatar action sheet with remove option and shows inline error for invalid format',
    (tester) async {
      final picker = _FakeImagePicker(XFile('animated.gif'));
      await _openEditProfile(
        tester,
        user: _sampleUser(avatar: 'uploads/avatars/old.jpg'),
        picker: picker,
      );

      await tester.tap(find.text('Ubah Foto Profil'));
      await tester.pumpAndSettle();

      expect(find.text('Ambil Foto'), findsOneWidget);
      expect(find.text('Pilih dari Galeri'), findsOneWidget);
      expect(find.text('Hapus Foto Profil'), findsOneWidget);

      await tester.tap(find.text('Pilih dari Galeri'));
      await tester.pumpAndSettle();

      expect(
        find.text('Format foto harus JPG, JPEG, atau PNG.'),
        findsOneWidget,
      );
    },
  );
}
