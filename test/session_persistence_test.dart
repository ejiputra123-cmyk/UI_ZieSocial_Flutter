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
  AuthSession? storedSession;
  bool shouldThrowOnLoad = false;
  int clearCalls = 0;

  _FakeSessionStorage({this.storedSession});

  @override
  Future<void> saveSession(AuthSession session) async {
    storedSession = session;
  }

  @override
  Future<AuthSession?> loadSession() async {
    if (shouldThrowOnLoad) {
      throw Exception('Storage read error');
    }
    return storedSession;
  }

  @override
  Future<void> clear() async {
    clearCalls++;
    storedSession = null;
  }
}

class _FakeAuthApiClient extends ApiClient {
  final List<String> postUrls = [];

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
    postUrls.add(url);
    if (url.contains('login.php')) {
      return {
        'token': 'token-from-server-abc',
        'user': _sampleUser().toJson(),
      };
    }
    return {'status': 'success'};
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
    'SharedPrefsSessionStorage saves, loads user+token, clears corrupt JSON, and migrates legacy tokenless session',
    () async {
      SharedPreferences.setMockInitialValues({});
      final storage = SharedPrefsSessionStorage();

      expect(await storage.loadSession(), isNull);

      final user = _sampleUser();
      await storage.saveSession(AuthSession(user: user, token: 'tok-xyz'));
      final restored = await storage.loadSession();
      expect(restored, isNotNull);
      expect(restored!.token, 'tok-xyz');
      expect(restored.user.id, '7');
      expect(restored.user.username, 'alexandra');
      expect(restored.user.bio, 'Product designer & photographer');

      // Legacy session format (without token wrapper) -> cleared & returns null
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        SharedPrefsSessionStorage.sessionKey,
        '{"id":"7","username":"alexandra"}',
      );
      expect(await storage.loadSession(), isNull);
      expect(prefs.getString(SharedPrefsSessionStorage.sessionKey), isNull);

      // Corrupt JSON
      await prefs.setString(SharedPrefsSessionStorage.sessionKey, '{broken');
      expect(await storage.loadSession(), isNull);
      expect(prefs.getString(SharedPrefsSessionStorage.sessionKey), isNull);

      // Invalid user id ('0') even with token
      await prefs.setString(
        SharedPrefsSessionStorage.sessionKey,
        '{"token":"tok","user":{"id":"0","username":"bad"}}',
      );
      expect(await storage.loadSession(), isNull);
      expect(prefs.getString(SharedPrefsSessionStorage.sessionKey), isNull);
    },
  );

  test(
    'LoginViewModel sets authToken on login/restoreSession, preserves token on updateUser, and clears on logout',
    () async {
      final api = _FakeAuthApiClient();
      final storage = _FakeSessionStorage();

      // Login sets token on ApiClient and saves AuthSession
      final loginVM = LoginViewModel(api, sessionStorage: storage);
      final ok = await loginVM.login(
        email: 'alexandra@ziesocial.test',
        password: 'secret',
      );
      expect(ok, isTrue);
      expect(api.authToken, 'token-from-server-abc');
      expect(storage.storedSession?.token, 'token-from-server-abc');
      expect(storage.storedSession?.user.id, '7');

      // Fresh ApiClient + LoginViewModel restores user and Bearer token
      final freshApi = _FakeAuthApiClient();
      final restoredVM = LoginViewModel(freshApi, sessionStorage: storage);
      expect(await restoredVM.restoreSession(), isTrue);
      expect(restoredVM.user?.username, 'alexandra');
      expect(restoredVM.token, 'token-from-server-abc');
      expect(freshApi.authToken, 'token-from-server-abc');

      // updateUser preserves token while updating user fields
      final renamed = _sampleUser(name: 'Alexandra Tan');
      restoredVM.updateUser(renamed);
      await Future<void>.delayed(Duration.zero);
      expect(storage.storedSession?.user.name, 'Alexandra Tan');
      expect(storage.storedSession?.token, 'token-from-server-abc');

      // logout calls server logout, clears ApiClient token, user, and storage
      await restoredVM.logout();
      expect(freshApi.postUrls.any((u) => u.contains('logout.php')), isTrue);
      expect(freshApi.authToken, isNull);
      expect(restoredVM.user, isNull);
      expect(restoredVM.token, isNull);
      expect(storage.storedSession, isNull);
      expect(storage.clearCalls, 1);

      // restoreSession handles storage exception gracefully
      final brokenStorage = _FakeSessionStorage()..shouldThrowOnLoad = true;
      final brokenVM = LoginViewModel(freshApi, sessionStorage: brokenStorage);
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
    'LaunchView routes to HomeView when valid AuthSession exists',
    (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final storage = _FakeSessionStorage(
        storedSession: AuthSession(user: _sampleUser(), token: 'valid-tok'),
      );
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

      final storage = _FakeSessionStorage(storedSession: null);
      await tester.pumpWidget(buildLaunchHarness(storage: storage));

      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();

      expect(find.byType(LoginView), findsOneWidget);
      expect(find.byType(HomeView), findsNothing);
    },
  );
}
