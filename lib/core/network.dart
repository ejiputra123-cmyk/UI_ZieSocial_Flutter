import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

class ApiClient {
  final http.Client _client;
  final Duration defaultTimeout;
  final Duration defaultUploadTimeout;

  String? _authToken;
  void Function()? onUnauthorized;

  ApiClient({
    http.Client? client,
    this.defaultTimeout = const Duration(seconds: 15),
    this.defaultUploadTimeout = const Duration(seconds: 30),
    this.onUnauthorized,
  }) : _client = client ?? http.Client();

  String? get authToken => _authToken;

  void setAuthToken(String? token) {
    final trimmed = token?.trim();
    _authToken = (trimmed == null || trimmed.isEmpty) ? null : trimmed;
  }

  void close() => _client.close();

  Map<String, String> _buildHeaders(
    Map<String, String>? headers, {
    bool includeJsonContentType = true,
  }) {
    final merged = <String, String>{
      if (includeJsonContentType) 'Content-Type': 'application/json',
      ...?headers,
    };

    final hasExplicitAuth = merged.keys.any(
      (k) => k.toLowerCase() == 'authorization',
    );
    if (!hasExplicitAuth && _authToken != null && _authToken!.isNotEmpty) {
      merged['Authorization'] = 'Bearer $_authToken';
    }

    return merged;
  }

  Map<String, dynamic> _handleResponse(
    http.Response response, {
    required bool hadAuthToken,
  }) {
    if (response.statusCode == 401 && hadAuthToken) {
      onUnauthorized?.call();
    }

    final rawBody = response.body.trim();
    dynamic data;

    try {
      data = jsonDecode(rawBody);
    } on FormatException {
      // Jika output server memiliki HTML warning/notice sebelum JSON (misal "<br />...{...}")
      final startIndex = rawBody.indexOf('{');
      final endIndex = rawBody.lastIndexOf('}');
      if (startIndex != -1 && endIndex != -1 && endIndex > startIndex) {
        data = jsonDecode(rawBody.substring(startIndex, endIndex + 1));
      } else {
        throw Exception('Respons server tidak valid.');
      }
    }

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return Map<String, dynamic>.from(data);
    }

    throw Exception(data['message'] ?? 'Terjadi kesalahan pada server.');
  }

  Future<Map<String, dynamic>> _execute(
    Future<http.Response> Function() action, {
    required Duration timeout,
    required bool hadAuthToken,
  }) async {
    try {
      final response = await action().timeout(timeout);
      return _handleResponse(response, hadAuthToken: hadAuthToken);
    } on TimeoutException {
      throw Exception(
        'Koneksi timeout. Server terlalu lama merespons, silakan coba lagi.',
      );
    } on SocketException {
      throw Exception(
        'Tidak dapat terhubung ke server. Periksa koneksi internet Anda.',
      );
    } on http.ClientException {
      throw Exception('Gagal terhubung ke server. Silakan coba lagi.');
    }
  }

  Future<Map<String, dynamic>> _sendMultipart(
    http.MultipartRequest request, {
    required Duration timeout,
  }) {
    final headers = _buildHeaders(null, includeJsonContentType: false);
    if (headers.isNotEmpty) {
      request.headers.addAll(headers);
    }
    final hadAuthToken = request.headers.keys.any(
      (k) => k.toLowerCase() == 'authorization',
    );

    return _execute(
      () async {
        final streamedResponse = await _client.send(request);
        return http.Response.fromStream(streamedResponse);
      },
      timeout: timeout,
      hadAuthToken: hadAuthToken,
    );
  }

  Future<Map<String, dynamic>> get(
    String url, {
    Map<String, String>? headers,
    Duration? timeout,
  }) {
    final mergedHeaders = _buildHeaders(headers);
    final hadAuthToken = mergedHeaders.keys.any(
      (k) => k.toLowerCase() == 'authorization',
    );
    return _execute(
      () => _client.get(Uri.parse(url), headers: mergedHeaders),
      timeout: timeout ?? defaultTimeout,
      hadAuthToken: hadAuthToken,
    );
  }

  Future<Map<String, dynamic>> post(
    String url, {
    Map<String, dynamic>? body,
    Map<String, String>? headers,
    Duration? timeout,
  }) {
    final mergedHeaders = _buildHeaders(headers);
    final hadAuthToken = mergedHeaders.keys.any(
      (k) => k.toLowerCase() == 'authorization',
    );
    return _execute(
      () => _client.post(
        Uri.parse(url),
        headers: mergedHeaders,
        body: jsonEncode(body),
      ),
      timeout: timeout ?? defaultTimeout,
      hadAuthToken: hadAuthToken,
    );
  }

  Future<Map<String, dynamic>> upload(
    String url, {
    required String filePath,
    required String fieldName,
    Map<String, String>? fields,
    Duration? timeout,
  }) async {
    final request = http.MultipartRequest('POST', Uri.parse(url));

    request.files.add(await http.MultipartFile.fromPath(fieldName, filePath));

    if (fields != null) {
      request.fields.addAll(fields);
    }

    return _sendMultipart(
      request,
      timeout: timeout ?? defaultUploadTimeout,
    );
  }

  // tambahan: upload multipart dengan gambar opsional (bisa tanpa ganti gambar)
  Future<Map<String, dynamic>> uploadOptional(
    String url, {
    String? filePath,
    String? fieldName,
    Map<String, String>? fields,
    Duration? timeout,
  }) async {
    final request = http.MultipartRequest('POST', Uri.parse(url));

    if (filePath != null && fieldName != null && filePath.isNotEmpty) {
      request.files.add(await http.MultipartFile.fromPath(fieldName, filePath));
    }

    if (fields != null) {
      request.fields.addAll(fields);
    }

    return _sendMultipart(
      request,
      timeout: timeout ?? defaultUploadTimeout,
    );
  }
}
