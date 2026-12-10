// ziesocial/flutter/ziesocial/lib/view/chat_room_view.dart
import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:gap/gap.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:ziesocial/core/notifications_service.dart';
import 'package:ziesocial/core/voice_note_service.dart';
import 'package:ziesocial/model/chat_model.dart';
import 'package:ziesocial/viewmodel/chat_viewmodel.dart';
import 'package:ziesocial/viewmodel/login_viewmodel.dart';
import 'package:ziesocial/widget/chat_image_viewer.dart';
import 'package:ziesocial/widget/typing_indicator_bubble.dart';
import 'package:ziesocial/widget/voice_note_bubble.dart';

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

class _ChatRoomViewState extends State<ChatRoomView>
    with SingleTickerProviderStateMixin {
  final TextEditingController _textController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final ImagePicker _picker = ImagePicker();
  final VoiceNoteRecorderService _recorderService = VoiceNoteRecorderService();

  int? currentUserId;
  ChatViewModel? _chatViewModel;
  Timer? _pollingTimer;
  XFile? _selectedImage;

  bool _isRecording = false;
  int _recordSeconds = 0;
  Timer? _recordTimer;
  StreamSubscription<double>? _amplitudeSub;
  final List<double> _amplitudeBars = List<double>.filled(16, 0.12);
  late final AnimationController _recordDotController;

  @override
  void initState() {
    super.initState();
    _recordDotController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _scrollController.addListener(_onScroll);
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
    _pollingTimer = Timer.periodic(const Duration(seconds: 25), (_) {
      if (!mounted) return;
      final vm = _chatViewModel;
      // Polling hanya sebagai fallback saat Pusher sedang terputus
      if (vm != null &&
          !vm.isPusherConnected &&
          !vm.isSending &&
          !vm.isLoadingRoom) {
        vm.fetchRoomMessages(
          senderId: uid,
          receiverId: widget.targetUserId,
          isInitial: false,
        );
      }
    });
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final uid = currentUserId;
    final vm = _chatViewModel;
    if (uid == null || vm == null) return;
    if (!vm.hasMoreRoomMessages ||
        vm.isLoadingOlderMessages ||
        vm.isLoadingRoom) {
      return;
    }

    final position = _scrollController.position;
    if (position.pixels >= position.maxScrollExtent - 160) {
      unawaited(
        vm.loadOlderRoomMessages(
          senderId: uid,
          receiverId: widget.targetUserId,
        ),
      );
    }
  }

  @override
  void dispose() {
    _pollingTimer?.cancel();
    _recordTimer?.cancel();
    _amplitudeSub?.cancel();
    _recordDotController.dispose();
    unawaited(_recorderService.dispose());
    VoiceNotePlaybackCoordinator.instance.stopAll();
    NotificationService.instance.setActiveChatTarget(null);
    if (currentUserId != null) {
      _chatViewModel?.stopTyping(
        senderId: currentUserId!,
        receiverId: widget.targetUserId,
      );
    }
    _chatViewModel?.setActiveRoom(null);
    _textController.dispose();
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  void _showSnackBar(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _pickImage(ImageSource source) async {
    try {
      final image = await _picker.pickImage(
        source: source,
        imageQuality: 80,
        maxWidth: 1600,
      );
      if (image == null || !mounted) return;

      final file = File(image.path);
      final sizeBytes = await file.length();
      if (sizeBytes > 5 * 1024 * 1024) {
        _showSnackBar('Ukuran foto maksimal 5MB.');
        return;
      }

      final ext = image.path.split('.').last.toLowerCase();
      if (ext != 'jpg' && ext != 'jpeg' && ext != 'png' && ext != 'webp') {
        _showSnackBar('Format foto harus JPG, PNG, atau WEBP.');
        return;
      }

      setState(() => _selectedImage = image);
    } catch (_) {
      _showSnackBar(
        source == ImageSource.camera
            ? 'Tidak dapat mengakses kamera. Periksa izin kamera.'
            : 'Tidak dapat membuka galeri. Periksa izin penyimpanan.',
      );
    }
  }

  void _showImageSourceSheet() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE5E7EB),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                ListTile(
                  leading: const Icon(
                    Icons.photo_library_outlined,
                    color: Color(0xFF4D3BCE),
                  ),
                  title: const Text(
                    'Pilih dari Galeri',
                    style: TextStyle(fontWeight: FontWeight.w500),
                  ),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    _pickImage(ImageSource.gallery);
                  },
                ),
                ListTile(
                  leading: const Icon(
                    Icons.camera_alt_outlined,
                    color: Color(0xFF4D3BCE),
                  ),
                  title: const Text(
                    'Ambil dari Kamera',
                    style: TextStyle(fontWeight: FontWeight.w500),
                  ),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    _pickImage(ImageSource.camera);
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _startRecording() async {
    if (_isRecording) return;

    try {
      final hasPermission = await _recorderService.hasPermission();
      if (!mounted) return;
      if (!hasPermission) {
        _showSnackBar(
          'Izin mikrofon ditolak. Aktifkan izin mikrofon di pengaturan perangkat untuk mengirim pesan suara.',
        );
        return;
      }

      HapticFeedback.lightImpact();
      await _recorderService.startRecording();
      if (!mounted) return;

      final reduceMotion = MediaQuery.disableAnimationsOf(context);
      setState(() {
        _isRecording = true;
        _recordSeconds = 0;
        for (int i = 0; i < _amplitudeBars.length; i++) {
          _amplitudeBars[i] = 0.12;
        }
      });

      if (!reduceMotion) {
        _recordDotController.repeat(reverse: true);
      }

      _recordTimer?.cancel();
      _recordTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        setState(() => _recordSeconds += 1);
      });

      await _amplitudeSub?.cancel();
      _amplitudeSub = _recorderService.amplitudeStream.listen((normalized) {
        if (!mounted) return;
        setState(() {
          _amplitudeBars.removeAt(0);
          _amplitudeBars.add(normalized);
        });
      });
    } catch (_) {
      await _cleanupRecordingState();
      _showSnackBar('Gagal memulai rekaman suara.');
    }
  }

  Future<void> _cancelRecording() async {
    await _recorderService.cancelRecording();
    await _cleanupRecordingState();
  }

  Future<void> _sendVoiceNote() async {
    if (!_isRecording) return;

    final user = context.read<LoginViewModel>().user;
    final uid = currentUserId ?? (user != null ? int.tryParse(user.id) : null);
    final durationSecs = _recordSeconds;

    if (durationSecs < 1) {
      await _cancelRecording();
      _showSnackBar('Rekaman terlalu singkat.');
      return;
    }

    HapticFeedback.lightImpact();
    final recordedPath = await _recorderService.stopRecording();
    await _cleanupRecordingState();

    if (recordedPath == null || uid == null || !mounted) {
      await _recorderService.deleteTempFile(recordedPath);
      return;
    }

    final success = await context.read<ChatViewModel>().sendMessage(
      senderId: uid,
      receiverId: widget.targetUserId,
      audioPath: recordedPath,
      audioDuration: durationSecs,
    );

    await _recorderService.deleteTempFile(recordedPath);

    if (!mounted) return;

    if (!success) {
      final err = context.read<ChatViewModel>().errorMessage;
      _showSnackBar(err ?? 'Gagal mengirim pesan suara.');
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

  Future<void> _cleanupRecordingState() async {
    _recordTimer?.cancel();
    _recordTimer = null;
    await _amplitudeSub?.cancel();
    _amplitudeSub = null;
    _recordDotController.stop();
    _recordDotController.value = 1.0;
    if (mounted) {
      setState(() {
        _isRecording = false;
        _recordSeconds = 0;
      });
    }
  }

  Future<void> _sendMessage() async {
    final text = _textController.text;
    final selectedImage = _selectedImage;
    final user = context.read<LoginViewModel>().user;
    final uid = currentUserId ?? (user != null ? int.tryParse(user.id) : null);
    if ((text.trim().isEmpty && selectedImage == null) || uid == null) return;

    _textController.clear();

    final success = await context.read<ChatViewModel>().sendMessage(
      senderId: uid,
      receiverId: widget.targetUserId,
      text: text,
      imagePath: selectedImage?.path,
    );

    if (!mounted) return;

    if (!success) {
      // Pertahankan foto & kembalikan teks agar user bisa langsung coba kirim ulang
      if (text.isNotEmpty) {
        _textController.text = text;
        _textController.selection = TextSelection.fromPosition(
          TextPosition(offset: _textController.text.length),
        );
      }
      final err = context.read<ChatViewModel>().errorMessage;
      _showSnackBar(err ?? 'Gagal mengirim pesan.');
      return;
    }

    if (_selectedImage != null) {
      setState(() => _selectedImage = null);
    }

    if (_scrollController.hasClients) {
      _scrollController.animateTo(
        0.0,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    }
  }

  Widget _buildMessageBubble(ChatMessageModel msg, bool isMe) {
    final hasText = msg.text.trim().isNotEmpty;
    final heroTag = 'chat_img_${msg.id}';

    return Align(
      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 8, top: 2),
        padding: msg.hasImage
            ? const EdgeInsets.fromLTRB(6, 6, 6, 8)
            : const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.75,
        ),
        decoration: BoxDecoration(
          color: isMe ? const Color(0xFF4F46E5) : Colors.white,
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
            if (msg.hasAudio) ...[
              VoiceNoteBubble(
                messageId: msg.id,
                audioUrl: msg.audioUrl!,
                durationSeconds: msg.audioDuration,
                isMe: isMe,
              ),
              if (hasText) const Gap(6),
            ],
            if (msg.hasImage) ...[
              GestureDetector(
                onTap: () => ChatImageViewer.open(
                  context,
                  imageUrl: msg.imageUrl!,
                  heroTag: heroTag,
                  caption: hasText ? msg.text : null,
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: SizedBox(
                    width: 220,
                    height: 180,
                    child: Hero(
                      tag: heroTag,
                      child: Image.network(
                        msg.imageUrl!,
                        fit: BoxFit.cover,
                        loadingBuilder: (context, child, loadingProgress) {
                          if (loadingProgress == null) return child;
                          return Container(
                            color: isMe
                                ? Colors.white.withValues(alpha: 0.14)
                                : const Color(0xFFF3F4F6),
                            alignment: Alignment.center,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: isMe
                                  ? Colors.white
                                  : const Color(0xFF4F46E5),
                            ),
                          );
                        },
                        errorBuilder: (context, error, stackTrace) {
                          return Container(
                            color: isMe
                                ? Colors.white.withValues(alpha: 0.14)
                                : const Color(0xFFF3F4F6),
                            alignment: Alignment.center,
                            child: Icon(
                              Icons.broken_image_outlined,
                              size: 32,
                              color: isMe
                                  ? Colors.white70
                                  : const Color(0xFF9CA3AF),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                ),
              ),
              if (hasText) const Gap(8) else const Gap(6),
            ],
            if (hasText)
              Padding(
                padding: msg.hasImage
                    ? const EdgeInsets.symmetric(horizontal: 6)
                    : EdgeInsets.zero,
                child: Align(
                  alignment: Alignment.centerLeft,
                  widthFactor: 1.0,
                  child: Text(
                    msg.text,
                    style: TextStyle(
                      color: isMe ? Colors.white : const Color(0xFF1F2937),
                      fontSize: 14,
                    ),
                  ),
                ),
              ),
            if (hasText) const Gap(4),
            Padding(
              padding: msg.hasImage
                  ? const EdgeInsets.symmetric(horizontal: 6)
                  : EdgeInsets.zero,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    msg.formattedTime,
                    style: TextStyle(
                      color: isMe
                          ? Colors.white.withValues(alpha: 0.78)
                          : const Color(0xFF6B7280),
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
                          : Colors.white.withValues(alpha: 0.78),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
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
                    itemCount:
                        chatVM.roomMessages.length +
                        1 +
                        (chatVM.isLoadingOlderMessages ? 1 : 0),
                    itemBuilder: (context, index) {
                      if (index == 0) {
                        return TypingIndicatorBubble(
                          isVisible: chatVM.isActiveTargetTyping,
                          userName: widget.targetUserName,
                        );
                      }

                      if (chatVM.isLoadingOlderMessages &&
                          index == chatVM.roomMessages.length + 1) {
                        return const Padding(
                          padding: EdgeInsets.symmetric(vertical: 12),
                          child: Center(
                            child: SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Color(0xFF4D3BCE),
                              ),
                            ),
                          ),
                        );
                      }

                      final msg = chatVM
                          .roomMessages[chatVM.roomMessages.length - index];
                      final isMe = msg.senderId == effectiveUserId;
                      return _buildMessageBubble(msg, isMe);
                    },
                  ),
          ),

          // Preview foto terpilih sebelum kirim
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 180),
            child: _selectedImage == null
                ? const SizedBox.shrink()
                : Container(
                    key: ValueKey(_selectedImage!.path),
                    width: double.infinity,
                    padding: const EdgeInsets.fromLTRB(16, 10, 12, 8),
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      border: Border(top: BorderSide(color: Color(0xFFE5E7EB))),
                    ),
                    child: Row(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: Image.file(
                            File(_selectedImage!.path),
                            width: 56,
                            height: 56,
                            fit: BoxFit.cover,
                          ),
                        ),
                        const Gap(12),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'Foto siap dikirim',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFF1C1B1B),
                                ),
                              ),
                              Gap(2),
                              Text(
                                'Tambahkan caption (opsional) atau langsung kirim',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: Color(0xFF5E5D6C),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Semantics(
                          button: true,
                          label: 'Batalkan pilihan foto',
                          child: IconButton(
                            onPressed: chatVM.isSending
                                ? null
                                : () => setState(() => _selectedImage = null),
                            icon: const Icon(
                              Icons.close_rounded,
                              color: Color(0xFF5E5D6C),
                              size: 20,
                            ),
                            constraints: const BoxConstraints(
                              minWidth: 48,
                              minHeight: 48,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
          ),

          // Chat Input Form / Recording Bar
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(top: BorderSide(color: Color(0xFFE5E7EB))),
            ),
            child: SafeArea(
              top: false,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                child: _isRecording
                    ? _buildRecordingBar(chatVM.isSending)
                    : _buildNormalInputBar(
                        effectiveUserId: effectiveUserId,
                        isSending: chatVM.isSending,
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRecordingBar(bool isSending) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    return Row(
      key: const ValueKey('recording_bar'),
      children: [
        Semantics(
          button: true,
          label: 'Batalkan rekaman',
          child: IconButton(
            onPressed: isSending ? null : _cancelRecording,
            icon: const Icon(
              Icons.delete_outline_rounded,
              color: Color(0xFFBA1A1A),
              size: 24,
            ),
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          ),
        ),
        const Gap(4),
        Expanded(
          child: Container(
            height: 48,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: const Color(0xFFF6F3F2),
              borderRadius: BorderRadius.circular(24),
            ),
            child: Row(
              children: [
                if (reduceMotion)
                  Container(
                    width: 10,
                    height: 10,
                    decoration: const BoxDecoration(
                      color: Color(0xFFBA1A1A),
                      shape: BoxShape.circle,
                    ),
                  )
                else
                  FadeTransition(
                    opacity: Tween<double>(
                      begin: 0.35,
                      end: 1.0,
                    ).animate(_recordDotController),
                    child: Container(
                      width: 10,
                      height: 10,
                      decoration: const BoxDecoration(
                        color: Color(0xFFBA1A1A),
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                const Gap(10),
                Text(
                  formatAudioDuration(_recordSeconds),
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF1C1B1B),
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
                const Gap(12),
                Expanded(
                  child: RepaintBoundary(
                    child: ExcludeSemantics(
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: _amplitudeBars.map((amp) {
                          return Transform.scale(
                            scaleY: amp,
                            child: Container(
                              width: 3,
                              height: 24,
                              decoration: BoxDecoration(
                                color: const Color(0xFF4D3BCE),
                                borderRadius: BorderRadius.circular(2),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const Gap(8),
        Semantics(
          button: true,
          label: 'Kirim pesan suara',
          child: CircleAvatar(
            backgroundColor: const Color(0xFF4F46E5),
            radius: 24,
            child: IconButton(
              icon: isSending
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
              onPressed: isSending ? null : _sendVoiceNote,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildNormalInputBar({
    required int? effectiveUserId,
    required bool isSending,
  }) {
    return Row(
      key: const ValueKey('normal_input_bar'),
      children: [
        Semantics(
          button: true,
          label: 'Kirim foto',
          child: IconButton(
            onPressed: isSending ? null : _showImageSourceSheet,
            icon: const Icon(
              Icons.add_photo_alternate_outlined,
              color: Color(0xFF4D3BCE),
              size: 24,
            ),
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          ),
        ),
        const Gap(4),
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
              decoration: InputDecoration(
                hintText: _selectedImage != null
                    ? 'Tambah caption (opsional)...'
                    : 'Ketik pesan...',
                border: InputBorder.none,
                hintStyle: const TextStyle(color: Color(0xFF9CA3AF)),
              ),
            ),
          ),
        ),
        const Gap(8),
        ValueListenableBuilder<TextEditingValue>(
          valueListenable: _textController,
          builder: (context, textValue, _) {
            final canSendPayload =
                textValue.text.trim().isNotEmpty || _selectedImage != null;

            if (canSendPayload) {
              return Semantics(
                button: true,
                label: 'Kirim pesan',
                child: CircleAvatar(
                  backgroundColor: const Color(0xFF4F46E5),
                  radius: 24,
                  child: IconButton(
                    icon: isSending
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
                    onPressed: isSending ? null : _sendMessage,
                  ),
                ),
              );
            }

            return Semantics(
              button: true,
              label: 'Rekam pesan suara',
              child: CircleAvatar(
                backgroundColor: const Color(0xFF4F46E5),
                radius: 24,
                child: IconButton(
                  icon: isSending
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2,
                          ),
                        )
                      : const Icon(
                          Icons.mic_rounded,
                          color: Colors.white,
                          size: 22,
                        ),
                  onPressed: isSending ? null : _startRecording,
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}


