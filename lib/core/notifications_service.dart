import 'dart:async';
import 'dart:convert';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:ziesocial/core/constants.dart';
import 'package:ziesocial/core/network.dart';
import 'package:ziesocial/core/notification_router.dart';

/// Top-level background handler wajib beranotasi `@pragma('vm:entry-point')`
/// agar tidak dihapus oleh Dart tree-shaker saat release build.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp();
    }
  } catch (e) {
    debugPrint('FCM Background Init Error: $e');
  }
  debugPrint('FCM Background Message: ${message.messageId}');
}

class NotificationService {
  NotificationService._();

  static final NotificationService instance = NotificationService._();

  FirebaseMessaging get _messaging => FirebaseMessaging.instance;
  final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();
  ApiClient _apiClient = ApiClient();

  /// Hubungkan instance ApiClient utama agar request FCM membawa Bearer token.
  void configureApiClient(ApiClient apiClient) {
    _apiClient = apiClient;
  }

  static const AndroidNotificationChannel _messagesChannel =
      AndroidNotificationChannel(
        'ziesocial_messages',
        'Direct Messages',
        description: 'Notifikasi pesan masuk langsung di ZieSocial',
        importance: Importance.max,
        playSound: true,
        enableVibration: true,
      );

  static const AndroidNotificationChannel _activityChannel =
      AndroidNotificationChannel(
        'ziesocial_activity',
        'Aktivitas & Postingan',
        description: 'Notifikasi postingan baru, suka, komentar, dan pengikut',
        importance: Importance.high,
        playSound: true,
        enableVibration: true,
      );

  static const AndroidNotificationChannel _defaultChannel =
      AndroidNotificationChannel(
        'ziesocial_high_importance',
        'ZieSocial Notifications',
        description: 'Notifikasi umum ZieSocial',
        importance: Importance.max,
        playSound: true,
        enableVibration: true,
      );

  bool _isInitialized = false;
  Future<void>? _initFuture;
  int? _syncedUserId;
  int? _activeChatTargetId;
  StreamSubscription<String>? _tokenRefreshSub;
  StreamSubscription<RemoteMessage>? _onMessageSub;
  StreamSubscription<RemoteMessage>? _onMessageOpenedAppSub;

  /// Callback saat user mengetuk notifikasi (menerima payload data Map)
  void Function(Map<String, dynamic> data)? onNotificationTap;

  int? get activeChatTargetId => _activeChatTargetId;

  /// Catat target user ID yang sedang dibuka di ChatRoomView untuk foreground suppression
  void setActiveChatTarget(int? targetUserId) {
    _activeChatTargetId = targetUserId;
  }

  Future<void> initialize() {
    if (_isInitialized) return Future.value();
    final inFlight = _initFuture;
    if (inFlight != null) return inFlight;

    final future = _performInitialize();
    _initFuture = future;
    return future;
  }

  Future<void> _performInitialize() async {
    try {
      // 1. Inisialisasi Flutter Local Notifications (Android only)
      const androidSettings = AndroidInitializationSettings(
        '@mipmap/ic_launcher',
      );
      const initSettings = InitializationSettings(android: androidSettings);

      await _localNotifications.initialize(
        settings: initSettings,
        onDidReceiveNotificationResponse: (NotificationResponse response) {
          final payload = response.payload;
          if (payload != null && payload.isNotEmpty) {
            try {
              final data = Map<String, dynamic>.from(jsonDecode(payload));
              onNotificationTap?.call(data);
            } catch (e) {
              debugPrint('Notification payload parse error: $e');
            }
          }
        },
      );

      // 2. Daftarkan Notification Channels di Android (tanpa memblokir dengan dialog izin)
      final androidPlugin = _localNotifications
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      await androidPlugin?.createNotificationChannel(_messagesChannel);
      await androidPlugin?.createNotificationChannel(_activityChannel);
      await androidPlugin?.createNotificationChannel(_defaultChannel);

      // 3. Listener notifikasi saat aplikasi sedang terbuka (Foreground)
      await _onMessageSub?.cancel();
      _onMessageSub = FirebaseMessaging.onMessage.listen((
        RemoteMessage message,
      ) {
        _showForegroundNotification(message);
      });

      // 4. Listener saat user mengetuk notifikasi dari kondisi Background
      await _onMessageOpenedAppSub?.cancel();
      _onMessageOpenedAppSub = FirebaseMessaging.onMessageOpenedApp.listen((
        RemoteMessage message,
      ) {
        if (message.data.isNotEmpty) {
          onNotificationTap?.call(message.data);
        }
      });

      // 5. Cek apakah aplikasi dibuka dari notifikasi saat kondisi Terminated
      final initialMessage = await _messaging.getInitialMessage();
      if (initialMessage != null && initialMessage.data.isNotEmpty) {
        onNotificationTap?.call(initialMessage.data);
      } else {
        final launchDetails = await _localNotifications
            .getNotificationAppLaunchDetails();
        if (launchDetails?.didNotificationLaunchApp == true) {
          final payload = launchDetails?.notificationResponse?.payload;
          if (payload != null && payload.isNotEmpty) {
            try {
              final data = Map<String, dynamic>.from(jsonDecode(payload));
              onNotificationTap?.call(data);
            } catch (e) {
              debugPrint('Launch notification payload parse error: $e');
            }
          }
        }
      }

      _isInitialized = true;
    } catch (e) {
      debugPrint('NotificationService Initialize Error: $e');
    } finally {
      _initFuture = null;
    }
  }

  /// Minta runtime permission notifikasi Android 13+ setelah UI siap.
  Future<void> requestNotificationPermission() async {
    try {
      final androidPlugin = _localNotifications
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      await androidPlugin?.requestNotificationsPermission();
    } catch (e) {
      debugPrint('Notification permission request error: $e');
    }
  }

  Future<void> _showForegroundNotification(RemoteMessage message) async {
    final parsed = NotificationPayload.fromMap(message.data);

    // Smart Foreground Suppression: jangan tampilkan popup jika sedang di ChatRoom yang sama
    if (parsed.shouldSuppressInForeground(
      activeChatTargetId: _activeChatTargetId,
    )) {
      return;
    }

    final notification = message.notification;
    final title = notification?.title ?? message.data['title']?.toString();
    final body = notification?.body ?? message.data['body']?.toString();

    if (title == null && body == null) return;

    final channel = switch (parsed.type) {
      NotificationRouteType.chat => _messagesChannel,
      NotificationRouteType.unknown => _defaultChannel,
      _ => _activityChannel,
    };

    final notificationDetails = NotificationDetails(
      android: AndroidNotificationDetails(
        channel.id,
        channel.name,
        channelDescription: channel.description,
        importance: channel.importance,
        priority: Priority.high,
        icon: '@mipmap/ic_launcher',
      ),
    );

    final notificationId =
        message.hashCode ^ DateTime.now().millisecondsSinceEpoch;

    try {
      await _localNotifications.show(
        id: notificationId & 0x7FFFFFFF,
        title: title ?? 'ZieSocial',
        body: body ?? '',
        notificationDetails: notificationDetails,
        payload: message.data.isNotEmpty ? jsonEncode(message.data) : null,
      );
    } catch (e) {
      debugPrint('Foreground Notification Show Error: $e');
    }
  }

  /// Daftarkan perangkat ke FCM dan kirim token terbaru ke backend PHP.
  Future<void> syncTokenToServer(int userId) async {
    if (Firebase.apps.isEmpty) return;
    _syncedUserId = userId;
    try {
      await _tokenRefreshSub?.cancel();
      // Backend PHP (FcmHelper.php) mengirim push via FCM HTTP v1 field "token".
      // ignore: deprecated_member_use
      _tokenRefreshSub = _messaging.onTokenRefresh.listen((newToken) {
        final activeUserId = _syncedUserId;
        if (activeUserId != null && newToken.isNotEmpty) {
          _sendToken(userId: activeUserId, token: newToken);
        }
      });
      // ignore: deprecated_member_use
      final token = await _messaging.getToken();
      if (token != null && token.isNotEmpty && _syncedUserId == userId) {
        await _sendToken(userId: userId, token: token);
      }
    } catch (e) {
      debugPrint('FCM Sync Token Error: $e');
    }
  }

  /// Hapus FCM token user di server & cabut token lokal saat logout / 401.
  Future<void> clearTokenFromServer(
    int? userId, {
    bool callServer = true,
  }) async {
    final targetUserId = userId ?? _syncedUserId;
    _syncedUserId = null;
    _activeChatTargetId = null;
    await _tokenRefreshSub?.cancel();
    _tokenRefreshSub = null;

    if (Firebase.apps.isEmpty) return;

    if (callServer && targetUserId != null) {
      try {
        await _sendToken(userId: targetUserId, token: '');
      } catch (e) {
        debugPrint('FCM Clear Token Error: $e');
      }
    }

    try {
      // ignore: deprecated_member_use
      await _messaging.deleteToken();
    } catch (e) {
      debugPrint('FCM Delete Token Error: $e');
    }
  }

  Future<void> _sendToken({required int userId, required String token}) async {
    try {
      await _apiClient.post(
        ApiConstants.updateFcmToken,
        body: {'user_id': userId, 'fcm_token': token},
      );
    } catch (e) {
      debugPrint('Update FCM Token API Error: $e');
    }
  }
}
