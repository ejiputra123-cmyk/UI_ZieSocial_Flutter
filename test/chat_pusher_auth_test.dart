import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ziesocial/core/constants.dart';
import 'package:ziesocial/core/network.dart';
import 'package:ziesocial/viewmodel/chat_viewmodel.dart';

void main() {
  test('privateChatChannel formats private-chat-<id>', () {
    expect(ChatViewModel.privateChatChannel(42), 'private-chat-42');
  });

  test(
    'authorizePusherChannel sends Bearer token and channel payload to pusherAuth',
    () async {
      late http.Request capturedRequest;
      final mockClient = MockClient((request) async {
        capturedRequest = request;
        return http.Response(
          jsonEncode({'auth': 'dbf08c04e11c4ea523bc:mock_signature'}),
          200,
        );
      });

      final apiClient = ApiClient(client: mockClient);
      apiClient.setAuthToken('secret-bearer-token');

      final vm = ChatViewModel(apiClient);
      addTearDown(() {
        vm.dispose();
        apiClient.close();
      });

      final result = await vm.authorizePusherChannel(
        'private-chat-42',
        '123.456',
      );

      expect(capturedRequest.method, 'POST');
      expect(capturedRequest.url.toString(), ApiConstants.pusherAuth);
      expect(
        capturedRequest.headers['Authorization'],
        'Bearer secret-bearer-token',
      );
      expect(jsonDecode(capturedRequest.body), {
        'channel_name': 'private-chat-42',
        'socket_id': '123.456',
      });
      expect(result, {'auth': 'dbf08c04e11c4ea523bc:mock_signature'});
    },
  );
}
