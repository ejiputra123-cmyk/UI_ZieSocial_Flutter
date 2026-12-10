import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:ziesocial/core/network.dart';
import 'package:ziesocial/viewmodel/post_viewmodel.dart';
import 'package:ziesocial/viewmodel/profile_viewmodel.dart';

class _FakePaginationApiClient extends ApiClient {
  final List<String> requestedUrls = [];
  final Future<Map<String, dynamic>> Function(Uri uri) onGet;

  _FakePaginationApiClient(this.onGet);

  @override
  Future<Map<String, dynamic>> get(
    String url, {
    Map<String, String>? headers,
    Duration? timeout,
  }) async {
    requestedUrls.add(url);
    return onGet(Uri.parse(url));
  }
}

Map<String, dynamic> _postJson(int id) => {
  'id': id,
  'caption': 'Post $id',
  'image': 'uploads/posts/$id.jpg',
  'create_date': '2026-12-10 10:00:00',
  'updated_date': '2026-12-10 10:00:00',
  'author': {
    'id': 1,
    'username': 'alexandra',
    'name': 'Alexandra Chen',
    'avatar': '',
    'is_followed': false,
  },
  'like_count': 0,
  'comment_count': 0,
  'is_liked': false,
};

Map<String, dynamic> _userJson(String id, String username) => {
  'id': id,
  'username': username,
  'email': '$username@ziesocial.test',
  'name': 'User $username',
  'avatar': '',
  'bio': '',
  'followers_count': 1,
  'following_count': 1,
  'posts_count': 1,
  'is_followed': false,
};

void main() {
  test(
    'PostViewModel paginates, deduplicates on append, stops at end, and preserves posts on error',
    () async {
      var failPage2 = false;
      final api = _FakePaginationApiClient((uri) async {
        final page = uri.queryParameters['page'];
        if (page == '1') {
          return {
            'data': [_postJson(100), _postJson(99)],
            'page': 1,
            'limit': 2,
            'has_more': true,
          };
        }
        if (failPage2) {
          throw Exception('Koneksi gagal saat memuat halaman 2.');
        }
        return {
          // Include overlapping id 99 to verify deduplication
          'data': [_postJson(99), _postJson(98), _postJson(97)],
          'page': 2,
          'limit': 2,
          'has_more': false,
        };
      });

      final postVM = PostViewModel(api);

      await postVM.fetchPosts(currentUserId: 1, limit: 2);
      expect(postVM.posts.map((p) => p.id), [100, 99]);
      expect(postVM.currentPage, 1);
      expect(postVM.hasMorePosts, isTrue);

      // Simulate error on page 2 -> existing posts must stay intact
      failPage2 = true;
      await postVM.loadMorePosts(currentUserId: 1, limit: 2);
      expect(postVM.posts.map((p) => p.id), [100, 99]);
      expect(postVM.currentPage, 1);
      expect(
        postVM.loadMoreError,
        'Koneksi gagal saat memuat halaman 2.',
      );
      expect(postVM.hasMorePosts, isTrue);

      // Retry page 2 successfully -> appends 98, 97 without duplicate 99
      failPage2 = false;
      await postVM.loadMorePosts(currentUserId: 1, limit: 2);
      expect(postVM.posts.map((p) => p.id), [100, 99, 98, 97]);
      expect(postVM.currentPage, 2);
      expect(postVM.hasMorePosts, isFalse);
      expect(postVM.loadMoreError, isNull);

      // Subsequent loadMorePosts does not hit API once hasMorePosts == false
      final callsBefore = api.requestedUrls.length;
      await postVM.loadMorePosts(currentUserId: 1, limit: 2);
      expect(api.requestedUrls.length, callsBefore);
    },
  );

  test(
    'ProfileViewModel paginates users without duplicates and ignores stale loadMoreUsers after new search',
    () async {
      final slowLoadMoreCompleter = Completer<Map<String, dynamic>>();
      final api = _FakePaginationApiClient((uri) async {
        final search = uri.queryParameters['search'] ?? '';
        final page = uri.queryParameters['page'] ?? '1';

        if (search == 'a' && page == '1') {
          return {
            'data': [_userJson('2', 'alice'), _userJson('3', 'amelia')],
            'page': 1,
            'limit': 2,
            'has_more': true,
          };
        }
        if (search == 'a' && page == '2') {
          return slowLoadMoreCompleter.future;
        }
        if (search == 'b' && page == '1') {
          return {
            'data': [_userJson('10', 'bella')],
            'page': 1,
            'limit': 2,
            'has_more': true,
          };
        }
        if (search == 'b' && page == '2') {
          return {
            // Overlap id 10 + new id 11
            'data': [_userJson('10', 'bella'), _userJson('11', 'brian')],
            'page': 2,
            'limit': 2,
            'has_more': false,
          };
        }
        return {'data': [], 'page': 1, 'limit': 2, 'has_more': false};
      });

      final profileVM = ProfileViewModel(api);

      // Search 'a' page 1
      await profileVM.fetchUsers(currentUserId: 1, search: 'a', limit: 2);
      expect(profileVM.discoveredUsers.map((u) => u.id), ['2', '3']);
      expect(profileVM.hasMoreUsers, isTrue);

      // Start slow loadMoreUsers for 'a'
      final staleFuture = profileVM.loadMoreUsers(
        currentUserId: 1,
        search: 'a',
        limit: 2,
      );

      // Meanwhile user types 'b' -> new fetchUsers supersedes 'a'
      await profileVM.fetchUsers(currentUserId: 1, search: 'b', limit: 2);
      expect(profileVM.discoveredUsers.map((u) => u.id), ['10']);

      // Stale page 2 response for 'a' arrives late -> must be discarded
      slowLoadMoreCompleter.complete({
        'data': [_userJson('4', 'andy')],
        'page': 2,
        'limit': 2,
        'has_more': false,
      });
      await staleFuture;
      expect(profileVM.discoveredUsers.map((u) => u.id), ['10']);
      expect(profileVM.hasMoreUsers, isTrue);

      // Load page 2 for 'b' -> deduplicates 10 and appends 11
      await profileVM.loadMoreUsers(currentUserId: 1, search: 'b', limit: 2);
      expect(profileVM.discoveredUsers.map((u) => u.id), ['10', '11']);
      expect(profileVM.usersPage, 2);
      expect(profileVM.hasMoreUsers, isFalse);

      final callsBefore = api.requestedUrls.length;
      await profileVM.loadMoreUsers(currentUserId: 1, search: 'b', limit: 2);
      expect(api.requestedUrls.length, callsBefore);
    },
  );
}
