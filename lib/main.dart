import 'dart:async';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:ziesocial/core/app_colors.dart';
import 'package:ziesocial/core/network.dart';
import 'package:ziesocial/core/notification_router.dart';
import 'package:ziesocial/core/notifications_service.dart';
import 'package:ziesocial/core/session_storage.dart';
import 'package:ziesocial/view/launch_view.dart';
import 'package:ziesocial/view/login_view.dart';
import 'package:ziesocial/viewmodel/chat_viewmodel.dart';
import 'package:ziesocial/viewmodel/comment_viewmodel.dart';
import 'package:ziesocial/viewmodel/create_post_viewmodel.dart';
import 'package:ziesocial/viewmodel/create_reel_viewmodel.dart';
import 'package:ziesocial/viewmodel/login_viewmodel.dart';
import 'package:ziesocial/viewmodel/post_viewmodel.dart';
import 'package:ziesocial/viewmodel/profile_viewmodel.dart';
import 'package:ziesocial/viewmodel/reel_comment_viewmodel.dart';
import 'package:ziesocial/viewmodel/reel_viewmodel.dart';
import 'package:ziesocial/viewmodel/register_viewmodel.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final apiClient = ApiClient();
  NotificationService.instance.configureApiClient(apiClient);

  try {
    await Firebase.initializeApp();
    FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
    NotificationService.instance.onNotificationTap =
        NotificationRouter.instance.handleRawPayload;
    // Non-blocking agar launch animation tampil di frame pertama tanpa tertahan inisialisasi
    unawaited(NotificationService.instance.initialize());
  } catch (e) {
    debugPrint('Firebase Init Error: $e');
  }

  final loginViewModel = LoginViewModel(
    apiClient,
    sessionStorage: SharedPrefsSessionStorage(),
  );
  final profileViewModel = ProfileViewModel(apiClient);
  final chatViewModel = ChatViewModel(apiClient);

  bool isHandlingUnauthorized = false;
  apiClient.onUnauthorized = () {
    if (isHandlingUnauthorized) return;
    isHandlingUnauthorized = true;
    unawaited(() async {
      try {
        await NotificationService.instance.clearTokenFromServer(
          null,
          callServer: false,
        );
        NotificationRouter.instance.setHomeReady(false);
        NotificationRouter.instance.clearPending();
        await chatViewModel.disconnectPusher();
        profileViewModel.reset();
        await loginViewModel.logout(callServer: false);

        NotificationRouter.instance.navigatorKey.currentState
            ?.pushAndRemoveUntil(
              MaterialPageRoute(builder: (_) => const LoginView()),
              (_) => false,
            );
      } finally {
        isHandlingUnauthorized = false;
      }
    }());
  };

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: loginViewModel),
        ChangeNotifierProvider(create: (_) => RegisterViewModel(apiClient)),
        ChangeNotifierProvider(create: (_) => CreatePostViewModel(apiClient)),
        ChangeNotifierProvider(create: (_) => PostViewModel(apiClient)),
        ChangeNotifierProvider(create: (_) => CommentViewModel(apiClient)),
        ChangeNotifierProvider(create: (_) => ReelViewModel(apiClient)),
        ChangeNotifierProvider(create: (_) => ReelCommentViewModel(apiClient)),
        ChangeNotifierProvider(create: (_) => CreateReelViewModel(apiClient)),
        ChangeNotifierProvider.value(value: profileViewModel),
        ChangeNotifierProvider.value(value: chatViewModel),
      ],
      child: const MyApp(),
    ),
  );
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'ZieSocial',
      navigatorKey: NotificationRouter.instance.navigatorKey,
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        scaffoldBackgroundColor: AppColors.surface,
        colorScheme: ColorScheme.fromSeed(seedColor: AppColors.primary),
      ),
      home: const LaunchView(),
    );
  }
}
