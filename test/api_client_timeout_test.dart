import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:ziesocial/core/network.dart';

class _MockHttpClient extends http.BaseClient {
  final Future<http.StreamedResponse> Function(http.BaseRequest request) handler;

  _MockHttpClient(this.handler);

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    return handler(request);
  }
}

http.StreamedResponse _jsonStreamedResponse(
  int statusCode,
  String body,
) {
  return http.StreamedResponse(
    Stream<List<int>>.value(utf8.encode(body)),
    statusCode,
    headers: {'content-type': 'application/json'},
  );
}

void main() {
  const timeoutMessage =
      'Koneksi timeout. Server terlalu lama merespons, silakan coba lagi.';

  Future<File> createTempSampleFile() async {
    final tempDir = await Directory.systemTemp.createTemp('api_client_test_');
    addTearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });
    final file = File('${tempDir.path}/sample.jpg');
    await file.writeAsBytes([0xFF, 0xD8, 0xFF, 0xD9]);
    return file;
  }

  test('get throws timeout Exception when server hangs past defaultTimeout', () async {
    final completer = Completer<http.StreamedResponse>();
    addTearDown(() {
      if (!completer.isCompleted) {
        completer.complete(_jsonStreamedResponse(200, '{}'));
      }
    });

    final client = ApiClient(
      client: _MockHttpClient((_) => completer.future),
      defaultTimeout: const Duration(milliseconds: 50),
    );
    addTearDown(client.close);

    await expectLater(
      client.get('https://example.test/api/posts/read.php'),
      throwsA(
        isA<Exception>().having(
          (e) => e.toString(),
          'message',
          contains(timeoutMessage),
        ),
      ),
    );
  });

  test('post throws timeout Exception and supports per-call timeout override', () async {
    final completer = Completer<http.StreamedResponse>();
    addTearDown(() {
      if (!completer.isCompleted) {
        completer.complete(_jsonStreamedResponse(200, '{}'));
      }
    });

    final client = ApiClient(
      client: _MockHttpClient((_) => completer.future),
      defaultTimeout: const Duration(seconds: 5),
    );
    addTearDown(client.close);

    await expectLater(
      client.post(
        'https://example.test/api/posts/delete.php',
        body: {'id': 1},
        timeout: const Duration(milliseconds: 50),
      ),
      throwsA(
        isA<Exception>().having(
          (e) => e.toString(),
          'message',
          contains(timeoutMessage),
        ),
      ),
    );
  });

  test('upload throws timeout Exception when send hangs past defaultUploadTimeout', () async {
    final file = await createTempSampleFile();
    final completer = Completer<http.StreamedResponse>();
    addTearDown(() {
      if (!completer.isCompleted) {
        completer.complete(_jsonStreamedResponse(200, '{}'));
      }
    });

    final client = ApiClient(
      client: _MockHttpClient((_) => completer.future),
      defaultUploadTimeout: const Duration(milliseconds: 50),
    );
    addTearDown(client.close);

    await expectLater(
      client.upload(
        'https://example.test/api/posts/create.php',
        filePath: file.path,
        fieldName: 'image',
        fields: {'user_id': '1'},
      ),
      throwsA(
        isA<Exception>().having(
          (e) => e.toString(),
          'message',
          contains(timeoutMessage),
        ),
      ),
    );
  });

  test('uploadOptional times out both on send hang and response stream hang', () async {
    // 1. Hang during send()
    final sendCompleter = Completer<http.StreamedResponse>();
    addTearDown(() {
      if (!sendCompleter.isCompleted) {
        sendCompleter.complete(_jsonStreamedResponse(200, '{}'));
      }
    });

    final sendHangClient = ApiClient(
      client: _MockHttpClient((_) => sendCompleter.future),
      defaultUploadTimeout: const Duration(milliseconds: 50),
    );
    addTearDown(sendHangClient.close);

    await expectLater(
      sendHangClient.uploadOptional(
        'https://example.test/api/posts/update.php',
        fields: {'caption': 'update'},
      ),
      throwsA(
        isA<Exception>().having(
          (e) => e.toString(),
          'message',
          contains(timeoutMessage),
        ),
      ),
    );

    // 2. Hang mid-stream inside http.Response.fromStream(...)
    final streamController = StreamController<List<int>>();
    addTearDown(() async {
      await streamController.close();
    });
    streamController.add(utf8.encode('{"partial":'));

    final streamHangClient = ApiClient(
      client: _MockHttpClient(
        (_) async => http.StreamedResponse(streamController.stream, 200),
      ),
      defaultUploadTimeout: const Duration(milliseconds: 50),
    );
    addTearDown(streamHangClient.close);

    await expectLater(
      streamHangClient.uploadOptional(
        'https://example.test/api/posts/update.php',
        fields: {'caption': 'update'},
      ),
      throwsA(
        isA<Exception>().having(
          (e) => e.toString(),
          'message',
          contains(timeoutMessage),
        ),
      ),
    );
  });

  test('parses 200 OK JSON and JSON prefixed with PHP HTML warning', () async {
    final cleanClient = ApiClient(
      client: _MockHttpClient(
        (_) async => _jsonStreamedResponse(200, '{"status":"ok","count":2}'),
      ),
    );
    addTearDown(cleanClient.close);

    final cleanResult = await cleanClient.get('https://example.test/ok');
    expect(cleanResult, {'status': 'ok', 'count': 2});

    final warningClient = ApiClient(
      client: _MockHttpClient(
        (_) async => _jsonStreamedResponse(
          200,
          '<br /><b>Warning</b>: notice<br />{"status":"ok","recovered":true}',
        ),
      ),
    );
    addTearDown(warningClient.close);

    final recoveredResult = await warningClient.post('https://example.test/warn');
    expect(recoveredResult, {'status': 'ok', 'recovered': true});
  });

  test('preserves server error message for 4xx/5xx responses', () async {
    final client400 = ApiClient(
      client: _MockHttpClient(
        (_) async => _jsonStreamedResponse(
          400,
          '{"message":"Username sudah digunakan."}',
        ),
      ),
    );
    addTearDown(client400.close);

    await expectLater(
      client400.post('https://example.test/update'),
      throwsA(
        isA<Exception>().having(
          (e) => e.toString(),
          'message',
          'Exception: Username sudah digunakan.',
        ),
      ),
    );
  });

  test('maps SocketException and http.ClientException to friendly Indonesian messages', () async {
    final socketClient = ApiClient(
      client: _MockHttpClient((_) => throw const SocketException('No route')),
    );
    addTearDown(socketClient.close);

    await expectLater(
      socketClient.get('https://example.test/offline'),
      throwsA(
        isA<Exception>().having(
          (e) => e.toString(),
          'message',
          contains('Tidak dapat terhubung ke server. Periksa koneksi internet Anda.'),
        ),
      ),
    );

    final httpErrorClient = ApiClient(
      client: _MockHttpClient((_) => throw http.ClientException('Connection reset')),
    );
    addTearDown(httpErrorClient.close);

    await expectLater(
      httpErrorClient.post('https://example.test/reset'),
      throwsA(
        isA<Exception>().having(
          (e) => e.toString(),
          'message',
          contains('Gagal terhubung ke server. Silakan coba lagi.'),
        ),
      ),
    );
  });

  test('injects Authorization Bearer token across get, post, upload, and uploadOptional', () async {
    final file = await createTempSampleFile();
    final capturedAuthHeaders = <String>[];

    final client = ApiClient(
      client: _MockHttpClient((request) async {
        capturedAuthHeaders.add(request.headers['Authorization'] ?? '');
        return _jsonStreamedResponse(200, '{"status":"ok"}');
      }),
    )..setAuthToken('secret-token-123');
    addTearDown(client.close);

    await client.get('https://example.test/api/posts/read.php');
    await client.post('https://example.test/api/likes/toggle.php', body: {'post_id': 1});
    await client.upload(
      'https://example.test/api/posts/create.php',
      filePath: file.path,
      fieldName: 'image',
    );
    await client.uploadOptional(
      'https://example.test/api/posts/update.php',
      fields: {'id': '1'},
    );

    expect(capturedAuthHeaders, [
      'Bearer secret-token-123',
      'Bearer secret-token-123',
      'Bearer secret-token-123',
      'Bearer secret-token-123',
    ]);
  });

  test('triggers onUnauthorized on 401 only when Bearer token was sent', () async {
    var unauthorizedCalls = 0;
    final client = ApiClient(
      client: _MockHttpClient(
        (_) async => _jsonStreamedResponse(401, '{"message":"Unauthorized"}'),
      ),
      onUnauthorized: () => unauthorizedCalls++,
    );
    addTearDown(client.close);

    // Without token (e.g. failed login password) -> should NOT trigger onUnauthorized
    await expectLater(
      client.post('https://example.test/api/auth/login.php'),
      throwsA(isA<Exception>()),
    );
    expect(unauthorizedCalls, 0);

    // With token -> MUST trigger onUnauthorized
    client.setAuthToken('expired-token');
    await expectLater(
      client.get('https://example.test/api/posts/read.php'),
      throwsA(isA<Exception>()),
    );
    expect(unauthorizedCalls, 1);
  });
}
