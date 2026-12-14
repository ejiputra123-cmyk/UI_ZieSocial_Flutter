import 'package:flutter_test/flutter_test.dart';
import 'package:ziesocial/core/constants.dart';
import 'package:ziesocial/model/reel_comment_model.dart';
import 'package:ziesocial/model/reel_model.dart';

void main() {
  group('ReelModel', () {
    test('fromJson parses author, counts, flags, and media URLs', () {
      final reel = ReelModel.fromJson({
        'id': '42',
        'user_id': 7,
        'video_url': 'uploads/reels/reel_1.mp4',
        'thumbnail_url': 'uploads/reels/thumbnails/thumb_1.jpg',
        'caption': 'Sunset ride',
        'duration_seconds': '18',
        'created_at': '2026-12-14 08:00:00',
        'updated_at': '2026-12-14 08:00:00',
        'author': {
          'id': 7,
          'username': 'ziedev',
          'name': 'Zie Dev',
          'avatar': 'uploads/avatars/a.jpg',
          'is_followed': 1,
        },
        'like_count': 12,
        'comment_count': 3,
        'is_liked': true,
      });

      expect(reel.id, 42);
      expect(reel.userId, 7);
      expect(reel.videoUrl, '${ApiConstants.baseUrl}/uploads/reels/reel_1.mp4');
      expect(
        reel.thumbnailUrl,
        '${ApiConstants.baseUrl}/uploads/reels/thumbnails/thumb_1.jpg',
      );
      expect(reel.caption, 'Sunset ride');
      expect(reel.durationSeconds, 18);
      expect(reel.username, 'ziedev');
      expect(reel.authorName, 'Zie Dev');
      expect(reel.likesCount, 12);
      expect(reel.commentsCount, 3);
      expect(reel.isLiked, isTrue);
      expect(reel.isAuthorFollowed, isTrue);

      final roundTrip = reel.toJson();
      expect(roundTrip['id'], 42);
      expect(roundTrip['like_count'], 12);
    });
  });

  group('ReelCommentModel', () {
    test('fromJson and toJson serialize fields accurately', () {
      final comment = ReelCommentModel.fromJson({
        'id': 9,
        'reel_id': '42',
        'user_id': 5,
        'comment': 'Keren banget!',
        'created_at': '2026-12-14 08:10:00',
        'user': {
          'id': 5,
          'username': 'alice',
          'name': 'Alice',
          'avatar': null,
        },
      });

      expect(comment.id, 9);
      expect(comment.reelId, 42);
      expect(comment.userId, 5);
      expect(comment.comment, 'Keren banget!');
      expect(comment.username, 'alice');
      expect(comment.toJson()['comment'], 'Keren banget!');
    });
  });
}
