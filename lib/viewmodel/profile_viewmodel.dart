// ziesocial/flutter/ziesocial/lib/viewmodel/profile_viewmodel.dart
import 'package:flutter/material.dart';
import 'package:ziesocial/core/constants.dart';
import 'package:ziesocial/core/network.dart';
import 'package:ziesocial/model/post_model.dart';
import 'package:ziesocial/model/user_model.dart';

enum UsernameCheckStatus { idle, checking, available, taken, error }

class UsernameCheckResult {
  final UsernameCheckStatus status;
  final String? message;

  const UsernameCheckResult({required this.status, this.message});
}

class ProfileViewModel extends ChangeNotifier {
  final ApiClient _apiClient;

  ProfileViewModel(this._apiClient);

  // State profil user yang sedang login
  UserModel? _profileUser;
  List<PostModel> _userPosts = [];

  // State profil akun lain yang sedang dikunjungi
  UserModel? _viewedUser;
  List<PostModel> _viewedUserPosts = [];

  // State daftar akun pada tab Search
  List<UserModel> _discoveredUsers = [];
  bool _isLoadingUsers = false;
  String? _usersErrorMessage;
  int _searchRequestId = 0;
  int _usersPage = 1;
  bool _hasMoreUsers = true;
  bool _isLoadingMoreUsers = false;

  bool _isLoading = false;
  bool _isUpdating = false;
  bool _isFollowLoading = false;
  String? _errorMessage;

  UserModel? get profileUser => _profileUser;
  List<PostModel> get userPosts => _userPosts;

  UserModel? get viewedUser => _viewedUser;
  List<PostModel> get viewedUserPosts => _viewedUserPosts;

  List<UserModel> get discoveredUsers => _discoveredUsers;
  bool get isLoadingUsers => _isLoadingUsers;
  String? get usersErrorMessage => _usersErrorMessage;
  int get usersPage => _usersPage;
  bool get hasMoreUsers => _hasMoreUsers;
  bool get isLoadingMoreUsers => _isLoadingMoreUsers;

  bool get isLoading => _isLoading;
  bool get isUpdating => _isUpdating;
  bool get isFollowLoading => _isFollowLoading;
  String? get errorMessage => _errorMessage;

  // Reset seluruh state profil & pencarian (misal saat logout)
  void reset() {
    _searchRequestId++;
    _profileUser = null;
    _userPosts = [];
    _viewedUser = null;
    _viewedUserPosts = [];
    _discoveredUsers = [];
    _isLoadingUsers = false;
    _usersErrorMessage = null;
    _usersPage = 1;
    _hasMoreUsers = true;
    _isLoadingMoreUsers = false;
    _isLoading = false;
    _isUpdating = false;
    _isFollowLoading = false;
    _errorMessage = null;
    notifyListeners();
  }

  // Memuat profil sendiri
  Future<void> fetchProfile(int userId) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final response = await _apiClient.get(
        '${ApiConstants.readProfile}?user_id=$userId&viewer_id=$userId',
      );

      if (response['user'] != null) {
        _profileUser = UserModel.fromJson(response['user']);
      }

      final List<dynamic> postsData = response['posts'] ?? [];
      _userPosts = postsData.map((item) => PostModel.fromJson(item)).toList();
    } catch (e) {
      _errorMessage = e.toString().replaceFirst('Exception: ', '');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // Memuat profil akun lain
  Future<void> fetchOtherUserProfile({
    required int targetUserId,
    required int viewerId,
  }) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final response = await _apiClient.get(
        '${ApiConstants.readProfile}?user_id=$targetUserId&viewer_id=$viewerId',
      );

      if (response['user'] != null) {
        _viewedUser = UserModel.fromJson(response['user']);
      }

      final List<dynamic> postsData = response['posts'] ?? [];
      _viewedUserPosts = postsData
          .map((item) => PostModel.fromJson(item))
          .toList();
    } catch (e) {
      _errorMessage = e.toString().replaceFirst('Exception: ', '');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // Sinkronisasi status like pada postingan di halaman Profile
  void syncLikeStatus(int postId, String status) {
    bool changed = false;

    void updateList(List<PostModel> list) {
      for (final post in list) {
        if (post.id == postId) {
          if (status == 'liked' && !post.isLiked) {
            post.isLiked = true;
            post.likesCount += 1;
            changed = true;
          } else if (status == 'unliked' && post.isLiked) {
            post.isLiked = false;
            if (post.likesCount > 0) {
              post.likesCount -= 1;
            }
            changed = true;
          }
        }
      }
    }

    updateList(_userPosts);
    updateList(_viewedUserPosts);

    if (changed) {
      notifyListeners();
    }
  }

  // Sinkronisasi hasil edit postingan di halaman Profile
  void syncEditedPost({
    required int postId,
    required String caption,
    String? imageUrl,
    String? updatedDate,
  }) {
    bool changed = false;

    void updateList(List<PostModel> list) {
      for (final post in list) {
        if (post.id == postId) {
          post.caption = caption;
          if (imageUrl != null && imageUrl.isNotEmpty) {
            post.imageUrl = imageUrl;
          }
          if (updatedDate != null && updatedDate.isNotEmpty) {
            post.updatedDate = updatedDate;
          }
          changed = true;
        }
      }
    }

    updateList(_userPosts);
    updateList(_viewedUserPosts);

    if (changed) {
      notifyListeners();
    }
  }

  // Sinkronisasi penghapusan postingan di halaman Profile & counter jumlah postingan
  void syncDeletedPost(int postId) {
    final beforeOwn = _userPosts.length;
    _userPosts.removeWhere((p) => p.id == postId);
    final removedOwn = beforeOwn - _userPosts.length;
    if (removedOwn > 0 && _profileUser != null) {
      _profileUser = _profileUser!.copyWith(
        postsCount: (_profileUser!.postsCount - removedOwn).clamp(0, 1 << 30),
      );
    }

    final beforeViewed = _viewedUserPosts.length;
    _viewedUserPosts.removeWhere((p) => p.id == postId);
    final removedViewed = beforeViewed - _viewedUserPosts.length;
    if (removedViewed > 0 && _viewedUser != null) {
      _viewedUser = _viewedUser!.copyWith(
        postsCount: (_viewedUser!.postsCount - removedViewed).clamp(0, 1 << 30),
      );
    }

    if (removedOwn > 0 || removedViewed > 0) {
      notifyListeners();
    }
  }

  // Toggle Follow / Unfollow Akun
  Future<bool?> toggleFollow({
    required int followerId,
    required int followingId,
  }) async {
    if (followerId == followingId) return null;

    _isFollowLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final response = await _apiClient.post(
        ApiConstants.toggleFollow,
        body: {'follower_id': followerId, 'following_id': followingId},
      );

      final bool isFollowed = response['is_followed'] == true;
      final int targetFollowersCount = response['followers_count'] is int
          ? response['followers_count']
          : int.tryParse(response['followers_count']?.toString() ?? '0') ?? 0;
      final int myFollowingCount = response['my_following_count'] is int
          ? response['my_following_count']
          : int.tryParse(response['my_following_count']?.toString() ?? '0') ??
                0;

      // 1. Update jumlah following pada profil sendiri
      if (_profileUser != null && _profileUser!.id == followerId.toString()) {
        _profileUser = _profileUser!.copyWith(followingCount: myFollowingCount);
      }

      // 2. Update status & jumlah followers pada profil akun yang sedang dilihat
      if (_viewedUser != null && _viewedUser!.id == followingId.toString()) {
        _viewedUser = _viewedUser!.copyWith(
          isFollowed: isFollowed,
          followersCount: targetFollowersCount,
        );
      }

      for (final post in _viewedUserPosts) {
        if (post.userId == followingId) {
          post.isAuthorFollowed = isFollowed;
        }
      }

      // 3. Update pada daftar pencarian user
      final idx = _discoveredUsers.indexWhere(
        (u) => u.id == followingId.toString(),
      );
      if (idx != -1) {
        _discoveredUsers[idx] = _discoveredUsers[idx].copyWith(
          isFollowed: isFollowed,
          followersCount: targetFollowersCount,
        );
      }

      return isFollowed;
    } catch (e) {
      _errorMessage = e.toString().replaceFirst('Exception: ', '');
      return null;
    } finally {
      _isFollowLoading = false;
      notifyListeners();
    }
  }

  // Memuat daftar akun / mencari akun untuk di-follow
  Future<void> fetchUsers({
    required int currentUserId,
    String search = '',
    int limit = 20,
  }) async {
    final requestId = ++_searchRequestId;
    _usersPage = 1;
    _hasMoreUsers = true;
    _isLoadingMoreUsers = false;
    _isLoadingUsers = true;
    _usersErrorMessage = null;
    notifyListeners();

    try {
      final encodedSearch = Uri.encodeQueryComponent(search.trim());
      final response = await _apiClient.get(
        '${ApiConstants.readUsers}?current_user_id=$currentUserId&search=$encodedSearch&page=1&limit=$limit',
      );

      // Abaikan respons lama jika sudah ada request pencarian yang lebih baru
      if (requestId != _searchRequestId) return;

      final List<dynamic> data = response['data'] ?? [];
      final fetched = data.map((item) => UserModel.fromJson(item)).toList();
      _discoveredUsers = fetched;
      _hasMoreUsers = response.containsKey('has_more')
          ? response['has_more'] == true
          : fetched.length >= limit;
    } catch (e) {
      if (requestId != _searchRequestId) return;
      _usersErrorMessage = e.toString().replaceFirst('Exception: ', '');
      _discoveredUsers = [];
      _hasMoreUsers = false;
    } finally {
      if (requestId == _searchRequestId) {
        _isLoadingUsers = false;
        notifyListeners();
      }
    }
  }

  Future<void> loadMoreUsers({
    required int currentUserId,
    String search = '',
    int limit = 20,
  }) async {
    if (_isLoadingUsers || _isLoadingMoreUsers || !_hasMoreUsers) return;

    final requestId = _searchRequestId;
    final nextPage = _usersPage + 1;
    _isLoadingMoreUsers = true;
    notifyListeners();

    try {
      final encodedSearch = Uri.encodeQueryComponent(search.trim());
      final response = await _apiClient.get(
        '${ApiConstants.readUsers}?current_user_id=$currentUserId&search=$encodedSearch&page=$nextPage&limit=$limit',
      );

      // Abaikan hasil halaman lanjutan jika query pencarian sudah berubah
      if (requestId != _searchRequestId) return;

      final List<dynamic> data = response['data'] ?? [];
      final fetched = data.map((item) => UserModel.fromJson(item)).toList();

      final existingIds = _discoveredUsers.map((u) => u.id).toSet();
      for (final user in fetched) {
        if (existingIds.add(user.id)) {
          _discoveredUsers.add(user);
        }
      }

      _usersPage = nextPage;
      _hasMoreUsers = response.containsKey('has_more')
          ? response['has_more'] == true
          : fetched.length >= limit;
    } catch (_) {
      // Abaikan kegagalan load more agar daftar yang sudah ada tetap tampil
    } finally {
      if (requestId == _searchRequestId) {
        _isLoadingMoreUsers = false;
        notifyListeners();
      }
    }
  }

  Future<UsernameCheckResult> checkUsernameAvailability({
    required String username,
    required int currentUserId,
  }) async {
    try {
      final encoded = Uri.encodeQueryComponent(username.trim().toLowerCase());
      final response = await _apiClient.get(
        '${ApiConstants.checkUsername}?username=$encoded&user_id=$currentUserId',
      );
      final available = response['available'] == true;
      return UsernameCheckResult(
        status: available
            ? UsernameCheckStatus.available
            : UsernameCheckStatus.taken,
        message: response['message']?.toString(),
      );
    } catch (_) {
      return const UsernameCheckResult(
        status: UsernameCheckStatus.error,
        message:
            'Tidak dapat memeriksa saat ini; akan diverifikasi saat menyimpan.',
      );
    }
  }

  Future<UserModel?> updateProfile({
    required int userId,
    required String name,
    required String username,
    String? bio,
    String? avatarFilePath,
    bool removeAvatar = false,
  }) async {
    _isUpdating = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final fields = <String, String>{
        'user_id': userId.toString(),
        'name': name,
        'username': username,
      };
      if (bio != null) {
        fields['bio'] = bio;
      }
      if (removeAvatar && avatarFilePath == null) {
        fields['remove_avatar'] = '1';
      }

      final response = await _apiClient.uploadOptional(
        ApiConstants.updateProfile,
        filePath: avatarFilePath,
        fieldName: 'avatar',
        fields: fields,
      );

      if (response['user'] != null) {
        final updated = UserModel.fromJson(response['user']);
        _profileUser = (_profileUser ?? updated).copyWith(
          name: updated.name,
          username: updated.username,
          avatar: updated.avatar,
          bio: updated.bio,
        );

        await fetchProfile(userId);
        return _profileUser;
      }
      return null;
    } catch (e) {
      _errorMessage = e.toString().replaceFirst('Exception: ', '');
      return null;
    } finally {
      _isUpdating = false;
      notifyListeners();
    }
  }
}
