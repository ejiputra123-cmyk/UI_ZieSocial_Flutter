import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:ziesocial/core/network.dart';
import 'package:ziesocial/model/post_model.dart';
import 'package:ziesocial/model/user_model.dart';
import 'package:ziesocial/viewmodel/login_viewmodel.dart';
import 'package:ziesocial/viewmodel/post_viewmodel.dart';
import 'package:ziesocial/viewmodel/profile_viewmodel.dart';
import 'package:ziesocial/widget/delete_post_sheet.dart';
import 'package:ziesocial/widget/post_card.dart';

class _FakeApiClient extends ApiClient {
  bool shouldDeleteFail = false;

  Map<String, dynamic> _postJson(int id, String caption) => {
    'id': id,
    'caption': caption,
    'image': '',
    'create_date': '2026-12-10 07:00:00',
    'updated_date': '2026-12-10 07:00:00',
    'author': {
      'id': 1,
      'username': 'alexandra',
      'name': 'Alexandra Chen',
      'avatar': '',
      'is_followed': false,
    },
    'like_count': 2,
    'comment_count': 0,
    'is_liked': false,
  };

  @override
  Future<Map<String, dynamic>> get(
    String url, {
    Map<String, String>? headers,
    Duration? timeout,
  }) async {
    if (url.contains('profile/read.php')) {
      return {
        'user': {
          'id': '1',
          'username': 'alexandra',
          'email': 'alexandra@ziesocial.test',
          'name': 'Alexandra Chen',
          'avatar': '',
          'bio': '',
          'posts_count': 2,
        },
        'posts': [_postJson(10, 'Post pertama'), _postJson(20, 'Post kedua')],
      };
    }

    return {
      'data': [_postJson(10, 'Post pertama'), _postJson(20, 'Post kedua')],
    };
  }

  @override
  Future<Map<String, dynamic>> post(
    String url, {
    Map<String, dynamic>? body,
    Map<String, String>? headers,
    Duration? timeout,
  }) async {
    if (shouldDeleteFail) {
      throw Exception('Koneksi gagal.');
    }
    return {
      'status': 'success',
      'message': 'Postingan berhasil dihapus.',
      'deleted_id': body?['id'],
    };
  }
}

PostModel _samplePost({
  int id = 10,
  int userId = 1,
  String caption = 'Momen pagi di studio',
}) {
  return PostModel(
    id: id,
    userId: userId,
    username: 'alexandra',
    userAvatar: '',
    location: 'Alexandra Chen',
    imageUrl: '',
    likesCount: 5,
    commentsCount: 2,
    caption: caption,
    timeAgo: '1 HOURS AGO',
  );
}

void main() {
  testWidgets(
    'DeletePostSheet renders copy and Batal closes without deleting',
    (tester) async {
      var confirmCalls = 0;
      bool? sheetResult;

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () async {
                    sheetResult = await DeletePostSheet.show(
                      context,
                      post: _samplePost(),
                      onConfirmDelete: () async {
                        confirmCalls++;
                        return true;
                      },
                    );
                  },
                  child: const Text('Trigger Delete'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Trigger Delete'));
      await tester.pumpAndSettle();

      expect(find.text('Hapus postingan ini?'), findsOneWidget);
      expect(find.text('Momen pagi di studio'), findsOneWidget);
      expect(
        find.text(
          'Postingan beserta foto, suka, dan komentarnya akan dihapus secara permanen dan tidak dapat dikembalikan.',
        ),
        findsOneWidget,
      );
      expect(find.text('Hapus Permanen'), findsOneWidget);
      expect(find.text('Batal'), findsOneWidget);

      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();

      expect(confirmCalls, 0);
      expect(sheetResult, isFalse);
      expect(find.text('Hapus postingan ini?'), findsNothing);
    },
  );

  testWidgets(
    'DeletePostSheet locks controls during loading and closes on success',
    (tester) async {
      final completer = Completer<bool>();
      var confirmCalls = 0;
      bool? sheetResult;

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () async {
                    sheetResult = await DeletePostSheet.show(
                      context,
                      post: _samplePost(),
                      onConfirmDelete: () {
                        confirmCalls++;
                        return completer.future;
                      },
                    );
                  },
                  child: const Text('Trigger Delete'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Trigger Delete'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Hapus Permanen'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('Menghapus...'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      final buttons = tester.widgetList<FilledButton>(find.byType(FilledButton));
      for (final btn in buttons) {
        expect(btn.onPressed, isNull);
      }

      // Attempt second tap while locked
      await tester.tap(find.text('Menghapus...'), warnIfMissed: false);
      expect(confirmCalls, 1);

      completer.complete(true);
      await tester.pumpAndSettle();

      expect(sheetResult, isTrue);
      expect(find.text('Hapus postingan ini?'), findsNothing);
    },
  );

  testWidgets(
    'DeletePostSheet displays inline error and stays open when delete fails',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () {
                    DeletePostSheet.show(
                      context,
                      post: _samplePost(),
                      onConfirmDelete: () async => false,
                      errorMessageProvider: () => 'Gagal terhubung ke server.',
                    );
                  },
                  child: const Text('Trigger Delete'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Trigger Delete'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Hapus Permanen'));
      await tester.pumpAndSettle();

      expect(find.text('Gagal terhubung ke server.'), findsOneWidget);
      expect(find.text('Hapus Permanen'), findsOneWidget);
      expect(find.text('Hapus postingan ini?'), findsOneWidget);
    },
  );

  test(
    'PostViewModel.deletePost and ProfileViewModel.syncDeletedPost remove only target post',
    () async {
      final api = _FakeApiClient();
      final postVM = PostViewModel(api);
      final profileVM = ProfileViewModel(api);

      await postVM.fetchPosts(currentUserId: 1);
      await profileVM.fetchProfile(1);

      expect(postVM.posts.map((p) => p.id), [10, 20]);
      expect(profileVM.userPosts.map((p) => p.id), [10, 20]);
      expect(profileVM.profileUser?.postsCount, 2);

      var profileNotified = 0;
      profileVM.addListener(() => profileNotified++);

      final deleted = await postVM.deletePost(postId: 10, userId: 1);
      expect(deleted, isTrue);
      expect(postVM.posts.map((p) => p.id), [20]);

      profileVM.syncDeletedPost(10);
      expect(profileVM.userPosts.map((p) => p.id), [20]);
      expect(profileVM.profileUser?.postsCount, 1);
      expect(profileNotified, 1);
    },
  );

  testWidgets(
    'PostCard owner menu exposes Edit Postingan and Hapus Postingan opening DeletePostSheet',
    (tester) async {
      final api = _FakeApiClient();
      final loginVM = LoginViewModel(api)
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
            home: Scaffold(
              body: SingleChildScrollView(
                child: PostCard(post: _samplePost(id: 10, userId: 1)),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      await tester.tap(find.byIcon(Icons.more_horiz));
      await tester.pumpAndSettle();

      expect(find.text('Edit Postingan'), findsOneWidget);
      expect(find.text('Hapus Postingan'), findsOneWidget);

      await tester.tap(find.text('Hapus Postingan'));
      await tester.pumpAndSettle();

      expect(find.text('Hapus postingan ini?'), findsOneWidget);
    },
  );
}
