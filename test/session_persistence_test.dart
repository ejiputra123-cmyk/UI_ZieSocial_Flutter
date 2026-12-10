import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ziesocial/core/network.dart';
import 'package:ziesocial/core/session_storage.dart';
import 'package:ziesocial/model/user_model.dart';
import 'package:ziesocial/view/home_view.dart';
import 'package:ziesocial/view/launch_view.dart';
import 'package:ziesocial/view/login_view.dart';
import 'package:ziesocial/viewmodel/chat_viewmodel.dart';
import 'package:ziesocial/viewmodel/comment_viewmodel.dart';
import 'package:ziesocial/viewmodel/create_post_viewmodel.dart';
import 'package:ziesocial/viewmodel/login_viewmodel.dart';
import 'package:ziesocial/viewmodel/post_viewmodel.dart';
import 'package:ziesocial/viewmodel/profile_viewmodel.dart';
import 'package:ziesocial/viewmodel/register_viewmodel.dart';

class _FakeSessionStorage implements SessionStorage {
  UserModel? storedUser;
  bool shouldThrowOnLoad = false;
  int clearCalls = 0;

  _FakeSessionStorage({this.storedUser});

  @override
  Future<void> saveUser(UserModel user) async {
    storedUser = user;
  }

  @override
  Future<UserModel?> loadUser() async {
    if (shouldThrowOnLoad) {
      throw Exception('Storage read error');
    }
    return storedUser;
  }

  @override
  Future<void> clear() async {
    clearCalls++;
    storedUser = null;
  }
}

class _FakeAuthApiClient extends ApiClient {
  @override
  Future<Map<String, dynamic>> get(
    String url, {
    Map<String, String>? headers,
    Duration? timeout,
  }) async {
    if (url.contains('profile/read.php')) {
      return {
        'user': _sampleUser().toJson(),
        'posts': <dynamic>[],
      };
    }
    return {'data': <dynamic>[], 'has_more': false};
  }

  @override
  Future<Map<String, dynamic>> post(
    String url, {
    Map<String, dynamic>? body,
    Map<String, String>? headers,
    Duration? timeout,
  }) async {
    if (url.contains('login.php')) {
      return {'user': _sampleUser().toJson()};
    }
    return {'status': 'ok'};
  }
}

UserModel _sampleUser({String name = 'Alexandra Chen'}) {
  return UserModel(
    id: '7',
    username: 'alexandra',
    email: 'alexandra@ziesocial.test',
    name: name,
    avatar: 'uploads/avatars/alex.jpg',
    bio: 'Product designer & photographer',
    followersCount: 120,
    followingCount: 45,
    postsCount: 9,
    isFollowed: true,
  );
}

void main() {
  test('UserModel.toJson and fromJson round-trip preserves all fields', () {
    final original = _sampleUser();
    final decoded = UserModel.fromJson(original.toJson());

    expect(decoded.id, original.id);
    expect(decoded.username, original.username);
    expect(decoded.email, original.email);
    expect(decoded.name, original.name);
    expect(decoded.avatar, original.avatar);
    expect(decoded.bio, original.bio);
    expect(decoded.followersCount, original.followersCount);
    expect(decoded.followingCount, original.followingCount);
    expect(decoded.postsCount, original.postsCount);
    expect(decoded.isFollowed, original.isFollowed);
  });

  test(
    'SharedPrefsSessionStorage saves, loads, and clears corrupt or invalid data safely',
    () async {
      SharedPreferences.setMockInitialValues({});
      final storage = SharedPrefsSessionStorage();

      expect(await storage.loadUser(), isNull);

      final user = _sampleUser();
      await storage.saveUser(user);
      final restored = await storage.loadUser();
      expect(restored, isNotNull);
      expect(restored!.id, '7');
      expect(restored.username, 'alexandra');
      expect(restored.bio, 'Product designer & photographer');

      // Corrupt JSON
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(SharedPrefsSessionStorage.sessionKey, '{broken');
      expect(await storage.loadUser(), isNull);
      expect(prefs.getString(SharedPrefsSessionStorage.sessionKey), isNull);

      // Invalid user id ('0')
      await prefs.setString(
        SharedPrefsSessionStorage.sessionKey,
        '{"id":"0","username":"bad"}',
      );
      expect(await storage.loadUser(), isNull);
      expect(prefs.getString(SharedPrefsSessionStorage.sessionKey), isNull);
    },
  );

  test(
    'LoginViewModel persists on login/updateUser, restores session, handles errors, and clears on logout',
    () async {
      final api = _FakeAuthApiClient();
      final storage = _FakeSessionStorage();

      // Login saves user to storage
      final loginVM = LoginViewModel(api, sessionStorage: storage);
      final ok = await loginVM.login(
        email: 'alexandra@ziesocial.test',
        password: 'secret',
      );
      expect(ok, isTrue);
      expect(storage.storedUser?.id, '7');

      // Fresh ViewModel restores session
      final restoredVM = LoginViewModel(api, sessionStorage: storage);
      expect(await restoredVM.restoreSession(), isTrue);
      expect(restoredVM.user?.username, 'alexandra');

      // updateUser updates persisted user
      final renamed = _sampleUser(name: 'Alexandra Tan');
      restoredVM.updateUser(renamed);
      await Future<void>.delayed(Duration.zero);
      expect(storage.storedUser?.name, 'Alexandra Tan');

      // logout clears user and storage
      await restoredVM.logout();
      expect(restoredVM.user, isNull);
      expect(storage.storedUser, isNull);
      expect(storage.clearCalls, 1);

      // restoreSession handles storage exception gracefully
      final brokenStorage = _FakeSessionStorage()..shouldThrowOnLoad = true;
      final brokenVM = LoginViewModel(api, sessionStorage: brokenStorage);
      expect(await brokenVM.restoreSession(), isFalse);
      expect(brokenVM.user, isNull);
    },
  );

  Widget buildLaunchHarness({required SessionStorage storage}) {
    final api = _FakeAuthApiClient();
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(
          create: (_) => LoginViewModel(api, sessionStorage: storage),
        ),
        ChangeNotifierProvider(create: (_) => RegisterViewModel(api)),
        ChangeNotifierProvider(create: (_) => CreatePostViewModel(api)),
        ChangeNotifierProvider(create: (_) => PostViewModel(api)),
        ChangeNotifierProvider(create: (_) => CommentViewModel(api)),
        ChangeNotifierProvider(create: (_) => ProfileViewModel(api)),
        ChangeNotifierProvider(create: (_) => ChatViewModel(api)),
      ],
      child: const MediaQuery(
        data: MediaQueryData(disableAnimations: true),
        child: MaterialApp(home: LaunchView()),
      ),
    );
  }

  testWidgets(
    'LaunchView routes to HomeView when valid session exists',
    (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final storage = _FakeSessionStorage(storedUser: _sampleUser());
      await tester.pumpWidget(buildLaunchHarness(storage: storage));

      expect(find.text('ziesocial'), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();

      expect(find.byType(HomeView), findsOneWidget);
      expect(find.byType(LoginView), findsNothing);
    },
  );

  testWidgets(
    'LaunchView routes to LoginView when session storage is empty',
    (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final storage = _FakeSessionStorage(storedUser: null);
      await tester.pumpWidget(buildLaunchHarness(storage: storage));

      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();

      expect(find.byType(LoginView), findsOneWidget);
      expect(find.byType(HomeView), findsNothing);
    },
  );
}
