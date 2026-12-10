import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:ziesocial/model/user_model.dart';

class AuthSession {
  final UserModel user;
  final String token;

  const AuthSession({required this.user, required this.token});
}

abstract class SessionStorage {
  Future<void> saveSession(AuthSession session);
  Future<AuthSession?> loadSession();
  Future<void> clear();
}

class SharedPrefsSessionStorage implements SessionStorage {
  static const String sessionKey = 'ziesocial_session_user';

  final Future<SharedPreferences> Function() _prefsProvider;

  SharedPrefsSessionStorage({
    Future<SharedPreferences> Function()? prefsProvider,
  }) : _prefsProvider = prefsProvider ?? SharedPreferences.getInstance;

  @override
  Future<void> saveSession(AuthSession session) async {
    final prefs = await _prefsProvider();
    final payload = {
      'token': session.token,
      'user': session.user.toJson(),
    };
    await prefs.setString(sessionKey, jsonEncode(payload));
  }

  @override
  Future<AuthSession?> loadSession() async {
    try {
      final prefs = await _prefsProvider();
      final raw = prefs.getString(sessionKey);
      if (raw == null || raw.trim().isEmpty) return null;

      final decoded = jsonDecode(raw);
      if (decoded is! Map) {
        await clear();
        return null;
      }

      // Sesi lama tanpa token dianggap kadaluwarsa agar user login ulang & memperoleh Bearer token
      final token = decoded['token']?.toString().trim() ?? '';
      final rawUser = decoded['user'];
      if (token.isEmpty || rawUser is! Map) {
        await clear();
        return null;
      }

      final user = UserModel.fromJson(Map<String, dynamic>.from(rawUser));
      final parsedId = int.tryParse(user.id.trim());
      if (parsedId == null || parsedId <= 0) {
        await clear();
        return null;
      }

      return AuthSession(user: user, token: token);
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
