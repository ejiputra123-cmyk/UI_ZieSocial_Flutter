import 'dart:async';

import 'package:flutter/material.dart';
import 'package:ziesocial/core/constants.dart';
import 'package:ziesocial/core/network.dart';
import 'package:ziesocial/core/session_storage.dart';
import 'package:ziesocial/model/user_model.dart';

class LoginViewModel extends ChangeNotifier {
  final ApiClient _apiClient;
  final SessionStorage? sessionStorage;

  LoginViewModel(this._apiClient, {this.sessionStorage});

  bool _isLoading = false;
  String? _errorMessage;
  UserModel? _user;
  String? _token;

  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  UserModel? get user => _user;
  String? get token => _token;

  Future<void> _persistSessionSafely(AuthSession session) async {
    try {
      await sessionStorage?.saveSession(session);
    } catch (e) {
      debugPrint('Save Session Error: $e');
    }
  }

  Future<bool> restoreSession() async {
    if (_user != null && _token != null && _token!.isNotEmpty) {
      final currentId = int.tryParse(_user!.id.trim());
      if (currentId != null && currentId > 0) {
        _apiClient.setAuthToken(_token);
        return true;
      }
    }

    try {
      final session = await sessionStorage?.loadSession();
      if (session == null) return false;

      final parsedId = int.tryParse(session.user.id.trim());
      if (parsedId == null || parsedId <= 0 || session.token.trim().isEmpty) {
        await sessionStorage?.clear();
        return false;
      }

      _user = session.user;
      _token = session.token;
      _apiClient.setAuthToken(_token);
      notifyListeners();
      return true;
    } catch (e) {
      debugPrint('Restore Session Error: $e');
      return false;
    }
  }

  Future<bool> login({required String email, required String password}) async {
    _isLoading = true;
    _errorMessage = null;

    notifyListeners();

    try {
      final response = await _apiClient.post(
        ApiConstants.login,
        body: {'email': email, 'password': password},
      );
      final token = response['token']?.toString().trim() ?? '';
      if (token.isEmpty) {
        throw Exception('Token autentikasi tidak diterima dari server.');
      }

      final user = UserModel.fromJson(response['user']);
      _user = user;
      _token = token;
      _apiClient.setAuthToken(token);
      await _persistSessionSafely(AuthSession(user: user, token: token));
      return true;
    } catch (e) {
      _errorMessage = e.toString().replaceFirst('Exception: ', '');
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // Sinkronisasi data user setelah edit profile
  void updateUser(UserModel updatedUser) {
    _user = updatedUser;
    notifyListeners();
    final activeToken = _token;
    if (activeToken != null && activeToken.isNotEmpty) {
      unawaited(
        _persistSessionSafely(
          AuthSession(user: updatedUser, token: activeToken),
        ),
      );
    }
  }

  Future<void> logout({bool callServer = true}) async {
    final activeToken = _token;
    if (callServer && activeToken != null && activeToken.isNotEmpty) {
      try {
        await _apiClient.post(
          ApiConstants.logout,
          timeout: const Duration(seconds: 5),
        );
      } catch (e) {
        debugPrint('Server Logout Error: $e');
      }
    }

    _user = null;
    _token = null;
    _apiClient.setAuthToken(null);
    notifyListeners();

    try {
      await sessionStorage?.clear();
    } catch (e) {
      debugPrint('Clear Session Error: $e');
    }
  }
}
