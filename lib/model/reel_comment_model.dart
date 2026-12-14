import 'package:ziesocial/core/constants.dart';

class ReelCommentModel {
  final int id;
  final int reelId;
  final int userId;
  final String comment;
  final String createdAt;
  final String username;
  final String name;
  final String userAvatar;
  final String timeAgo;

  ReelCommentModel({
    required this.id,
    required this.reelId,
    required this.userId,
    required this.comment,
    required this.createdAt,
    required this.username,
    required this.name,
    required this.userAvatar,
    required this.timeAgo,
  });

  factory ReelCommentModel.fromJson(Map<String, dynamic> json) {
    final user = json['user'] is Map<String, dynamic>
        ? json['user'] as Map<String, dynamic>
        : <String, dynamic>{};
    final rawDate = json['created_at']?.toString() ?? '';

    return ReelCommentModel(
      id: _parseInt(json['id']),
      reelId: _parseInt(json['reel_id']),
      userId: _parseInt(json['user_id']),
      comment: json['comment']?.toString() ?? '',
      createdAt: rawDate,
      username: user['username']?.toString() ?? 'User',
      name: user['name']?.toString() ?? '',
      userAvatar: ApiConstants.getImageUrl(user['avatar']?.toString()),
      timeAgo: _formatDate(rawDate),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'reel_id': reelId,
      'user_id': userId,
      'comment': comment,
      'created_at': createdAt,
      'user': {
        'id': userId,
        'username': username,
        'name': name,
        'avatar': userAvatar,
      },
    };
  }

  static int _parseInt(dynamic value) {
    if (value is int) return value;
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  static String _formatDate(String? rawDate) {
    if (rawDate == null || rawDate.isEmpty) return 'Baru saja';
    try {
      final date = DateTime.parse(rawDate);
      final diff = DateTime.now().difference(date);
      if (diff.inMinutes < 1) {
        return 'Baru saja';
      } else if (diff.inMinutes < 60) {
        return '${diff.inMinutes}m';
      } else if (diff.inHours < 24) {
        return '${diff.inHours}j';
      } else if (diff.inDays < 7) {
        return '${diff.inDays}h';
      } else {
        return '${(diff.inDays / 7).floor()}mg';
      }
    } catch (_) {
      return 'Baru saja';
    }
  }
}
