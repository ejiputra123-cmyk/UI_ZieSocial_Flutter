import 'dart:async';

import 'package:flutter/material.dart';
import 'package:gap/gap.dart';
import 'package:provider/provider.dart';
import 'package:video_player/video_player.dart';
import 'package:ziesocial/view/profile_view.dart';
import 'package:ziesocial/viewmodel/login_viewmodel.dart';
import 'package:ziesocial/viewmodel/post_viewmodel.dart';
import 'package:ziesocial/viewmodel/profile_viewmodel.dart';
import 'package:ziesocial/viewmodel/reel_viewmodel.dart';
import 'package:ziesocial/widget/reel_comment_bottom_sheet.dart';
import 'package:ziesocial/model/reel_model.dart';

typedef ReelVideoControllerFactory = VideoPlayerController Function(String url);

class ReelsView extends StatefulWidget {
  final bool isActive;
  final List<ReelModel>? initialReels;
  final int initialIndex;
  final bool showBackButton;
  final ReelVideoControllerFactory? controllerFactory;

  const ReelsView({
    super.key,
    this.isActive = true,
    this.initialReels,
    this.initialIndex = 0,
    this.showBackButton = false,
    this.controllerFactory,
  });

  @override
  State<ReelsView> createState() => _ReelsViewState();
}

class _ReelsViewState extends State<ReelsView> with WidgetsBindingObserver {
  late final PageController _pageController;
  final Map<int, VideoPlayerController> _controllers = {};
  final Set<int> _initializingIndices = {};

  int _activeIndex = 0;
  bool _isMuted = false;
  bool _isHoldingPause = false;
  bool _showMuteIndicator = false;
  bool _showHeartAnimation = false;
  Timer? _muteIndicatorTimer;
  Timer? _heartAnimationTimer;
  final Set<int> _expandedCaptions = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _activeIndex = widget.initialIndex;
    _pageController = PageController(initialPage: widget.initialIndex);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _initializeFeedIfNeeded();
    });
  }

  Future<void> _initializeFeedIfNeeded() async {
    if (widget.initialReels == null) {
      final reelVM = context.read<ReelViewModel>();
      if (reelVM.reels.isEmpty) {
        await reelVM.fetchReels();
      }
    }
    if (mounted) {
      _syncControllersForIndex(_activeIndex);
    }
  }

  @override
  void didUpdateWidget(covariant ReelsView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isActive != widget.isActive) {
      if (widget.isActive) {
        _controllers[_activeIndex]?.play();
      } else {
        _pauseAllControllers();
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.detached) {
      _pauseAllControllers();
    } else if (state == AppLifecycleState.resumed &&
        widget.isActive &&
        !_isHoldingPause) {
      _controllers[_activeIndex]?.play();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _muteIndicatorTimer?.cancel();
    _heartAnimationTimer?.cancel();
    _pageController.dispose();
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    _controllers.clear();
    super.dispose();
  }

  List<ReelModel> _currentReels(ReelViewModel reelVM) {
    return widget.initialReels ?? reelVM.reels;
  }

  void _pauseAllControllers() {
    for (final controller in _controllers.values) {
      if (controller.value.isInitialized && controller.value.isPlaying) {
        controller.pause();
      }
    }
  }

  Future<void> _syncControllersForIndex(int activeIndex) async {
    if (!mounted) return;
    final reels = _currentReels(context.read<ReelViewModel>());
    if (reels.isEmpty) return;

    // Dispose controller yang jauh dari indeks aktif untuk hemat memori/decoder
    final keysToRemove = _controllers.keys
        .where((idx) => (idx - activeIndex).abs() > 1)
        .toList();
    for (final idx in keysToRemove) {
      final controller = _controllers.remove(idx);
      await controller?.dispose();
    }

    // Pause controller tetangga yang sedang terpasang
    for (final entry in _controllers.entries) {
      if (entry.key != activeIndex && entry.value.value.isPlaying) {
        await entry.value.pause();
      }
    }

    // Inisialisasi & putar video aktif
    await _ensureController(activeIndex, reels, autoPlay: widget.isActive);

    // Preload 1 video berikutnya
    if (activeIndex + 1 < reels.length) {
      unawaited(
        _ensureController(activeIndex + 1, reels, autoPlay: false),
      );
    }
  }

  Future<void> _ensureController(
    int index,
    List<ReelModel> reels, {
    required bool autoPlay,
  }) async {
    if (index < 0 || index >= reels.length) return;

    final existing = _controllers[index];
    if (existing != null) {
      if (existing.value.isInitialized) {
        await existing.setVolume(_isMuted ? 0.0 : 1.0);
        if (autoPlay && widget.isActive && !_isHoldingPause) {
          await existing.play();
        }
      }
      return;
    }

    if (_initializingIndices.contains(index)) return;
    final videoUrl = reels[index].videoUrl;
    if (videoUrl.isEmpty) return;

    _initializingIndices.add(index);
    final controller = widget.controllerFactory != null
        ? widget.controllerFactory!(videoUrl)
        : VideoPlayerController.networkUrl(Uri.parse(videoUrl));

    try {
      await controller.initialize();
      if (!mounted || (index - _activeIndex).abs() > 1) {
        await controller.dispose();
        return;
      }
      await controller.setLooping(true);
      await controller.setVolume(_isMuted ? 0.0 : 1.0);
      _controllers[index] = controller;
      if (autoPlay &&
          index == _activeIndex &&
          widget.isActive &&
          !_isHoldingPause) {
        await controller.play();
      }
      if (mounted) setState(() {});
    } catch (_) {
      await controller.dispose();
    } finally {
      _initializingIndices.remove(index);
    }
  }

  void _onPageChanged(int newIndex) {
    setState(() {
      _activeIndex = newIndex;
      _isHoldingPause = false;
    });
    _syncControllersForIndex(newIndex);

    if (widget.initialReels == null) {
      final reelVM = context.read<ReelViewModel>();
      if (newIndex >= reelVM.reels.length - 2 && reelVM.hasMoreReels) {
        reelVM.loadMoreReels();
      }
    }
  }

  void _toggleMute() {
    setState(() {
      _isMuted = !_isMuted;
      _showMuteIndicator = true;
    });
    for (final controller in _controllers.values) {
      if (controller.value.isInitialized) {
        controller.setVolume(_isMuted ? 0.0 : 1.0);
      }
    }
    _muteIndicatorTimer?.cancel();
    _muteIndicatorTimer = Timer(const Duration(milliseconds: 750), () {
      if (mounted) setState(() => _showMuteIndicator = false);
    });
  }

  void _handleLongPressStart(LongPressStartDetails _) {
    setState(() => _isHoldingPause = true);
    _controllers[_activeIndex]?.pause();
  }

  void _handleLongPressEnd(LongPressEndDetails _) {
    setState(() => _isHoldingPause = false);
    if (widget.isActive) {
      _controllers[_activeIndex]?.play();
    }
  }

  void _handleDoubleTap(ReelModel reel) {
    context.read<ReelViewModel>().toggleLike(reel.id, onlyLike: true);
    setState(() => _showHeartAnimation = true);
    _heartAnimationTimer?.cancel();
    _heartAnimationTimer = Timer(const Duration(milliseconds: 650), () {
      if (mounted) setState(() => _showHeartAnimation = false);
    });
  }

  Future<void> _openComments(ReelModel reel) async {
    _pauseAllControllers();
    await ReelCommentBottomSheet.show(context, reel.id);
    if (mounted && widget.isActive) {
      _controllers[_activeIndex]?.play();
    }
  }

  Future<void> _openAuthorProfile(int userId) async {
    _pauseAllControllers();
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => ProfileView(userId: userId)),
    );
    if (mounted && widget.isActive) {
      _controllers[_activeIndex]?.play();
    }
  }

  Future<void> _handleFollowToggle(ReelModel reel) async {
    final currentUserId =
        int.tryParse(context.read<LoginViewModel>().user?.id ?? '') ?? 0;
    if (currentUserId <= 0) return;

    final profileVM = context.read<ProfileViewModel>();
    final newStatus = await profileVM.toggleFollow(
      followerId: currentUserId,
      followingId: reel.userId,
    );
    if (!mounted || newStatus == null) return;
    context.read<ReelViewModel>().syncFollowStatus(reel.userId, newStatus);
    context.read<PostViewModel>().syncFollowStatus(reel.userId, newStatus);
  }

  Future<void> _confirmDeleteReel(ReelModel reel) async {
    final confirmed = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: const Color(0xFF141416),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.delete_outline, color: Colors.redAccent),
                title: const Text(
                  'Hapus Reel',
                  style: TextStyle(
                    color: Colors.redAccent,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                onTap: () => Navigator.pop(ctx, true),
              ),
              ListTile(
                leading: const Icon(Icons.close, color: Colors.white70),
                title: const Text(
                  'Batal',
                  style: TextStyle(color: Colors.white70),
                ),
                onTap: () => Navigator.pop(ctx, false),
              ),
            ],
          ),
        ),
      ),
    );

    if (confirmed != true || !mounted) return;

    final ok = await context.read<ReelViewModel>().deleteReel(reel.id);
    if (!mounted) return;
    if (ok) {
      if (widget.initialReels != null) {
        Navigator.pop(context, true);
      } else {
        _syncControllersForIndex(_activeIndex);
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Reel berhasil dihapus.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final reelVM = context.watch<ReelViewModel>();
    final currentUserId =
        int.tryParse(context.watch<LoginViewModel>().user?.id ?? '') ?? 0;
    final reels = _currentReels(reelVM);

    Widget body;
    if (widget.initialReels == null && reelVM.isLoading && reels.isEmpty) {
      body = const Center(
        child: CircularProgressIndicator(color: Colors.white),
      );
    } else if (reels.isEmpty) {
      body = Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.video_collection_outlined,
                size: 56,
                color: Colors.white38,
              ),
              const Gap(12),
              const Text(
                'Belum ada Reels',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Gap(6),
              const Text(
                'Tarik ke bawah untuk muat ulang atau buat Reel pertamamu lewat tombol +.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white60, fontSize: 13),
              ),
              if (widget.initialReels == null) ...[
                const Gap(16),
                OutlinedButton(
                  onPressed: reelVM.fetchReels,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: const BorderSide(color: Colors.white30),
                  ),
                  child: const Text('Muat Ulang'),
                ),
              ],
            ],
          ),
        ),
      );
    } else {
      final pageView = PageView.builder(
        controller: _pageController,
        scrollDirection: Axis.vertical,
        itemCount: reels.length,
        onPageChanged: _onPageChanged,
        itemBuilder: (context, index) {
          final reel = reels[index];
          final controller = _controllers[index];
          return _buildReelPage(
            reel: reel,
            controller: controller,
            currentUserId: currentUserId,
          );
        },
      );

      body = widget.initialReels == null
          ? RefreshIndicator(
              onRefresh: reelVM.fetchReels,
              color: Colors.white,
              backgroundColor: const Color(0xFF1E1E22),
              child: pageView,
            )
          : pageView;
    }

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          body,
          // Top gradient scrim + optional back button / Reels label
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: IgnorePointer(
              ignoring: !widget.showBackButton,
              child: Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0x99000000), Colors.transparent],
                  ),
                ),
                child: SafeArea(
                  bottom: false,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    child: Row(
                      children: [
                        if (widget.showBackButton)
                          IconButton(
                            onPressed: () => Navigator.pop(context),
                            icon: const Icon(
                              Icons.arrow_back_ios_new_rounded,
                              color: Colors.white,
                            ),
                            constraints: const BoxConstraints(
                              minWidth: 44,
                              minHeight: 44,
                            ),
                          ),
                        const Text(
                          'Reels',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.3,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildReelPage({
    required ReelModel reel,
    required VideoPlayerController? controller,
    required int currentUserId,
  }) {
    final isOwn = reel.userId == currentUserId;
    final isExpanded = _expandedCaptions.contains(reel.id);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _toggleMute,
      onDoubleTap: () => _handleDoubleTap(reel),
      onLongPressStart: _handleLongPressStart,
      onLongPressEnd: _handleLongPressEnd,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Video / Thumbnail / Loading
          Container(
            color: Colors.black,
            child: controller != null && controller.value.isInitialized
                ? FittedBox(
                    fit: BoxFit.cover,
                    child: SizedBox(
                      width: controller.value.size.width,
                      height: controller.value.size.height,
                      child: VideoPlayer(controller),
                    ),
                  )
                : Stack(
                    fit: StackFit.expand,
                    children: [
                      if (reel.thumbnailUrl != null)
                        Image.network(
                          reel.thumbnailUrl!,
                          fit: BoxFit.cover,
                          errorBuilder: (context, error, stackTrace) =>
                              const SizedBox.shrink(),
                        ),
                      const Center(
                        child: CircularProgressIndicator(
                          color: Colors.white70,
                          strokeWidth: 2.5,
                        ),
                      ),
                    ],
                  ),
          ),

          // Bottom gradient scrim for legible typography
          const Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: 240,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                    colors: [Color(0xCC000000), Colors.transparent],
                  ),
                ),
              ),
            ),
          ),

          // Center micro-animations (double-tap heart / mute / pause)
          Center(
            child: AnimatedOpacity(
              opacity: _showHeartAnimation ? 1.0 : 0.0,
              duration: const Duration(milliseconds: 180),
              child: AnimatedScale(
                scale: _showHeartAnimation ? 1.15 : 0.7,
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOutBack,
                child: const Icon(
                  Icons.favorite_rounded,
                  color: Color(0xFFFF3040),
                  size: 92,
                ),
              ),
            ),
          ),
          if (_showMuteIndicator)
            Center(
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: const BoxDecoration(
                  color: Color(0x99000000),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  _isMuted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
                  color: Colors.white,
                  size: 32,
                ),
              ),
            ),
          if (_isHoldingPause)
            Center(
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: const BoxDecoration(
                  color: Color(0x88000000),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.pause_rounded,
                  color: Colors.white,
                  size: 36,
                ),
              ),
            ),

          // Right action rail
          Positioned(
            right: 10,
            bottom: 24,
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _ReelActionButton(
                    icon: reel.isLiked
                        ? Icons.favorite_rounded
                        : Icons.favorite_border_rounded,
                    color: reel.isLiked ? const Color(0xFFFF3040) : Colors.white,
                    label: reel.likesCount.toString(),
                    onTap: () =>
                        context.read<ReelViewModel>().toggleLike(reel.id),
                  ),
                  const Gap(14),
                  _ReelActionButton(
                    icon: Icons.chat_bubble_outline_rounded,
                    color: Colors.white,
                    label: reel.commentsCount.toString(),
                    onTap: () => _openComments(reel),
                  ),
                  if (isOwn) ...[
                    const Gap(14),
                    _ReelActionButton(
                      icon: Icons.more_vert_rounded,
                      color: Colors.white,
                      label: '',
                      onTap: () => _confirmDeleteReel(reel),
                    ),
                  ],
                ],
              ),
            ),
          ),

          // Bottom-left author + follow + expandable caption
          Positioned(
            left: 16,
            right: 76,
            bottom: 24,
            child: SafeArea(
              top: false,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      GestureDetector(
                        onTap: () => _openAuthorProfile(reel.userId),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            CircleAvatar(
                              radius: 18,
                              backgroundColor: Colors.white24,
                              backgroundImage: NetworkImage(reel.userAvatar),
                              onBackgroundImageError: (_, _) {},
                            ),
                            const Gap(10),
                            Text(
                              '@${reel.username}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                                fontSize: 14.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (!isOwn) ...[
                        const Gap(10),
                        GestureDetector(
                          onTap: () => _handleFollowToggle(reel),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: reel.isAuthorFollowed
                                  ? Colors.white12
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: Colors.white70,
                                width: 1,
                              ),
                            ),
                            child: Text(
                              reel.isAuthorFollowed ? 'Following' : 'Follow',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  if (reel.caption.isNotEmpty) ...[
                    const Gap(10),
                    GestureDetector(
                      onTap: () {
                        setState(() {
                          if (isExpanded) {
                            _expandedCaptions.remove(reel.id);
                          } else {
                            _expandedCaptions.add(reel.id);
                          }
                        });
                      },
                      child: Text(
                        reel.caption,
                        maxLines: isExpanded ? 8 : 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13.5,
                          height: 1.35,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ReelActionButton extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String label;
  final VoidCallback onTap;

  const _ReelActionButton({
    required this.icon,
    required this.color,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: color, size: 30),
            if (label.isNotEmpty) ...[
              const Gap(3),
              Text(
                label,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
