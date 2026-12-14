import 'package:flutter/material.dart';
import 'package:ziesocial/core/constants.dart';
import 'package:ziesocial/core/network.dart';
import 'package:ziesocial/model/reel_model.dart';

class ReelViewModel extends ChangeNotifier {
  final ApiClient _apiClient;

  ReelViewModel(this._apiClient);

  static const int _pageSize = 10;

  List<ReelModel> _reels = [];
  List<ReelModel> get reels => _reels;

  List<ReelModel> _userReels = [];
  List<ReelModel> get userReels => _userReels;

  bool _isLoading = false;
  bool get isLoading => _isLoading;

  bool _isLoadingMore = false;
  bool get isLoadingMore => _isLoadingMore;

  bool _isLoadingUserReels = false;
  bool get isLoadingUserReels => _isLoadingUserReels;

  bool _hasMoreReels = true;
  bool get hasMoreReels => _hasMoreReels;

  int _currentPage = 1;

  String? _errorMessage;
  String? get errorMessage => _errorMessage;

  Future<void> fetchReels() async {
    _isLoading = true;
    _errorMessage = null;
    _currentPage = 1;
    _hasMoreReels = true;
    notifyListeners();

    try {
      final url = '${ApiConstants.readReels}?page=1&limit=$_pageSize';
      final response = await _apiClient.get(url);
      final List<dynamic> data = response['data'] ?? [];
      _reels = data
          .map((item) => ReelModel.fromJson(Map<String, dynamic>.from(item)))
          .toList();
      _hasMoreReels = response['has_more'] == true;
      _currentPage = 1;
    } catch (e) {
      _errorMessage = e.toString().replaceAll('Exception: ', '');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> loadMoreReels() async {
    if (_isLoading || _isLoadingMore || !_hasMoreReels) return;

    _isLoadingMore = true;
    notifyListeners();

    try {
      final nextPage = _currentPage + 1;
      final url = '${ApiConstants.readReels}?page=$nextPage&limit=$_pageSize';
      final response = await _apiClient.get(url);
      final List<dynamic> data = response['data'] ?? [];
      final newReels = data
          .map((item) => ReelModel.fromJson(Map<String, dynamic>.from(item)))
          .toList();

      final existingIds = _reels.map((r) => r.id).toSet();
      for (final reel in newReels) {
        if (!existingIds.contains(reel.id)) {
          _reels.add(reel);
        }
      }
      _currentPage = nextPage;
      _hasMoreReels = response['has_more'] == true;
    } catch (_) {
      // Abaikan error load more sementara agar feed tetap playable
    } finally {
      _isLoadingMore = false;
      notifyListeners();
    }
  }

  Future<void> fetchUserReels(int userId) async {
    _isLoadingUserReels = true;
    notifyListeners();

    try {
      final url = '${ApiConstants.readReels}?page=1&limit=30&user_id=$userId';
      final response = await _apiClient.get(url);
      final List<dynamic> data = response['data'] ?? [];
      _userReels = data
          .map((item) => ReelModel.fromJson(Map<String, dynamic>.from(item)))
          .toList();
    } catch (_) {
      _userReels = [];
    } finally {
      _isLoadingUserReels = false;
      notifyListeners();
    }
  }

  void prependReel(ReelModel reel) {
    _reels.insert(0, reel);
    _userReels.insert(0, reel);
    notifyListeners();
  }

  Future<void> toggleLike(int reelId, {bool onlyLike = false}) async {
    final index = _reels.indexWhere((r) => r.id == reelId);
    final userIndex = _userReels.indexWhere((r) => r.id == reelId);
    final target = index != -1
        ? _reels[index]
        : (userIndex != -1 ? _userReels[userIndex] : null);

    if (target == null) return;
    if (onlyLike && target.isLiked) return;

    final prevLiked = target.isLiked;
    final prevCount = target.likesCount;
    final nextLiked = !prevLiked;
    final nextCount = nextLiked ? prevCount + 1 : (prevCount > 0 ? prevCount - 1 : 0);

    _updateLikeState(reelId, nextLiked, nextCount);
    notifyListeners();

    try {
      final response = await _apiClient.post(
        ApiConstants.toggleReelLike,
        body: {'reel_id': reelId},
      );
      final serverLiked = response['is_liked'] == true;
      final serverCount = response['like_count'] is int
          ? response['like_count'] as int
          : int.tryParse(response['like_count']?.toString() ?? '') ?? nextCount;
      _updateLikeState(reelId, serverLiked, serverCount);
      notifyListeners();
    } catch (_) {
      _updateLikeState(reelId, prevLiked, prevCount);
      notifyListeners();
    }
  }

  void _updateLikeState(int reelId, bool isLiked, int likeCount) {
    for (final list in [_reels, _userReels]) {
      final idx = list.indexWhere((r) => r.id == reelId);
      if (idx != -1) {
        list[idx].isLiked = isLiked;
        list[idx].likesCount = likeCount;
      }
    }
  }

  void incrementCommentCount(int reelId, int delta) {
    for (final list in [_reels, _userReels]) {
      final idx = list.indexWhere((r) => r.id == reelId);
      if (idx != -1) {
        final next = list[idx].commentsCount + delta;
        list[idx].commentsCount = next < 0 ? 0 : next;
      }
    }
    notifyListeners();
  }

  void syncFollowStatus(int targetUserId, bool isFollowed) {
    for (final list in [_reels, _userReels]) {
      for (final reel in list) {
        if (reel.userId == targetUserId) {
          reel.isAuthorFollowed = isFollowed;
        }
      }
    }
    notifyListeners();
  }

  Future<bool> deleteReel(int reelId) async {
    try {
      await _apiClient.post(
        ApiConstants.deleteReel,
        body: {'id': reelId},
      );
      _reels.removeWhere((r) => r.id == reelId);
      _userReels.removeWhere((r) => r.id == reelId);
      notifyListeners();
      return true;
    } catch (e) {
      _errorMessage = e.toString().replaceAll('Exception: ', '');
      notifyListeners();
      return false;
    }
  }
}
