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

  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  UserModel? get user => _user;

  Future<void> _persistUserSafely(UserModel user) async {
    try {
      await sessionStorage?.saveUser(user);
    } catch (e) {
      debugPrint('Save Session Error: $e');
    }
  }

  Future<bool> restoreSession() async {
    if (_user != null) {
      final currentId = int.tryParse(_user!.id.trim());
      if (currentId != null && currentId > 0) return true;
    }

    try {
      final saved = await sessionStorage?.loadUser();
      if (saved == null) return false;

      final parsedId = int.tryParse(saved.id.trim());
      if (parsedId == null || parsedId <= 0) {
        await sessionStorage?.clear();
        return false;
      }

      _user = saved;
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
      _user = UserModel.fromJson(response['user']);
      await _persistUserSafely(_user!);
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
    unawaited(_persistUserSafely(updatedUser));
  }

  Future<void> logout() async {
    _user = null;
    notifyListeners();
    try {
      await sessionStorage?.clear();
    } catch (e) {
      debugPrint('Clear Session Error: $e');
    }
  }
}
