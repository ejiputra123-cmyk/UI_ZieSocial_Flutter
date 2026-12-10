import 'package:flutter_test/flutter_test.dart';
import 'package:ziesocial/core/network.dart';
import 'package:ziesocial/viewmodel/chat_viewmodel.dart';

class _FakeChatApiClient extends ApiClient {
  final List<String> requestedUrls = [];
  final Future<Map<String, dynamic>> Function(Uri uri) onGet;

  _FakeChatApiClient(this.onGet);

  @override
  Future<Map<String, dynamic>> get(
    String url, {
    Map<String, String>? headers,
    Duration? timeout,
  }) async {
    requestedUrls.add(url);
    return onGet(Uri.parse(url));
  }
}

Map<String, dynamic> _msgJson(
  int id, {
  int senderId = 1,
  int receiverId = 2,
  String text = '',
  bool isRead = false,
}) {
  return {
    'id': id,
    'sender_id': senderId,
    'receiver_id': receiverId,
    'text': text.isEmpty ? 'Msg $id' : text,
    'is_read': isRead,
    'create_date': '2026-12-10 10:00:00',
  };
}

void main() {
  test(
    'fetchRoomMessages initial sets messages, hasMoreRoomMessages, and oldestRoomMessageId',
    () async {
      final api = _FakeChatApiClient((uri) async {
        expect(uri.queryParameters['sender_id'], '1');
        expect(uri.queryParameters['receiver_id'], '2');
        expect(uri.queryParameters['limit'], '30');
        expect(uri.queryParameters['before_id'], isNull);

        return {
          'data': [_msgJson(20), _msgJson(21)],
          'has_more': true,
          'oldest_id': 20,
        };
      });

      final vm = ChatViewModel(api);
      addTearDown(vm.dispose);

      await vm.fetchRoomMessages(senderId: 1, receiverId: 2);

      expect(vm.roomMessages.map((m) => m.id), [20, 21]);
      expect(vm.hasMoreRoomMessages, isTrue);
      expect(vm.oldestRoomMessageId, 20);
      expect(vm.isLoadingRoom, isFalse);
    },
  );

  test(
    'loadOlderRoomMessages uses before_id, merges without duplicates, and stops when has_more is false',
    () async {
      final api = _FakeChatApiClient((uri) async {
        final beforeId = uri.queryParameters['before_id'];
        if (beforeId == null) {
          return {
            'data': [_msgJson(20), _msgJson(21)],
            'has_more': true,
            'oldest_id': 20,
          };
        }
        expect(beforeId, '20');
        return {
          // Include overlapping id 20 to verify deduplication
          'data': [_msgJson(18), _msgJson(19), _msgJson(20)],
          'has_more': false,
          'oldest_id': 18,
        };
      });

      final vm = ChatViewModel(api);
      addTearDown(vm.dispose);

      await vm.fetchRoomMessages(senderId: 1, receiverId: 2);
      await vm.loadOlderRoomMessages(senderId: 1, receiverId: 2);

      expect(vm.roomMessages.map((m) => m.id), [18, 19, 20, 21]);
      expect(vm.oldestRoomMessageId, 18);
      expect(vm.hasMoreRoomMessages, isFalse);

      // Should NOT trigger an extra API call when hasMoreRoomMessages == false
      final callCountBefore = api.requestedUrls.length;
      await vm.loadOlderRoomMessages(senderId: 1, receiverId: 2);
      expect(api.requestedUrls.length, callCountBefore);
    },
  );

  test(
    'fetchRoomMessages with isInitial: false merges updates and keeps older paginated messages',
    () async {
      var syncCall = 0;
      final api = _FakeChatApiClient((uri) async {
        final beforeId = uri.queryParameters['before_id'];
        if (beforeId != null) {
          return {
            'data': [_msgJson(18), _msgJson(19)],
            'has_more': false,
            'oldest_id': 18,
          };
        }
        syncCall++;
        if (syncCall == 1) {
          return {
            'data': [_msgJson(20, isRead: false), _msgJson(21, isRead: false)],
            'has_more': true,
            'oldest_id': 20,
          };
        }
        // Fallback / reconnect sync updates id 21 to isRead: true and adds id 22
        return {
          'data': [_msgJson(20, isRead: true), _msgJson(21, isRead: true), _msgJson(22)],
          'has_more': true,
          'oldest_id': 20,
        };
      });

      final vm = ChatViewModel(api);
      addTearDown(vm.dispose);

      await vm.fetchRoomMessages(senderId: 1, receiverId: 2);
      await vm.loadOlderRoomMessages(senderId: 1, receiverId: 2);
      expect(vm.roomMessages.map((m) => m.id), [18, 19, 20, 21]);

      await vm.fetchRoomMessages(
        senderId: 1,
        receiverId: 2,
        isInitial: false,
      );

      expect(vm.roomMessages.map((m) => m.id), [18, 19, 20, 21, 22]);
      expect(vm.roomMessages.firstWhere((m) => m.id == 21).isRead, isTrue);
    },
  );

  test(
    'handleConnectionStateChange tracks isPusherConnected and triggers reconnect sync',
    () async {
      final api = _FakeChatApiClient((_) async {
        return {
          'data': [_msgJson(10)],
          'has_more': false,
          'oldest_id': 10,
        };
      });

      final vm = ChatViewModel(api);
      addTearDown(vm.dispose);

      // Seed active room and _currentUserId
      await vm.fetchRoomMessages(senderId: 1, receiverId: 2);
      vm.setActiveRoom(2);
      expect(api.requestedUrls.length, 1);
      expect(vm.isPusherConnected, isFalse);

      vm.handleConnectionStateChange('CONNECTED', 'CONNECTING');
      await Future<void>.delayed(Duration.zero);

      expect(vm.isPusherConnected, isTrue);
      expect(api.requestedUrls.length, 2);

      vm.handleConnectionStateChange('DISCONNECTED', 'CONNECTED');
      expect(vm.isPusherConnected, isFalse);
    },
  );
}
