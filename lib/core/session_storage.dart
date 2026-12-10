import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:ziesocial/model/user_model.dart';

abstract class SessionStorage {
  Future<void> saveUser(UserModel user);
  Future<UserModel?> loadUser();
  Future<void> clear();
}

class SharedPrefsSessionStorage implements SessionStorage {
  static const String sessionKey = 'ziesocial_session_user';

  final Future<SharedPreferences> Function() _prefsProvider;

  SharedPrefsSessionStorage({
    Future<SharedPreferences> Function()? prefsProvider,
  }) : _prefsProvider = prefsProvider ?? SharedPreferences.getInstance;

  @override
  Future<void> saveUser(UserModel user) async {
    final prefs = await _prefsProvider();
    await prefs.setString(sessionKey, jsonEncode(user.toJson()));
  }

  @override
  Future<UserModel?> loadUser() async {
    try {
      final prefs = await _prefsProvider();
      final raw = prefs.getString(sessionKey);
      if (raw == null || raw.trim().isEmpty) return null;

      final decoded = jsonDecode(raw);
      if (decoded is! Map) {
        await clear();
        return null;
      }

      final user = UserModel.fromJson(Map<String, dynamic>.from(decoded));
      final parsedId = int.tryParse(user.id.trim());
      if (parsedId == null || parsedId <= 0) {
        await clear();
        return null;
      }

      return user;
    } catch (_) {
      await clear();
      return null;
    }
  }

  @override
  Future<void> clear() async {
    try {
      final prefs = await _prefsProvider();
      await prefs.remove(sessionKey);
    } catch (_) {
      // Abaikan error saat membersihkan sesi korup/tidak tersedia.
    }
  }
}
