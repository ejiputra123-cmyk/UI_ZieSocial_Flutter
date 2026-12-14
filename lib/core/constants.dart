// ziesocial/flutter/ziesocial/lib/core/constants.dart
class ApiConstants {
  static const String _defaultBaseUrl =
      'https://giver-suds-identity.ngrok-free.dev/ziesocial';
  static const String _rawBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: _defaultBaseUrl,
  );

  static String get baseUrl => normalizeBaseUrl(_rawBaseUrl);

  static String normalizeBaseUrl(String url) {
    final normalized = url.trim().replaceFirst(RegExp(r'/+$'), '');
    return normalized.isEmpty ? _defaultBaseUrl : normalized;
  }

  static String get apiBaseUrl => '$baseUrl/api';

  static String get login => '$apiBaseUrl/auth/login.php';
  static String get logout => '$apiBaseUrl/auth/logout.php';
  static String get register => '$apiBaseUrl/auth/register.php';
  static String get updateFcmToken => '$apiBaseUrl/auth/update_fcm_token.php';
  static String get createPost => '$apiBaseUrl/posts/create.php';
  static String get updatePost => '$apiBaseUrl/posts/update.php';
  static String get deletePost => '$apiBaseUrl/posts/delete.php';
  static String get readPosts => '$apiBaseUrl/posts/read.php';
  static String get toggleLike => '$apiBaseUrl/likes/toggle.php';
  static String get readComments => '$apiBaseUrl/comments/read.php';
  static String get createComment => '$apiBaseUrl/comments/create.php';
  static String get updateComment => '$apiBaseUrl/comments/update.php';
  static String get deleteComment => '$apiBaseUrl/comments/delete.php';

  // Endpoint Profile & Follow
  static String get readProfile => '$apiBaseUrl/profile/read.php';
  static String get updateProfile => '$apiBaseUrl/profile/update.php';
  static String get checkUsername => '$apiBaseUrl/profile/check_username.php';
  static String get toggleFollow => '$apiBaseUrl/follows/toggle.php';
  static String get readUsers => '$apiBaseUrl/users/read.php';

  // Endpoint Message / Chat
  static String get readInbox => '$apiBaseUrl/messages/inbox.php';
  static String get readMessages => '$apiBaseUrl/messages/read.php';
  static String get createMessage => '$apiBaseUrl/messages/create.php';
  static String get typing => '$apiBaseUrl/messages/typing.php';
  static String get pusherAuth => '$apiBaseUrl/messages/pusher_auth.php';

  // Endpoint Reels
  static String get readReels => '$apiBaseUrl/reels/read.php';
  static String get createReel => '$apiBaseUrl/reels/create.php';
  static String get deleteReel => '$apiBaseUrl/reels/delete.php';
  static String get toggleReelLike => '$apiBaseUrl/reels/toggle_like.php';
  static String get readReelComments => '$apiBaseUrl/reels/comments_read.php';
  static String get createReelComment =>
      '$apiBaseUrl/reels/comments_create.php';
  static String get deleteReelComment =>
      '$apiBaseUrl/reels/comments_delete.php';

  static String? getMediaUrl(String? relativePath) {
    if (relativePath == null) return null;
    final trimmed = relativePath.trim();
    if (trimmed.isEmpty) return null;
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return trimmed;
    }
    final cleaned = trimmed.replaceFirst(RegExp(r'^/+'), '');
    if (cleaned.isEmpty) return null;
    return '$baseUrl/$cleaned';
  }

  static String getImageUrl(String? relativePath) {
    return getMediaUrl(relativePath) ??
        'https://picsum.photos/seed/placeholder/600/600';
  }
}
