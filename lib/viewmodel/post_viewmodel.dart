// ziesocial/flutter/ziesocial/lib/viewmodel/post_viewmodel.dart
import 'package:flutter/material.dart';
import 'package:ziesocial/core/constants.dart';
import 'package:ziesocial/core/network.dart';
import 'package:ziesocial/model/post_model.dart';

class PostViewModel extends ChangeNotifier {
  final ApiClient _apiClient;

  PostViewModel(this._apiClient);

  List<PostModel> _posts = [];
  bool _isLoading = false;
  bool _isSubmitting = false;
  final Set<int> _deletingPostIds = {};
  String? _errorMessage;

  List<PostModel> get posts => _posts;
  bool get isLoading => _isLoading;
  bool get isSubmitting => _isSubmitting;
  bool isDeletingPost(int postId) => _deletingPostIds.contains(postId);
  String? get errorMessage => _errorMessage;

  Future<void> fetchPosts({int? currentUserId}) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      String url = ApiConstants.readPosts;
      if (currentUserId != null) {
        url += '?user_id=$currentUserId';
      }

      final response = await _apiClient.get(url);
      final List<dynamic> data = response['data'] ?? [];

      _posts = data.map((item) => PostModel.fromJson(item)).toList();
    } catch (e) {
      _errorMessage = e.toString().replaceFirst('Exception: ', '');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<({String caption, String? imageUrl, String? updatedDate})?> updatePost({
    required int postId,
    required int userId,
    required String caption,
    String? newImagePath,
  }) async {
    _isSubmitting = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final response = await _apiClient.uploadOptional(
        ApiConstants.updatePost,
        filePath: newImagePath,
        fieldName: 'image',
        fields: {
          'id': postId.toString(),
          'user_id': userId.toString(),
          'caption': caption,
        },
      );

      final updatedPostData = response['post'];
      final resolvedCaption = updatedPostData?['caption']?.toString() ?? caption;
      final rawImage = updatedPostData?['image']?.toString();
      final resolvedImageUrl =
          (rawImage != null && rawImage.isNotEmpty)
              ? ApiConstants.getImageUrl(rawImage)
              : null;
      final resolvedUpdatedDate =
          updatedPostData?['updated_date']?.toString() ??
          DateTime.now().toIso8601String();

      final index = _posts.indexWhere((p) => p.id == postId);
      if (index != -1) {
        _posts[index].caption = resolvedCaption;
        if (resolvedImageUrl != null) {
          _posts[index].imageUrl = resolvedImageUrl;
        }
        _posts[index].updatedDate = resolvedUpdatedDate;
      }

      return (
        caption: resolvedCaption,
        imageUrl: resolvedImageUrl,
        updatedDate: resolvedUpdatedDate,
      );
    } catch (e) {
      _errorMessage = e.toString().replaceFirst('Exception: ', '');
      return null;
    } finally {
      _isSubmitting = false;
      notifyListeners();
    }
  }

  Future<bool> deletePost({required int postId, required int userId}) async {
    if (_deletingPostIds.contains(postId)) return false;

    _deletingPostIds.add(postId);
    _errorMessage = null;
    notifyListeners();

    try {
      await _apiClient.post(
        ApiConstants.deletePost,
        body: {'id': postId, 'user_id': userId},
      );
      _posts.removeWhere((p) => p.id == postId);
      return true;
    } catch (e) {
      _errorMessage = e.toString().replaceFirst('Exception: ', '');
      return false;
    } finally {
      _deletingPostIds.remove(postId);
      notifyListeners();
    }
  }

  // Mengembalikan status 'liked' atau 'unliked' agar bisa disinkronkan ke ProfileViewModel
  Future<String?> toggleLike({required int postId, required int userId}) async {
    try {
      final response = await _apiClient.post(
        ApiConstants.toggleLike,
        body: {'user_id': userId, 'post_id': postId},
      );

      final String status = response['status'] ?? '';
      final postIndex = _posts.indexWhere((p) => p.id == postId);

      if (postIndex != -1) {
        if (status == 'liked' && !_posts[postIndex].isLiked) {
          _posts[postIndex].isLiked = true;
          _posts[postIndex].likesCount += 1;
        } else if (status == 'unliked' && _posts[postIndex].isLiked) {
          _posts[postIndex].isLiked = false;
          if (_posts[postIndex].likesCount > 0) {
            _posts[postIndex].likesCount -= 1;
          }
        }
        notifyListeners();
      }

      return status.isNotEmpty ? status : null;
    } catch (e) {
      return null;
    }
  }

  // Sinkronisasi status follow penulis di seluruh daftar postingan
  void syncFollowStatus(int targetUserId, bool isFollowed) {
    bool changed = false;
    for (final post in _posts) {
      if (post.userId == targetUserId) {
        post.isAuthorFollowed = isFollowed;
        changed = true;
      }
    }
    if (changed) {
      notifyListeners();
    }
  }

  // Sinkronisasi foto profil, nama, & username penulis pada seluruh post di feed
  void syncAuthorProfile({
    required int userId,
    required String username,
    required String name,
    required String avatarUrl,
  }) {
    bool changed = false;
    for (final post in _posts) {
      if (post.userId == userId) {
        post.username = username;
        post.location = name;
        post.userAvatar = avatarUrl;
        changed = true;
      }
    }
    if (changed) {
      notifyListeners();
    }
  }

  void incrementCommentCount(int postId) {
    final postIndex = _posts.indexWhere((p) => p.id == postId);
    if (postIndex != -1) {
      _posts[postIndex].commentsCount += 1;
      notifyListeners();
    }
  }

  void decrementCommentCount(int postId) {
    final postIndex = _posts.indexWhere((p) => p.id == postId);
    if (postIndex != -1 && _posts[postIndex].commentsCount > 0) {
      _posts[postIndex].commentsCount -= 1;
      notifyListeners();
    }
  }
}
