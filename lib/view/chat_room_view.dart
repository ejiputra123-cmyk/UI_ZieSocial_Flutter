// ziesocial/flutter/ziesocial/lib/view/chat_room_view.dart
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:gap/gap.dart';
import 'package:provider/provider.dart';
import 'package:ziesocial/core/notifications_service.dart';
import 'package:ziesocial/viewmodel/chat_viewmodel.dart';
import 'package:ziesocial/viewmodel/login_viewmodel.dart';
import 'package:ziesocial/widget/typing_indicator_bubble.dart';

class ChatRoomView extends StatefulWidget {
  final int targetUserId;
  final String targetUserName;
  final String targetUserAvatar;

  const ChatRoomView({
    super.key,
    required this.targetUserId,
    required this.targetUserName,
    required this.targetUserAvatar,
  });

  @override
  State<ChatRoomView> createState() => _ChatRoomViewState();
}

class _ChatRoomViewState extends State<ChatRoomView> {
  final TextEditingController _textController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  int? currentUserId;
  ChatViewModel? _chatViewModel;
  Timer? _pollingTimer;

  @override
  void initState() {
    super.initState();
    NotificationService.instance.setActiveChatTarget(widget.targetUserId);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final user = context.read<LoginViewModel>().user;
      if (user != null) {
        final parsedId = int.tryParse(user.id);
        setState(() {
          currentUserId = parsedId;
        });
        if (parsedId != null) {
          final vm = context.read<ChatViewModel>();
          vm.setActiveRoom(widget.targetUserId);
          vm.initPusher(parsedId);
          vm.fetchRoomMessages(
            senderId: parsedId,
            receiverId: widget.targetUserId,
          );
          _startPolling(parsedId);
        }
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _chatViewModel = context.read<ChatViewModel>();
  }

  void _startPolling(int uid) {
    _pollingTimer?.cancel();
    _pollingTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      if (!mounted) return;
      final vm = _chatViewModel;
      if (vm != null && !vm.isSending && !vm.isLoadingRoom) {
        vm.fetchRoomMessages(
          senderId: uid,
          receiverId: widget.targetUserId,
          isInitial: false,
        );
      }
    });
  }

  @override
  void dispose() {
    _pollingTimer?.cancel();
    NotificationService.instance.setActiveChatTarget(null);
    if (currentUserId != null) {
      _chatViewModel?.stopTyping(
        senderId: currentUserId!,
        receiverId: widget.targetUserId,
      );
    }
    _chatViewModel?.setActiveRoom(null);
    _textController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _sendMessage() async {
    final text = _textController.text;
    final user = context.read<LoginViewModel>().user;
    final uid = currentUserId ?? (user != null ? int.tryParse(user.id) : null);
    if (text.trim().isEmpty || uid == null) return;

    _textController.clear();

    final success = await context.read<ChatViewModel>().sendMessage(
      senderId: uid,
      receiverId: widget.targetUserId,
      text: text,
    );

    if (!mounted) return;

    if (!success) {
      final err = context.read<ChatViewModel>().errorMessage;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(err ?? 'Gagal mengirim pesan.')),
      );
      return;
    }

    if (_scrollController.hasClients) {
      _scrollController.animateTo(
        0.0,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final chatVM = context.watch<ChatViewModel>();
    final loginUser = context.watch<LoginViewModel>().user;
    final effectiveUserId =
        currentUserId ??
        (loginUser != null ? int.tryParse(loginUser.id) : null);

    return Scaffold(
      backgroundColor: const Color(0xFFF9FAFB),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 1,
        iconTheme: const IconThemeData(color: Color(0xFF1F2937)),
        title: Row(
          children: [
            CircleAvatar(
              radius: 16,
              backgroundImage: NetworkImage(widget.targetUserAvatar),
            ),
            const Gap(10),
            Text(
              widget.targetUserName,
              style: const TextStyle(
                color: Color(0xFF1F2937),
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: chatVM.isLoadingRoom
                ? const Center(child: CircularProgressIndicator())
                : ListView.builder(
                    controller: _scrollController,
                    reverse: true,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 16,
                    ),
                    itemCount: chatVM.roomMessages.length + 1,
                    itemBuilder: (context, index) {
                      if (index == 0) {
                        return TypingIndicatorBubble(
                          isVisible: chatVM.isActiveTargetTyping,
                          userName: widget.targetUserName,
                        );
                      }

                      final msgList = chatVM.roomMessages.reversed.toList();
                      final msg = msgList[index - 1];
                      final isMe = msg.senderId == effectiveUserId;

                      return Align(
                        alignment: isMe
                            ? Alignment.centerRight
                            : Alignment.centerLeft,
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 8, top: 2),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          constraints: BoxConstraints(
                            maxWidth: MediaQuery.of(context).size.width * 0.75,
                          ),
                          decoration: BoxDecoration(
                            color: isMe
                                ? const Color(0xFF4F46E5)
                                : Colors.white,
                            borderRadius: BorderRadius.only(
                              topLeft: const Radius.circular(16),
                              topRight: const Radius.circular(16),
                              bottomLeft: Radius.circular(isMe ? 16 : 4),
                              bottomRight: Radius.circular(isMe ? 4 : 16),
                            ),
                            boxShadow: [
                              if (!isMe)
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.04),
                                  blurRadius: 4,
                                  offset: const Offset(0, 1),
                                ),
                            ],
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                msg.text,
                                style: TextStyle(
                                  color: isMe
                                      ? Colors.white
                                      : const Color(0xFF1F2937),
                                  fontSize: 14,
                                ),
                              ),
                              const Gap(4),
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    msg.formattedTime,
                                    style: TextStyle(
                                      color: isMe
                                          ? Colors.white.withValues(alpha: 0.7)
                                          : const Color(0xFF9CA3AF),
                                      fontSize: 10,
                                    ),
                                  ),
                                  if (isMe) ...[
                                    const Gap(4),
                                    Icon(
                                      Icons.done_all,
                                      size: 14,
                                      color: msg.isRead
                                          ? const Color(0xFF60A5FA)
                                          : Colors.white.withValues(alpha: 0.7),
                                    ),
                                  ],
                                ],
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),

          // Chat Input Form
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(top: BorderSide(color: Color(0xFFE5E7EB))),
            ),
            child: SafeArea(
              top: false,
              child: Row(
                children: [
                  Expanded(
                    child: Container(
                      decoration: BoxDecoration(
                        color: const Color(0xFFF3F4F6),
                        borderRadius: BorderRadius.circular(24),
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: TextField(
                        controller: _textController,
                        maxLines: 4,
                        minLines: 1,
                        onChanged: (value) {
                          if (effectiveUserId == null) return;
                          _chatViewModel?.onUserTypingChanged(
                            senderId: effectiveUserId,
                            receiverId: widget.targetUserId,
                            text: value,
                          );
                        },
                        decoration: const InputDecoration(
                          hintText: 'Ketik pesan...',
                          border: InputBorder.none,
                          hintStyle: TextStyle(color: Color(0xFF9CA3AF)),
                        ),
                      ),
                    ),
                  ),
                  const Gap(8),
                  CircleAvatar(
                    backgroundColor: const Color(0xFF4F46E5),
                    radius: 22,
                    child: IconButton(
                      icon: chatVM.isSending
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                color: Colors.white,
                                strokeWidth: 2,
                              ),
                            )
                          : const Icon(
                              Icons.send_rounded,
                              color: Colors.white,
                              size: 20,
                            ),
                      onPressed: chatVM.isSending ? null : _sendMessage,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

