import 'dart:io';

import 'package:flutter/material.dart';
import 'package:ziesocial/core/constants.dart';
import 'package:ziesocial/core/network.dart';
import 'package:ziesocial/model/reel_model.dart';

class CreateReelViewModel extends ChangeNotifier {
  final ApiClient _apiClient;

  CreateReelViewModel(this._apiClient);

  static const int maxFileSizeBytes = 50 * 1024 * 1024;
  static const int maxDurationSeconds = 60;
  static const Set<String> allowedExtensions = {'mp4', 'mov'};

  bool _isUploading = false;
  bool get isUploading => _isUploading;

  String? _errorMessage;
  String? get errorMessage => _errorMessage;

  static String? validateVideo({
    required String filePath,
    required int fileSizeBytes,
    int? durationSeconds,
  }) {
    final ext = filePath.split('.').last.toLowerCase();
    if (!allowedExtensions.contains(ext)) {
      return 'Format video harus MP4 atau MOV.';
    }
    if (fileSizeBytes <= 0) {
      return 'File video tidak valid atau kosong.';
    }
    if (fileSizeBytes > maxFileSizeBytes) {
      return 'Ukuran video maksimal 50MB.';
    }
    if (durationSeconds != null && durationSeconds > maxDurationSeconds) {
      return 'Durasi video maksimal 60 detik.';
    }
    return null;
  }

  Future<ReelModel?> uploadReel({
    required String videoPath,
    String? caption,
    int? durationSeconds,
  }) async {
    final file = File(videoPath);
    if (!file.existsSync()) {
      _errorMessage = 'File video tidak ditemukan.';
      notifyListeners();
      return null;
    }

    final validationError = validateVideo(
      filePath: videoPath,
      fileSizeBytes: file.lengthSync(),
      durationSeconds: durationSeconds,
    );
    if (validationError != null) {
      _errorMessage = validationError;
      notifyListeners();
      return null;
    }

    _isUploading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final fields = <String, String>{};
      final trimmedCaption = caption?.trim();
      if (trimmedCaption != null && trimmedCaption.isNotEmpty) {
        fields['caption'] = trimmedCaption;
      }
      if (durationSeconds != null && durationSeconds > 0) {
        fields['duration_seconds'] = durationSeconds.toString();
      }

      final response = await _apiClient.upload(
        ApiConstants.createReel,
        filePath: videoPath,
        fieldName: 'video',
        fields: fields,
        timeout: const Duration(minutes: 3),
      );

      if (response['reel'] is Map) {
        return ReelModel.fromJson(
          Map<String, dynamic>.from(response['reel'] as Map),
        );
      }
      return null;
    } catch (e) {
      _errorMessage = e.toString().replaceAll('Exception: ', '');
      return null;
    } finally {
      _isUploading = false;
      notifyListeners();
    }
  }
}
