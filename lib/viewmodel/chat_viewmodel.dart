// ziesocial/flutter/ziesocial/lib/viewmodel/chat_viewmodel.dart
import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:pusher_channels_flutter/pusher_channels_flutter.dart';
import 'package:ziesocial/core/constants.dart';
import 'package:ziesocial/core/network.dart';
import 'package:ziesocial/model/chat_model.dart';

class ChatViewModel extends ChangeNotifier {
  final ApiClient _apiClient;
  final PusherChannelsFlutter _pusher = PusherChannelsFlutter.getInstance();

  ChatViewModel(this._apiClient);

  List<ChatInboxModel> _inboxList = [];
  List<ChatMessageModel> _roomMessages = [];
  bool _isLoadingInbox = false;
  bool _isLoadingRoom = false;
  bool _isSending = false;
  bool _isPusherInitialized = false;
  bool _isPusherConnected = false;
  bool _hasMoreRoomMessages = false;
  bool _isLoadingOlderMessages = false;
  int? _oldestRoomMessageId;
  String? _errorMessage;

  int? _currentUserId;
  int? _activeRoomTargetId;

  // State typing indicator (incoming & outgoing)
  final Set<int> _typingUserIds = {};
  final Map<int, Timer> _typingTimeoutTimers = {};
  Timer? _stopTypingDebounceTimer;
  DateTime? _lastTypingSentAt;
  bool _isLocalUserTyping = false;

  static const Duration _incomingTypingTimeout = Duration(seconds: 4);
  static const Duration _typingThrottleInterval = Duration(seconds: 2);
  static const Duration _stopTypingDebounce = Duration(seconds: 2);

  List<ChatInboxModel> get inboxList => _inboxList;
  List<ChatMessageModel> get roomMessages => _roomMessages;
  bool get isLoadingInbox => _isLoadingInbox;
  bool get isLoadingRoom => _isLoadingRoom;
  bool get isSending => _isSending;
  bool get isPusherConnected => _isPusherConnected;
  bool get hasMoreRoomMessages => _hasMoreRoomMessages;
  bool get isLoadingOlderMessages => _isLoadingOlderMessages;
  int? get oldestRoomMessageId => _oldestRoomMessageId;
  String? get errorMessage => _errorMessage;

  bool get isActiveTargetTyping =>
      _activeRoomTargetId != null &&
      _typingUserIds.contains(_activeRoomTargetId);

  bool isUserTyping(int userId) => _typingUserIds.contains(userId);

  static String privateChatChannel(int userId) => 'private-chat-$userId';

  @visibleForTesting
  Future<Map<String, dynamic>> authorizePusherChannel(
    String channelName,
    String socketId,
  ) async {
    final response = await _apiClient.post(
      ApiConstants.pusherAuth,
      body: {'channel_name': channelName, 'socket_id': socketId},
    );
    return response;
  }

  // --- Pusher Initialization ---
  Future<void> initPusher(int userId) async {
    if (_currentUserId == userId && _isPusherInitialized) return;

    final previousUserId = _currentUserId;
    _currentUserId = userId;

    try {
      if (!_isPusherInitialized) {
        await _pusher.init(
          apiKey: "dbf08c04e11c4ea523bc",
          cluster: "ap1",
          onEvent: _onPusherEvent,
          onConnectionStateChange: handleConnectionStateChange,
          onAuthorizer: (channelName, socketId, options) =>
              authorizePusherChannel(channelName, socketId),
        );
        _isPusherInitialized = true;
      } else if (previousUserId != null && previousUserId != userId) {
        try {
          await _pusher.unsubscribe(
            channelName: privateChatChannel(previousUserId),
          );
        } catch (_) {}
      }

      await _pusher.subscribe(channelName: privateChatChannel(userId));
      await _pusher.connect();
    } catch (e) {
      debugPrint("Pusher Init Error: $e");
    }
  }

  @visibleForTesting
  void handleConnectionStateChange(dynamic currentState, dynamic previousState) {
    final wasConnected = _isPusherConnected;
    final nowConnected = currentState?.toString().toUpperCase() == 'CONNECTED';
    _isPusherConnected = nowConnected;

    if (wasConnected != nowConnected) {
      notifyListeners();
    }

    if (!wasConnected &&
        nowConnected &&
        _activeRoomTargetId != null &&
        _currentUserId != null &&
        !_isLoadingRoom) {
      unawaited(
        fetchRoomMessages(
          senderId: _currentUserId!,
          receiverId: _activeRoomTargetId!,
          isInitial: false,
        ),
      );
    }
  }

  Map<String, dynamic>? _decodeEventData(dynamic rawData) {
    if (rawData == null) return null;
    if (rawData is String) {
      return Map<String, dynamic>.from(jsonDecode(rawData));
    }
    if (rawData is Map) {
      return Map<String, dynamic>.from(rawData);
    }
    return null;
  }

  void _onPusherEvent(PusherEvent event) {
    if (event.eventName == 'typing') {
      try {
        final data = _decodeEventData(event.data);
        if (data == null) return;

        final senderId = int.tryParse(data['sender_id'].toString()) ?? 0;
        if (senderId <= 0 || senderId == _currentUserId) return;

        final rawTyping = data['is_typing'];
        final isTyping =
            rawTyping == true || rawTyping == 1 || rawTyping == 'true';
        _handleIncomingTyping(senderId, isTyping);
      } catch (e) {
        debugPrint("Error parsing Pusher typing event: $e");
      }
      return;
    }

    if (event.eventName == 'new-message') {
      try {
        final data = _decodeEventData(event.data);
        if (data == null) return;

        final senderId = int.tryParse(data['sender_id'].toString()) ?? 0;
        final receiverId = int.tryParse(data['receiver_id'].toString()) ?? 0;

        // Matikan indikator typing segera setelah pesan baru dari pengirim masuk
        if (senderId > 0) {
          _clearIncomingTyping(senderId);
        }

        // Cek apakah event ini ditujukan untuk/dari room yang sedang dibuka
        if ((_activeRoomTargetId == senderId ||
                _activeRoomTargetId == receiverId) &&
            _currentUserId != null) {
          final newMessage = ChatMessageModel.fromJson(data);

          final isDuplicate = _roomMessages.any(
            (msg) => msg.id == newMessage.id && newMessage.id != 0,
          );

          if (!isDuplicate) {
            _roomMessages.add(newMessage);
            notifyListeners();
          }

          // Sinkronkan ke database untuk memastikan daftar pesan & status 'is_read'
          fetchRoomMessages(
            senderId: _currentUserId!,
            receiverId: _activeRoomTargetId!,
            isInitial: false,
          );
        }

        // Selalu refresh inbox di background agar pesan terakhir & unread count ter-update
        if (_currentUserId != null) {
          fetchInbox(_currentUserId!, isInitial: false);
        }
      } catch (e) {
        debugPrint("Error parsing Pusher event: $e");
      }
    }
  }

  void _handleIncomingTyping(int senderId, bool isTyping) {
    _typingTimeoutTimers[senderId]?.cancel();
    _typingTimeoutTimers.remove(senderId);

    if (isTyping) {
      final changed = _typingUserIds.add(senderId);
      _typingTimeoutTimers[senderId] = Timer(_incomingTypingTimeout, () {
        _clearIncomingTyping(senderId);
      });
      if (changed) notifyListeners();
    } else {
      _clearIncomingTyping(senderId);
    }
  }

  void _clearIncomingTyping(int senderId) {
    _typingTimeoutTimers[senderId]?.cancel();
    _typingTimeoutTimers.remove(senderId);
    if (_typingUserIds.remove(senderId)) {
      notifyListeners();
    }
  }

  // Throttle is_typing: true & debounce is_typing: false untuk user lokal
  void onUserTypingChanged({
    required int senderId,
    required int receiverId,
    required String text,
  }) {
    if (text.trim().isEmpty) {
      stopTyping(senderId: senderId, receiverId: receiverId);
      return;
    }

    final now = DateTime.now();
    final shouldSendTyping =
        !_isLocalUserTyping ||
        _lastTypingSentAt == null ||
        now.difference(_lastTypingSentAt!) >= _typingThrottleInterval;

    if (shouldSendTyping) {
      _isLocalUserTyping = true;
      _lastTypingSentAt = now;
      unawaited(
        _sendTypingEvent(
          senderId: senderId,
          receiverId: receiverId,
          isTyping: true,
        ),
      );
    }

    _stopTypingDebounceTimer?.cancel();
    _stopTypingDebounceTimer = Timer(_stopTypingDebounce, () {
      stopTyping(senderId: senderId, receiverId: receiverId);
    });
  }

  void stopTyping({required int senderId, required int receiverId}) {
    _stopTypingDebounceTimer?.cancel();
    _stopTypingDebounceTimer = null;

    if (!_isLocalUserTyping) return;
    _isLocalUserTyping = false;
    _lastTypingSentAt = null;

    unawaited(
      _sendTypingEvent(
        senderId: senderId,
        receiverId: receiverId,
        isTyping: false,
      ),
    );
  }

  Future<void> _sendTypingEvent({
    required int senderId,
    required int receiverId,
    required bool isTyping,
  }) async {
    try {
      await _apiClient.post(
        ApiConstants.typing,
        body: {
          'sender_id': senderId,
          'receiver_id': receiverId,
          'is_typing': isTyping,
        },
      );
    } catch (e) {
      debugPrint('Typing event error: $e');
    }
  }

  // Tandai user ID lawan bicara yang sedang terbuka
  void setActiveRoom(int? targetId) {
    final previousTargetId = _activeRoomTargetId;
    if (previousTargetId != null &&
        previousTargetId != targetId &&
        _currentUserId != null) {
      stopTyping(senderId: _currentUserId!, receiverId: previousTargetId);
    }
    if (previousTargetId != targetId) {
      _hasMoreRoomMessages = false;
      _isLoadingOlderMessages = false;
      _oldestRoomMessageId = null;
    }
    _activeRoomTargetId = targetId;
  }

  Future<void> disconnectPusher() async {
    _stopTypingDebounceTimer?.cancel();
    _stopTypingDebounceTimer = null;
    for (final timer in _typingTimeoutTimers.values) {
      timer.cancel();
    }
    _typingTimeoutTimers.clear();
    _typingUserIds.clear();
    _isLocalUserTyping = false;
    _lastTypingSentAt = null;
    _isPusherConnected = false;

    try {
      if (_currentUserId != null) {
        await _pusher.unsubscribe(
          channelName: privateChatChannel(_currentUserId!),
        );
      }
      await _pusher.disconnect();
    } catch (_) {}
    _currentUserId = null;
    _isPusherInitialized = false;
  }

  @override
  void dispose() {
    _stopTypingDebounceTimer?.cancel();
    for (final timer in _typingTimeoutTimers.values) {
      timer.cancel();
    }
    _typingTimeoutTimers.clear();
    super.dispose();
  }

  // --- Inbox ---
  Future<void> fetchInbox(int userId, {bool isInitial = true}) async {
    if (isInitial) {
      _isLoadingInbox = true;
      _errorMessage = null;
      notifyListeners();
    }

    try {
      final response = await _apiClient.get(
        '${ApiConstants.readInbox}?user_id=$userId',
      );
      final List<dynamic> data = response['data'] ?? [];
      _inboxList = data.map((item) => ChatInboxModel.fromJson(item)).toList();
    } catch (e) {
      if (isInitial) {
        _errorMessage = e.toString().replaceFirst('Exception: ', '');
      }
    } finally {
      if (isInitial) {
        _isLoadingInbox = false;
      }
      notifyListeners();
    }
  }

  // --- Room Chat ---
  int? _parseInt(dynamic raw) {
    if (raw is int) return raw;
    if (raw == null) return null;
    return int.tryParse(raw.toString());
  }

  void _mergeRoomMessages(List<ChatMessageModel> incoming) {
    if (incoming.isEmpty) return;

    final byId = <int, ChatMessageModel>{};
    final unkeyed = <ChatMessageModel>[];

    for (final existing in _roomMessages) {
      if (existing.id > 0) {
        byId[existing.id] = existing;
      } else {
        unkeyed.add(existing);
      }
    }

    for (final msg in incoming) {
      if (msg.id > 0) {
        byId[msg.id] = msg;
      } else {
        unkeyed.add(msg);
      }
    }

    final merged = byId.values.toList()..sort((a, b) => a.id.compareTo(b.id));
    merged.addAll(unkeyed);
    _roomMessages = merged;

    if (byId.isNotEmpty) {
      _oldestRoomMessageId = merged.first.id;
    }
  }

  Future<void> fetchRoomMessages({
    required int senderId,
    required int receiverId,
    bool isInitial = true,
    int limit = 30,
  }) async {
    _currentUserId ??= senderId;

    if (isInitial) {
      _isLoadingRoom = true;
      _errorMessage = null;
      notifyListeners();
    }

    try {
      final response = await _apiClient.get(
        '${ApiConstants.readMessages}?sender_id=$senderId&receiver_id=$receiverId&limit=$limit',
      );
      final List<dynamic> data = response['data'] ?? [];
      final fetched = data
          .map((item) => ChatMessageModel.fromJson(item))
          .toList();
      final responseHasMore = response['has_more'] == true;
      final responseOldestId = _parseInt(response['oldest_id']);

      if (isInitial) {
        _roomMessages = fetched;
        _hasMoreRoomMessages = responseHasMore;
        _oldestRoomMessageId =
            responseOldestId ?? (fetched.isNotEmpty ? fetched.first.id : null);
      } else {
        _mergeRoomMessages(fetched);
        if (_oldestRoomMessageId == null && fetched.isNotEmpty) {
          _oldestRoomMessageId = responseOldestId ?? fetched.first.id;
          _hasMoreRoomMessages = responseHasMore;
        }
      }
    } catch (e) {
      if (isInitial) {
        _errorMessage = e.toString().replaceFirst('Exception: ', '');
      }
    } finally {
      if (isInitial) {
        _isLoadingRoom = false;
      }
      notifyListeners();
    }
  }

  Future<void> loadOlderRoomMessages({
    required int senderId,
    required int receiverId,
    int limit = 30,
  }) async {
    if (_isLoadingOlderMessages ||
        !_hasMoreRoomMessages ||
        _oldestRoomMessageId == null) {
      return;
    }

    final beforeId = _oldestRoomMessageId!;
    _isLoadingOlderMessages = true;
    notifyListeners();

    try {
      final response = await _apiClient.get(
        '${ApiConstants.readMessages}?sender_id=$senderId&receiver_id=$receiverId&limit=$limit&before_id=$beforeId',
      );
      if (_activeRoomTargetId != null && _activeRoomTargetId != receiverId) {
        return;
      }

      final List<dynamic> data = response['data'] ?? [];
      final older = data
          .map((item) => ChatMessageModel.fromJson(item))
          .toList();

      _mergeRoomMessages(older);
      _hasMoreRoomMessages = response['has_more'] == true;
      final responseOldestId = _parseInt(response['oldest_id']);
      if (responseOldestId != null) {
        _oldestRoomMessageId = responseOldestId;
      } else if (_roomMessages.isNotEmpty) {
        _oldestRoomMessageId = _roomMessages.first.id;
      }
    } catch (e) {
      debugPrint('Load older messages error: $e');
    } finally {
      _isLoadingOlderMessages = false;
      notifyListeners();
    }
  }

  Future<bool> sendMessage({
    required int senderId,
    required int receiverId,
    String text = '',
    String? imagePath,
    String? audioPath,
    int? audioDuration,
  }) async {
    final trimmedText = text.trim();
    final hasImage = imagePath != null && imagePath.isNotEmpty;
    final hasAudio = audioPath != null && audioPath.isNotEmpty;
    if (trimmedText.isEmpty && !hasImage && !hasAudio) return false;

    stopTyping(senderId: senderId, receiverId: receiverId);

    _isSending = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final Map<String, dynamic> response;

      if (hasAudio) {
        response = await _apiClient.uploadOptional(
          ApiConstants.createMessage,
          filePath: audioPath,
          fieldName: 'audio',
          fields: {
            'sender_id': senderId.toString(),
            'receiver_id': receiverId.toString(),
            'text': trimmedText,
            'audio_duration': (audioDuration ?? 0).toString(),
          },
        );
      } else if (hasImage) {
        response = await _apiClient.uploadOptional(
          ApiConstants.createMessage,
          filePath: imagePath,
          fieldName: 'image',
          fields: {
            'sender_id': senderId.toString(),
            'receiver_id': receiverId.toString(),
            'text': trimmedText,
          },
        );
      } else {
        response = await _apiClient.post(
          ApiConstants.createMessage,
          body: {
            'sender_id': senderId,
            'receiver_id': receiverId,
            'text': trimmedText,
          },
        );
      }

      // Jika backend mengembalikan objek data pesan baru, tambahkan langsung (Optimistic/Instant UI)
      if (response['data'] is Map) {
        final createdMsg = ChatMessageModel.fromJson(
          Map<String, dynamic>.from(response['data'] as Map),
        );
        final isDuplicate = _roomMessages.any(
          (msg) => msg.id == createdMsg.id && createdMsg.id != 0,
        );
        if (!isDuplicate) {
          _roomMessages.add(createdMsg);
          notifyListeners();
        }
      }

      // Langsung sinkronkan pesan di room & inbox dari database tanpa bergantung penuh pada Pusher
      await fetchRoomMessages(
        senderId: senderId,
        receiverId: receiverId,
        isInitial: false,
      );
      fetchInbox(senderId, isInitial: false);

      return true;
    } catch (e) {
      _errorMessage = e.toString().replaceFirst('Exception: ', '');
      return false;
    } finally {
      _isSending = false;
      notifyListeners();
    }
  }
}


