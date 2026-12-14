import 'package:ziesocial/core/constants.dart';

class ReelModel {
  final int id;
  final int userId;
  final String videoUrl;
  final String? thumbnailUrl;
  final String caption;
  final int? durationSeconds;
  final String? createdAt;
  final String? updatedAt;
  final String username;
  final String authorName;
  final String userAvatar;
  int likesCount;
  int commentsCount;
  bool isLiked;
  bool isAuthorFollowed;

  ReelModel({
    required this.id,
    required this.userId,
    required this.videoUrl,
    this.thumbnailUrl,
    required this.caption,
    this.durationSeconds,
    this.createdAt,
    this.updatedAt,
    required this.username,
    required this.authorName,
    required this.userAvatar,
    required this.likesCount,
    required this.commentsCount,
    this.isLiked = false,
    this.isAuthorFollowed = false,
  });

  factory ReelModel.fromJson(Map<String, dynamic> json) {
    final author = json['author'] is Map<String, dynamic>
        ? json['author'] as Map<String, dynamic>
        : <String, dynamic>{};

    final authorId = _parseInt(author['id']);
    final resolvedUserId = json['user_id'] != null
        ? _parseInt(json['user_id'])
        : authorId;

    return ReelModel(
      id: _parseInt(json['id']),
      userId: resolvedUserId,
      videoUrl: ApiConstants.getMediaUrl(json['video_url']?.toString()) ?? '',
      thumbnailUrl: ApiConstants.getMediaUrl(
        json['thumbnail_url']?.toString(),
      ),
      caption: json['caption']?.toString() ?? '',
      durationSeconds: json['duration_seconds'] != null
          ? _parseInt(json['duration_seconds'])
          : null,
      createdAt: json['created_at']?.toString(),
      updatedAt: json['updated_at']?.toString(),
      username: author['username']?.toString() ?? 'User',
      authorName: author['name']?.toString() ?? '',
      userAvatar: ApiConstants.getImageUrl(author['avatar']?.toString()),
      likesCount: _parseInt(json['like_count']),
      commentsCount: _parseInt(json['comment_count']),
      isLiked: _parseBool(json['is_liked']),
      isAuthorFollowed: _parseBool(author['is_followed']),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'user_id': userId,
      'video_url': videoUrl,
      'thumbnail_url': thumbnailUrl,
      'caption': caption,
      'duration_seconds': durationSeconds,
      'created_at': createdAt,
      'updated_at': updatedAt,
      'author': {
        'id': userId,
        'username': username,
        'name': authorName,
        'avatar': userAvatar,
        'is_followed': isAuthorFollowed,
      },
      'like_count': likesCount,
      'comment_count': commentsCount,
      'is_liked': isLiked,
    };
  }

  ReelModel copyWith({
    int? likesCount,
    int? commentsCount,
    bool? isLiked,
    bool? isAuthorFollowed,
  }) {
    return ReelModel(
      id: id,
      userId: userId,
      videoUrl: videoUrl,
      thumbnailUrl: thumbnailUrl,
      caption: caption,
      durationSeconds: durationSeconds,
      createdAt: createdAt,
      updatedAt: updatedAt,
      username: username,
      authorName: authorName,
      userAvatar: userAvatar,
      likesCount: likesCount ?? this.likesCount,
      commentsCount: commentsCount ?? this.commentsCount,
      isLiked: isLiked ?? this.isLiked,
      isAuthorFollowed: isAuthorFollowed ?? this.isAuthorFollowed,
    );
  }

  static int _parseInt(dynamic value) {
    if (value is int) return value;
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  static bool _parseBool(dynamic value) {
    if (value is bool) return value;
    return value == 1 || value == '1' || value == 'true';
  }
}
