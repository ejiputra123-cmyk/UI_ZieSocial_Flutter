import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:ziesocial/core/network.dart';
import 'package:ziesocial/model/reel_model.dart';
import 'package:ziesocial/model/user_model.dart';
import 'package:ziesocial/view/home_view.dart';
import 'package:ziesocial/view/reels_view.dart';
import 'package:ziesocial/viewmodel/chat_viewmodel.dart';
import 'package:ziesocial/viewmodel/create_post_viewmodel.dart';
import 'package:ziesocial/viewmodel/create_reel_viewmodel.dart';
import 'package:ziesocial/viewmodel/login_viewmodel.dart';
import 'package:ziesocial/viewmodel/post_viewmodel.dart';
import 'package:ziesocial/viewmodel/profile_viewmodel.dart';
import 'package:ziesocial/viewmodel/reel_comment_viewmodel.dart';
import 'package:ziesocial/viewmodel/reel_viewmodel.dart';

ApiClient _mockApiClient() {
  final client = MockClient((request) async {
    if (request.url.path.contains('reels/read.php')) {
      return http.Response(
        jsonEncode({'data': [], 'page': 1, 'limit': 10, 'has_more': false}),
        200,
      );
    }
    if (request.url.path.contains('reels/toggle_like.php')) {
      return http.Response(
        jsonEncode({'status': 'liked', 'is_liked': true, 'like_count': 4}),
        200,
      );
    }
    if (request.url.path.contains('posts/read.php')) {
      return http.Response(
        jsonEncode({'data': [], 'page': 1, 'limit': 20, 'has_more': false}),
        200,
      );
    }
    if (request.url.path.contains('profile/read.php')) {
      return http.Response(
        jsonEncode({
          'user': {
            'id': 1,
            'username': 'tester',
            'name': 'Tester',
            'email': 't@example.com',
          },
          'posts': [],
        }),
        200,
      );
    }
    return http.Response(jsonEncode({'data': []}), 200);
  });
  return ApiClient(client: client);
}

Widget _wrapWithProviders(ApiClient apiClient, Widget child) {
  final loginVM = LoginViewModel(apiClient);
  loginVM.updateUser(
    UserModel(
      id: '1',
      username: 'tester',
      name: 'Tester',
      email: 't@example.com',
      avatar: '',
      bio: '',
    ),
  );

  return MultiProvider(
    providers: [
      ChangeNotifierProvider.value(value: loginVM),
      ChangeNotifierProvider(create: (_) => PostViewModel(apiClient)),
      ChangeNotifierProvider(create: (_) => ProfileViewModel(apiClient)),
      ChangeNotifierProvider(create: (_) => ChatViewModel(apiClient)),
      ChangeNotifierProvider(create: (_) => CreatePostViewModel(apiClient)),
      ChangeNotifierProvider(create: (_) => ReelViewModel(apiClient)),
      ChangeNotifierProvider(create: (_) => ReelCommentViewModel(apiClient)),
      ChangeNotifierProvider(create: (_) => CreateReelViewModel(apiClient)),
    ],
    child: MaterialApp(home: child),
  );
}

void main() {
  testWidgets('ReelsView shows empty state when no reels exist', (tester) async {
    final apiClient = _mockApiClient();
    await tester.pumpWidget(_wrapWithProviders(apiClient, const ReelsView()));
    await tester.pumpAndSettle();

    expect(find.text('Belum ada Reels'), findsOneWidget);
    expect(find.text('Muat Ulang'), findsOneWidget);
  });

  testWidgets('ReelsView renders overlay author, caption, counts, and Follow', (
    tester,
  ) async {
    final apiClient = _mockApiClient();
    final sampleReel = ReelModel(
      id: 1,
      userId: 2,
      videoUrl: '',
      caption: 'Morning coffee vibes',
      username: 'barista',
      authorName: 'Barista',
      userAvatar: 'https://example.com/a.jpg',
      likesCount: 3,
      commentsCount: 2,
      isLiked: false,
      isAuthorFollowed: false,
    );

    await tester.pumpWidget(
      _wrapWithProviders(
        apiClient,
        ReelsView(initialReels: [sampleReel], showBackButton: true),
      ),
    );
    await tester.pump();

    expect(find.text('@barista'), findsOneWidget);
    expect(find.text('Morning coffee vibes'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(find.text('Follow'), findsOneWidget);

    // Single tap on PageView toggles mute indicator (wait for double-tap disambiguation)
    await tester.tap(find.byType(PageView));
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.byIcon(Icons.volume_off_rounded), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 800));
  });

  testWidgets('HomeView has Reels tab, hides header on Reels, and + shows options', (
    tester,
  ) async {
    final apiClient = _mockApiClient();
    await tester.pumpWidget(_wrapWithProviders(apiClient, const HomeView()));
    await tester.pumpAndSettle();

    expect(find.text('ziesocial'), findsOneWidget);
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Explore'), findsOneWidget);
    expect(find.text('Reels'), findsOneWidget);
    expect(find.text('Profile'), findsOneWidget);

    // Tap + opens Create Post / Create Reel sheet
    await tester.tap(find.byIcon(Icons.add));
    await tester.pumpAndSettle();
    expect(find.text('Create Post'), findsOneWidget);
    expect(find.text('Create Reel'), findsOneWidget);

    // Dismiss sheet
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    // Switch to Reels tab hides standard ziesocial header
    await tester.tap(find.text('Reels'));
    await tester.pumpAndSettle();
    expect(find.text('ziesocial'), findsNothing);
  });
}
