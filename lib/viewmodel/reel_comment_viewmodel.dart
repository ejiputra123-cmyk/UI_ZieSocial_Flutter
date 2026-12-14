import 'package:flutter/material.dart';
import 'package:ziesocial/core/constants.dart';
import 'package:ziesocial/core/network.dart';
import 'package:ziesocial/model/reel_comment_model.dart';

class ReelCommentViewModel extends ChangeNotifier {
  final ApiClient _apiClient;

  ReelCommentViewModel(this._apiClient);

  List<ReelCommentModel> _comments = [];
  List<ReelCommentModel> get comments => _comments;

  bool _isLoading = false;
  bool get isLoading => _isLoading;

  bool _isSubmitting = false;
  bool get isSubmitting => _isSubmitting;

  String? _errorMessage;
  String? get errorMessage => _errorMessage;

  Future<void> fetchComments(int reelId) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final response = await _apiClient.get(
        '${ApiConstants.readReelComments}?reel_id=$reelId',
      );
      final List<dynamic> data = response['data'] ?? [];
      _comments = data
          .map(
            (item) =>
                ReelCommentModel.fromJson(Map<String, dynamic>.from(item)),
          )
          .toList();
    } catch (e) {
      _errorMessage = e.toString().replaceAll('Exception: ', '');
      _comments = [];
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<bool> addComment({
    required int reelId,
    required String comment,
  }) async {
    final trimmed = comment.trim();
    if (trimmed.isEmpty) return false;

    _isSubmitting = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final response = await _apiClient.post(
        ApiConstants.createReelComment,
        body: {'reel_id': reelId, 'comment': trimmed},
      );
      if (response['comment'] is Map<String, dynamic>) {
        _comments.add(
          ReelCommentModel.fromJson(
            Map<String, dynamic>.from(response['comment']),
          ),
        );
      } else {
        await fetchComments(reelId);
      }
      return true;
    } catch (e) {
      _errorMessage = e.toString().replaceAll('Exception: ', '');
      return false;
    } finally {
      _isSubmitting = false;
      notifyListeners();
    }
  }

  Future<bool> deleteComment(int commentId) async {
    try {
      await _apiClient.post(
        ApiConstants.deleteReelComment,
        body: {'id': commentId},
      );
      _comments.removeWhere((c) => c.id == commentId);
      notifyListeners();
      return true;
    } catch (e) {
      _errorMessage = e.toString().replaceAll('Exception: ', '');
      notifyListeners();
      return false;
    }
  }
}
