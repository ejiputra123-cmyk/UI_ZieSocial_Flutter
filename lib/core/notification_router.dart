import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:ziesocial/core/constants.dart';
import 'package:ziesocial/view/chat_room_view.dart';
import 'package:ziesocial/view/profile_view.dart';
import 'package:ziesocial/viewmodel/login_viewmodel.dart';
import 'package:ziesocial/viewmodel/post_viewmodel.dart';

enum NotificationRouteType { chat, newPost, like, comment, follow, unknown }

class NotificationPayload {
  final NotificationRouteType type;
  final int? senderId;
  final String senderName;
  final String senderAvatar;
  final int? postId;
  final int? followerId;
  final int? actorId;

  const NotificationPayload({
    required this.type,
    this.senderId,
    this.senderName = '',
    this.senderAvatar = '',
    this.postId,
    this.followerId,
    this.actorId,
  });

  factory NotificationPayload.fromMap(Map<String, dynamic> data) {
    final rawType = data['type']?.toString().trim().toLowerCase() ?? '';
    final type = switch (rawType) {
      'chat' => NotificationRouteType.chat,
      'new_post' => NotificationRouteType.newPost,
      'like' => NotificationRouteType.like,
      'comment' => NotificationRouteType.comment,
      'follow' => NotificationRouteType.follow,
      _ => NotificationRouteType.unknown,
    };

    return NotificationPayload(
      type: type,
      senderId: _parsePositiveInt(data['sender_id'] ?? data['actor_id']),
      senderName:
          data['sender_name']?.toString().trim() ??
          data['actor_name']?.toString().trim() ??
          '',
      senderAvatar: data['sender_avatar']?.toString().trim() ?? '',
      postId: _parsePositiveInt(data['post_id']),
      followerId: _parsePositiveInt(data['follower_id'] ?? data['actor_id']),
      actorId: _parsePositiveInt(data['actor_id']),
    );
  }

  static int? _parsePositiveInt(dynamic value) {
    if (value == null) return null;
    final parsed = value is int ? value : int.tryParse(value.toString().trim());
    if (parsed == null || parsed <= 0) return null;
    return parsed;
  }

  bool get isValid {
    return switch (type) {
      NotificationRouteType.chat => senderId != null,
      NotificationRouteType.follow => (followerId ?? actorId) != null,
      NotificationRouteType.newPost ||
      NotificationRouteType.like ||
      NotificationRouteType.comment => true,
      NotificationRouteType.unknown => false,
    };
  }

  /// Suppress local popup jika user sedang membuka ChatRoomView yang sama
  bool shouldSuppressInForeground({int? activeChatTargetId}) {
    return type == NotificationRouteType.chat &&
        activeChatTargetId != null &&
        senderId != null &&
        senderId == activeChatTargetId;
  }
}

class NotificationRouter {
  NotificationRouter._();

  static final NotificationRouter instance = NotificationRouter._();

  final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

  NotificationPayload? _pendingPayload;
  bool _isHomeReady = false;

  NotificationPayload? get pendingPayload => _pendingPayload;
  bool get isHomeReady => _isHomeReady;

  void setHomeReady(bool ready) {
    _isHomeReady = ready;
  }

  void handleRawPayload(Map<String, dynamic> data) {
    final payload = NotificationPayload.fromMap(data);
    if (!payload.isValid) return;

    final context = navigatorKey.currentContext;
    if (!_isHomeReady || context == null || !_isSessionReady(context)) {
      _pendingPayload = payload;
      return;
    }

    _navigate(context, payload);
  }

  /// Dipanggil saat HomeView siap setelah user login untuk memproses
  /// notifikasi yang membuka aplikasi dari kondisi terminated.
  void consumePendingIfReady() {
    final payload = _pendingPayload;
    if (payload == null) return;

    final context = navigatorKey.currentContext;
    if (!_isHomeReady || context == null || !_isSessionReady(context)) return;

    _pendingPayload = null;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final activeContext = navigatorKey.currentContext;
      if (_isHomeReady &&
          activeContext != null &&
          _isSessionReady(activeContext)) {
        _navigate(activeContext, payload);
      }
    });
  }

  void clearPending() {
    _pendingPayload = null;
  }

  bool _isSessionReady(BuildContext context) {
    try {
      return context.read<LoginViewModel>().user != null;
    } catch (_) {
      return false;
    }
  }

  void _navigate(BuildContext context, NotificationPayload payload) {
    final navigator = navigatorKey.currentState;
    if (navigator == null) return;

    switch (payload.type) {
      case NotificationRouteType.chat:
        final targetId = payload.senderId;
        if (targetId == null) return;
        navigator.push(
          MaterialPageRoute(
            builder: (_) => ChatRoomView(
              targetUserId: targetId,
              targetUserName: payload.senderName.isNotEmpty
                  ? payload.senderName
                  : 'Pengguna',
              targetUserAvatar: ApiConstants.getImageUrl(payload.senderAvatar),
            ),
          ),
        );
      case NotificationRouteType.follow:
        final targetUserId = payload.followerId ?? payload.actorId;
        if (targetUserId == null) return;
        navigator.push(
          MaterialPageRoute(
            builder: (_) => ProfileView(userId: targetUserId),
          ),
        );
      case NotificationRouteType.newPost:
      case NotificationRouteType.like:
      case NotificationRouteType.comment:
        navigator.popUntil((route) => route.isFirst);
        try {
          final user = context.read<LoginViewModel>().user;
          final userId = user != null ? int.tryParse(user.id) : null;
          context.read<PostViewModel>().fetchPosts(currentUserId: userId);
        } catch (_) {}
      case NotificationRouteType.unknown:
        break;
    }
  }
}
