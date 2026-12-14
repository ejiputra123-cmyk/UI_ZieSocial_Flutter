import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:ziesocial/core/network.dart';
import 'package:ziesocial/core/notification_router.dart';
import 'package:ziesocial/model/user_model.dart';
import 'package:ziesocial/viewmodel/login_viewmodel.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('NotificationPayload.fromMap', () {
    test('parses valid chat payload with string IDs', () {
      final payload = NotificationPayload.fromMap({
        'type': 'chat',
        'sender_id': '42',
        'sender_name': 'Alexandra',
        'sender_avatar': 'uploads/avatars/alex.jpg',
      });

      expect(payload.type, NotificationRouteType.chat);
      expect(payload.senderId, 42);
      expect(payload.senderName, 'Alexandra');
      expect(payload.senderAvatar, 'uploads/avatars/alex.jpg');
      expect(payload.isValid, isTrue);
    });

    test('parses new_post, like, comment, and follow payloads', () {
      final newPost = NotificationPayload.fromMap({
        'type': 'new_post',
        'post_id': '101',
        'author_id': '7',
      });
      expect(newPost.type, NotificationRouteType.newPost);
      expect(newPost.postId, 101);
      expect(newPost.isValid, isTrue);

      final like = NotificationPayload.fromMap({
        'type': 'LIKE',
        'post_id': 55,
        'actor_id': 9,
      });
      expect(like.type, NotificationRouteType.like);
      expect(like.postId, 55);
      expect(like.actorId, 9);
      expect(like.isValid, isTrue);

      final comment = NotificationPayload.fromMap({
        'type': 'comment',
        'post_id': '12',
        'actor_id': '3',
      });
      expect(comment.type, NotificationRouteType.comment);
      expect(comment.postId, 12);
      expect(comment.isValid, isTrue);

      final follow = NotificationPayload.fromMap({
        'type': 'follow',
        'follower_id': '19',
      });
      expect(follow.type, NotificationRouteType.follow);
      expect(follow.followerId, 19);
      expect(follow.isValid, isTrue);
    });

    test('handles malformed, empty, or invalid payloads safely', () {
      final empty = NotificationPayload.fromMap({});
      expect(empty.type, NotificationRouteType.unknown);
      expect(empty.isValid, isFalse);

      final invalidChat = NotificationPayload.fromMap({
        'type': 'chat',
        'sender_id': 'not-a-number',
      });
      expect(invalidChat.type, NotificationRouteType.chat);
      expect(invalidChat.senderId, isNull);
      expect(invalidChat.isValid, isFalse);

      final invalidFollow = NotificationPayload.fromMap({
        'type': 'follow',
        'follower_id': 0,
      });
      expect(invalidFollow.isValid, isFalse);
    });
  });

  group('NotificationPayload.shouldSuppressInForeground', () {
    test('suppresses chat notification when same chat room is active', () {
      final chat = NotificationPayload.fromMap({
        'type': 'chat',
        'sender_id': '15',
      });

      expect(chat.shouldSuppressInForeground(activeChatTargetId: 15), isTrue);
      expect(chat.shouldSuppressInForeground(activeChatTargetId: 99), isFalse);
      expect(
        chat.shouldSuppressInForeground(activeChatTargetId: null),
        isFalse,
      );
    });

    test('never suppresses non-chat activity notifications', () {
      final like = NotificationPayload.fromMap({
        'type': 'like',
        'post_id': '10',
        'actor_id': '15',
      });

      expect(like.shouldSuppressInForeground(activeChatTargetId: 15), isFalse);
    });
  });

  group('NotificationRouter pending payload handling', () {
    setUp(() {
      NotificationRouter.instance.setHomeReady(false);
      NotificationRouter.instance.clearPending();
    });

    test('queues valid payload when navigator/session is not ready', () {
      NotificationRouter.instance.handleRawPayload({
        'type': 'follow',
        'follower_id': '88',
      });

      expect(NotificationRouter.instance.pendingPayload, isNotNull);
      expect(
        NotificationRouter.instance.pendingPayload!.type,
        NotificationRouteType.follow,
      );
      expect(NotificationRouter.instance.pendingPayload!.followerId, 88);

      NotificationRouter.instance.clearPending();
      expect(NotificationRouter.instance.pendingPayload, isNull);
    });

    test('ignores malformed payload without queuing', () {
      NotificationRouter.instance.handleRawPayload({
        'type': 'unknown_event',
        'foo': 'bar',
      });

      expect(NotificationRouter.instance.pendingPayload, isNull);
    });
  });

  group('NotificationRouter cold-start home readiness [C-1]', () {
    setUp(() {
      NotificationRouter.instance.setHomeReady(false);
      NotificationRouter.instance.clearPending();
    });

    tearDown(() {
      NotificationRouter.instance.setHomeReady(false);
      NotificationRouter.instance.clearPending();
    });

    Future<LoginViewModel> pumpAppWithAuthenticatedSession(
      WidgetTester tester,
    ) async {
      final loginViewModel = LoginViewModel(ApiClient());
      loginViewModel.updateUser(
        UserModel(
          id: '1',
          username: 'tester',
          email: 'tester@example.com',
          name: 'Tester',
          avatar: '',
          bio: '',
        ),
      );

      await tester.pumpWidget(
        ChangeNotifierProvider<LoginViewModel>.value(
          value: loginViewModel,
          child: MaterialApp(
            navigatorKey: NotificationRouter.instance.navigatorKey,
            home: const Scaffold(body: Text('Launch')),
          ),
        ),
      );
      return loginViewModel;
    }

    testWidgets(
      'holds payload and does not push route while isHomeReady is false even if user session is restored',
      (tester) async {
        await pumpAppWithAuthenticatedSession(tester);

        expect(NotificationRouter.instance.isHomeReady, isFalse);

        NotificationRouter.instance.handleRawPayload({
          'type': 'follow',
          'follower_id': '42',
        });
        await tester.pump();

        expect(NotificationRouter.instance.pendingPayload, isNotNull);
        expect(
          NotificationRouter.instance.pendingPayload!.type,
          NotificationRouteType.follow,
        );
        expect(NotificationRouter.instance.pendingPayload!.followerId, 42);
        expect(
          NotificationRouter.instance.navigatorKey.currentState!.canPop(),
          isFalse,
        );
      },
    );

    testWidgets(
      'consumes pending payload once setHomeReady(true) and consumePendingIfReady() are called',
      (tester) async {
        await pumpAppWithAuthenticatedSession(tester);

        NotificationRouter.instance.handleRawPayload({
          'type': 'new_post',
          'post_id': '101',
        });
        expect(NotificationRouter.instance.pendingPayload, isNotNull);

        NotificationRouter.instance.setHomeReady(true);
        NotificationRouter.instance.consumePendingIfReady();
        await tester.pump();

        expect(NotificationRouter.instance.isHomeReady, isTrue);
        expect(NotificationRouter.instance.pendingPayload, isNull);
      },
    );

    testWidgets(
      'queues payload again after setHomeReady(false) (simulating logout)',
      (tester) async {
        await pumpAppWithAuthenticatedSession(tester);

        NotificationRouter.instance.setHomeReady(true);
        NotificationRouter.instance.setHomeReady(false);

        NotificationRouter.instance.handleRawPayload({
          'type': 'chat',
          'sender_id': '77',
          'sender_name': 'Budi',
        });
        await tester.pump();

        expect(NotificationRouter.instance.isHomeReady, isFalse);
        expect(NotificationRouter.instance.pendingPayload, isNotNull);
        expect(
          NotificationRouter.instance.pendingPayload!.type,
          NotificationRouteType.chat,
        );
        expect(NotificationRouter.instance.pendingPayload!.senderId, 77);
        expect(
          NotificationRouter.instance.navigatorKey.currentState!.canPop(),
          isFalse,
        );
      },
    );
  });
}
