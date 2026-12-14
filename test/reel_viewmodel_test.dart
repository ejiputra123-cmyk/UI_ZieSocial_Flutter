import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ziesocial/core/network.dart';
import 'package:ziesocial/viewmodel/create_reel_viewmodel.dart';
import 'package:ziesocial/viewmodel/reel_viewmodel.dart';

Map<String, dynamic> _sampleReelJson(int id, {int likeCount = 5, bool isLiked = false}) {
  return {
    'id': id,
    'user_id': 1,
    'video_url': 'uploads/reels/reel_$id.mp4',
    'thumbnail_url': null,
    'caption': 'Reel $id',
    'duration_seconds': 15,
    'created_at': '2026-12-14 08:00:00',
    'updated_at': '2026-12-14 08:00:00',
    'author': {
      'id': 1,
      'username': 'zie',
      'name': 'Zie',
      'avatar': null,
      'is_followed': false,
    },
    'like_count': likeCount,
    'comment_count': 0,
    'is_liked': isLiked,
  };
}

void main() {
  group('ReelViewModel', () {
    test('fetchReels and loadMoreReels paginate and deduplicate', () async {
      final client = MockClient((request) async {
        final page = request.url.queryParameters['page'];
        if (page == '1') {
          return http.Response(
            jsonEncode({
              'data': [_sampleReelJson(1), _sampleReelJson(2)],
              'page': 1,
              'limit': 10,
              'has_more': true,
            }),
            200,
          );
        }
        return http.Response(
          jsonEncode({
            'data': [_sampleReelJson(2), _sampleReelJson(3)],
            'page': 2,
            'limit': 10,
            'has_more': false,
          }),
          200,
        );
      });

      final vm = ReelViewModel(ApiClient(client: client));
      await vm.fetchReels();
      expect(vm.reels.map((r) => r.id), [1, 2]);
      expect(vm.hasMoreReels, isTrue);

      await vm.loadMoreReels();
      expect(vm.reels.map((r) => r.id), [1, 2, 3]);
      expect(vm.hasMoreReels, isFalse);
    });

    test('toggleLike updates optimistically and rolls back on error', () async {
      bool failToggle = false;
      final client = MockClient((request) async {
        if (request.url.path.endsWith('read.php')) {
          return http.Response(
            jsonEncode({
              'data': [_sampleReelJson(1, likeCount: 5, isLiked: false)],
              'page': 1,
              'limit': 10,
              'has_more': false,
            }),
            200,
          );
        }
        if (failToggle) {
          return http.Response(jsonEncode({'message': 'Server error'}), 500);
        }
        return http.Response(
          jsonEncode({'status': 'liked', 'is_liked': true, 'like_count': 6}),
          200,
        );
      });

      final vm = ReelViewModel(ApiClient(client: client));
      await vm.fetchReels();

      await vm.toggleLike(1);
      expect(vm.reels.first.isLiked, isTrue);
      expect(vm.reels.first.likesCount, 6);

      failToggle = true;
      await vm.toggleLike(1);
      expect(vm.reels.first.isLiked, isTrue);
      expect(vm.reels.first.likesCount, 6);
    });

    test('deleteReel removes reel on success', () async {
      final client = MockClient((request) async {
        if (request.url.path.endsWith('read.php')) {
          return http.Response(
            jsonEncode({
              'data': [_sampleReelJson(10)],
              'page': 1,
              'limit': 10,
              'has_more': false,
            }),
            200,
          );
        }
        return http.Response(jsonEncode({'status': 'success'}), 200);
      });

      final vm = ReelViewModel(ApiClient(client: client));
      await vm.fetchReels();
      expect(vm.reels.length, 1);

      final deleted = await vm.deleteReel(10);
      expect(deleted, isTrue);
      expect(vm.reels, isEmpty);
    });
  });

  group('CreateReelViewModel.validateVideo', () {
    test('accepts mp4/mov within 50MB and 60s, rejects invalid inputs', () {
      expect(
        CreateReelViewModel.validateVideo(
          filePath: '/tmp/clip.mp4',
          fileSizeBytes: 1024 * 1024,
          durationSeconds: 30,
        ),
        isNull,
      );
      expect(
        CreateReelViewModel.validateVideo(
          filePath: '/tmp/clip.MOV',
          fileSizeBytes: 50 * 1024 * 1024,
          durationSeconds: 60,
        ),
        isNull,
      );
      expect(
        CreateReelViewModel.validateVideo(
          filePath: '/tmp/clip.avi',
          fileSizeBytes: 1024,
          durationSeconds: 10,
        ),
        isNotNull,
      );
      expect(
        CreateReelViewModel.validateVideo(
          filePath: '/tmp/clip.mp4',
          fileSizeBytes: (50 * 1024 * 1024) + 1,
          durationSeconds: 10,
        ),
        isNotNull,
      );
      expect(
        CreateReelViewModel.validateVideo(
          filePath: '/tmp/clip.mp4',
          fileSizeBytes: 1024,
          durationSeconds: 61,
        ),
        isNotNull,
      );
    });
  });
}
