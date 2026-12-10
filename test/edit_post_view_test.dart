import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:ziesocial/core/network.dart';
import 'package:ziesocial/model/post_model.dart';
import 'package:ziesocial/model/user_model.dart';
import 'package:ziesocial/view/edit_post_view.dart';
import 'package:ziesocial/viewmodel/login_viewmodel.dart';
import 'package:ziesocial/viewmodel/post_viewmodel.dart';
import 'package:ziesocial/viewmodel/profile_viewmodel.dart';
import 'package:ziesocial/widget/post_card.dart';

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

class _FakeApiClient extends ApiClient {
  @override
  Future<Map<String, dynamic>> get(
    String url, {
    Map<String, String>? headers,
    Duration? timeout,
  }) async {
    return {
      'user': {
        'id': '1',
        'username': 'alexandra',
        'email': 'alexandra@ziesocial.test',
        'name': 'Alexandra Chen',
        'avatar': '',
        'bio': '',
      },
      'posts': [
        {
          'id': 42,
          'caption': 'Caption awal',
          'image': 'uploads/posts/original.jpg',
          'create_date': '2026-12-10 07:00:00',
          'updated_date': '2026-12-10 07:00:00',
          'author': {
            'id': 1,
            'username': 'alexandra',
            'name': 'Alexandra Chen',
            'avatar': '',
            'is_followed': false,
          },
          'like_count': 3,
          'comment_count': 1,
          'is_liked': false,
        },
      ],
    };
  }
}

PostModel _samplePost({
  String caption = 'Caption awal',
  String? createDate = '2026-12-10 07:00:00',
  String? updatedDate,
}) {
  return PostModel(
    id: 42,
    userId: 1,
    username: 'alexandra',
    userAvatar: '',
    location: 'Alexandra Chen',
    imageUrl: '',
    likesCount: 3,
    commentsCount: 1,
    caption: caption,
    timeAgo: '2 HOURS AGO',
    createDate: createDate,
    updatedDate: updatedDate,
  );
}

Widget _buildEditHarness({
  required PostModel post,
  ImagePicker? picker,
}) {
  final apiClient = ApiClient();
  final loginVM = LoginViewModel(apiClient)
    ..updateUser(
      UserModel(
        id: '1',
        username: 'alexandra',
        email: 'alexandra@ziesocial.test',
        name: 'Alexandra Chen',
        avatar: '',
        bio: '',
      ),
    );
  final postVM = PostViewModel(apiClient);
  final profileVM = ProfileViewModel(apiClient);

  return MultiProvider(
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
                    builder: (_) => EditPostView(
                      post: post,
                      imagePicker: picker,
                    ),
                  ),
                );
              },
              child: const Text('Open Editor'),
            ),
          ),
        ),
      ),
    ),
  );
}

Future<void> _openEditor(
  WidgetTester tester, {
  required PostModel post,
  ImagePicker? picker,
}) async {
  await tester.pumpWidget(_buildEditHarness(post: post, picker: picker));
  await tester.tap(find.text('Open Editor'));
  await tester.pumpAndSettle();
}

void main() {
  test('PostModel.isEdited detects edited timestamps accurately', () {
    expect(_samplePost(updatedDate: null).isEdited, isFalse);
    expect(_samplePost(updatedDate: '').isEdited, isFalse);
    expect(
      _samplePost(
        createDate: '2026-12-10 07:00:00',
        updatedDate: '2026-12-10 07:00:00',
      ).isEdited,
      isFalse,
    );
    expect(
      _samplePost(
        createDate: '2026-12-10 07:00:00',
        updatedDate: '2026-12-10 07:15:00',
      ).isEdited,
      isTrue,
    );
  });

  test('ProfileViewModel.syncEditedPost updates userPosts and notifies', () async {
    final profileVM = ProfileViewModel(_FakeApiClient());
    await profileVM.fetchProfile(1);

    var notifiedCount = 0;
    profileVM.addListener(() => notifiedCount++);

    profileVM.syncEditedPost(
      postId: 42,
      caption: 'Caption baru setelah edit',
      imageUrl: 'http://example.com/uploads/posts/new.jpg',
      updatedDate: '2026-12-10 08:00:00',
    );

    expect(profileVM.userPosts.first.caption, 'Caption baru setelah edit');
    expect(
      profileVM.userPosts.first.imageUrl,
      'http://example.com/uploads/posts/new.jpg',
    );
    expect(profileVM.userPosts.first.isEdited, isTrue);
    expect(notifiedCount, 1);
  });

  testWidgets('PostCard shows Diedit indicator only when post is edited', (
    tester,
  ) async {
    final apiClient = ApiClient();
    final loginVM = LoginViewModel(apiClient);
    final postVM = PostViewModel(apiClient);
    final profileVM = ProfileViewModel(apiClient);

    Widget wrapCard(PostModel post) {
      return MultiProvider(
        providers: [
          ChangeNotifierProvider<LoginViewModel>.value(value: loginVM),
          ChangeNotifierProvider<PostViewModel>.value(value: postVM),
          ChangeNotifierProvider<ProfileViewModel>.value(value: profileVM),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(child: PostCard(post: post)),
          ),
        ),
      );
    }

    await tester.pumpWidget(
      wrapCard(
        _samplePost(
          createDate: '2026-12-10 07:00:00',
          updatedDate: '2026-12-10 07:00:00',
        ),
      ),
    );
    await tester.pump();
    expect(find.text('2 HOURS AGO'), findsOneWidget);
    expect(find.text('2 HOURS AGO • Diedit'), findsNothing);

    await tester.pumpWidget(
      wrapCard(
        _samplePost(
          createDate: '2026-12-10 07:00:00',
          updatedDate: '2026-12-10 08:00:00',
        ),
      ),
    );
    await tester.pump();
    expect(find.text('2 HOURS AGO • Diedit'), findsOneWidget);
  });

  testWidgets(
    'Simpan button tracks dirty state, reverts when unchanged, and enforces 500 char limit',
    (tester) async {
      await _openEditor(tester, post: _samplePost(caption: 'Caption awal'));

      expect(find.text('Edit Postingan'), findsOneWidget);
      expect(find.text('Ganti Foto'), findsOneWidget);
      expect(find.text('12 / 500'), findsOneWidget);

      FilledButton simpanButton() => tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Simpan'),
      );

      // Initially clean -> disabled
      expect(simpanButton().onPressed, isNull);

      // Modified caption -> enabled and counter updates
      await tester.enterText(find.byType(TextField), 'Caption diubah');
      await tester.pump();
      expect(find.text('14 / 500'), findsOneWidget);
      expect(simpanButton().onPressed, isNotNull);

      // Reverted back to initial -> disabled again
      await tester.enterText(find.byType(TextField), 'Caption awal');
      await tester.pump();
      expect(simpanButton().onPressed, isNull);

      // Exceeds 500 chars -> red counter and disabled Simpan
      await tester.enterText(
        find.byType(TextField),
        List.filled(505, 'a').join(),
      );
      await tester.pump();
      final counterFinder = find.text('505 / 500');
      expect(counterFinder, findsOneWidget);
      expect(tester.widget<Text>(counterFinder).style?.color, const Color(0xFFBA1A1A));
      expect(simpanButton().onPressed, isNull);
    },
  );

  testWidgets(
    'Closing clean editor pops immediately; closing dirty editor opens confirmation bottom sheet',
    (tester) async {
      await _openEditor(tester, post: _samplePost(caption: 'Caption awal'));

      // Clean state -> immediate pop
      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pumpAndSettle();
      expect(find.text('Edit Postingan'), findsNothing);
      expect(find.text('Open Editor'), findsOneWidget);

      // Re-open, modify caption -> shows modal bottom sheet
      await tester.tap(find.text('Open Editor'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Ada perubahan');
      await tester.pump();

      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pumpAndSettle();
      expect(find.text('Buang perubahan?'), findsOneWidget);

      await tester.tap(find.text('Lanjut Edit'));
      await tester.pumpAndSettle();
      expect(find.text('Buang perubahan?'), findsNothing);
      expect(find.text('Edit Postingan'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Buang Perubahan'));
      await tester.pumpAndSettle();
      expect(find.text('Edit Postingan'), findsNothing);
      expect(find.text('Open Editor'), findsOneWidget);
    },
  );

  testWidgets('shows inline error when replacement photo is not JPG or JPEG', (
    tester,
  ) async {
    final picker = _FakeImagePicker(XFile('replacement.png'));
    await _openEditor(
      tester,
      post: _samplePost(caption: 'Caption awal'),
      picker: picker,
    );

    await tester.tap(find.byIcon(Icons.photo_library_outlined));
    await tester.pumpAndSettle();

    expect(find.text('Format foto harus JPG atau JPEG.'), findsOneWidget);
    final simpanButton = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Simpan'),
    );
    expect(simpanButton.onPressed, isNull);
  });
}
