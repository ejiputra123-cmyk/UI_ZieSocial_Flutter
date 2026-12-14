// ziesocial/flutter/ziesocial/lib/view/home_view.dart
import 'package:flutter/material.dart';
import 'package:ziesocial/core/app_colors.dart';
import 'package:provider/provider.dart';
import 'package:ziesocial/core/constants.dart';
import 'package:ziesocial/core/notification_router.dart';
import 'package:ziesocial/core/notifications_service.dart';
import 'package:ziesocial/view/create_post_view.dart';
import 'package:ziesocial/view/create_reel_view.dart';
import 'package:ziesocial/view/inbox_view.dart';
import 'package:ziesocial/view/login_view.dart';
import 'package:ziesocial/view/profile_view.dart';
import 'package:ziesocial/view/reels_view.dart';
import 'package:ziesocial/view/search_users_view.dart';
import 'package:ziesocial/viewmodel/chat_viewmodel.dart';
import 'package:ziesocial/viewmodel/login_viewmodel.dart';
import 'package:ziesocial/viewmodel/post_viewmodel.dart';
import 'package:ziesocial/viewmodel/profile_viewmodel.dart';
import 'package:ziesocial/widget/post_card.dart';

class HomeView extends StatefulWidget {
  const HomeView({super.key});

  @override
  State<HomeView> createState() => _HomeViewState();
}

class _HomeViewState extends State<HomeView> {
  int _currentIndex = 0;
  bool _hasSyncedNotifications = false;
  final ScrollController _feedScrollController = ScrollController();


  @override
  void initState() {
    super.initState();
    _feedScrollController.addListener(_onFeedScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _initNotificationsOnce();
      _loadPosts();
      NotificationRouter.instance.setHomeReady(true);
      NotificationRouter.instance.consumePendingIfReady();
    });
  }

  void _initNotificationsOnce() {
    if (_hasSyncedNotifications || !mounted) return;
    _hasSyncedNotifications = true;

    final user = context.read<LoginViewModel>().user;
    final userId = user != null ? int.tryParse(user.id) : null;
    NotificationService.instance.requestNotificationPermission();
    if (userId != null) {
      NotificationService.instance.syncTokenToServer(userId);
    }
  }

  @override
  void dispose() {
    NotificationRouter.instance.setHomeReady(false);
    _feedScrollController.removeListener(_onFeedScroll);
    _feedScrollController.dispose();
    super.dispose();
  }

  void _onFeedScroll() {
    if (!_feedScrollController.hasClients) return;
    final position = _feedScrollController.position;
    if (position.pixels < position.maxScrollExtent - 300) return;

    final postVM = context.read<PostViewModel>();
    if (postVM.isLoading ||
        postVM.isLoadingMore ||
        !postVM.hasMorePosts ||
        postVM.loadMoreError != null) {
      return;
    }

    final user = context.read<LoginViewModel>().user;
    final userId = user != null ? int.tryParse(user.id) : null;
    postVM.loadMorePosts(currentUserId: userId);
  }

  void _retryLoadMore() {
    final user = context.read<LoginViewModel>().user;
    final userId = user != null ? int.tryParse(user.id) : null;
    context.read<PostViewModel>().loadMorePosts(currentUserId: userId);
  }

  Future<void> _loadPosts() async {
    final loginVM = context.read<LoginViewModel>();
    final postVM = context.read<PostViewModel>();
    final profileVM = context.read<ProfileViewModel>();
    final user = loginVM.user;
    final userId = user != null ? int.tryParse(user.id) : null;
    await postVM.fetchPosts(currentUserId: userId);
    if (userId != null && mounted) {
      await profileVM.fetchProfile(userId);
      if (!mounted) return;
      if (profileVM.profileUser != null) {
        loginVM.updateUser(profileVM.profileUser!);
      } else if (profileVM.errorMessage != null &&
          profileVM.errorMessage!.toLowerCase().contains('tidak ditemukan')) {
        await _logout();
      }
    }
  }

  Future<void> _logout() async {
    final loginVM = context.read<LoginViewModel>();
    final profileVM = context.read<ProfileViewModel>();
    final chatVM = context.read<ChatViewModel>();
    final navigator = Navigator.of(context);
    final userId = loginVM.user != null ? int.tryParse(loginVM.user!.id) : null;

    // Bersihkan FCM token sebelum Bearer token direvoke di logout()
    try {
      await NotificationService.instance.clearTokenFromServer(userId);
    } catch (_) {}
    NotificationRouter.instance.setHomeReady(false);
    NotificationRouter.instance.clearPending();
    chatVM.disconnectPusher();
    profileVM.reset();
    await loginVM.logout();

    if (!mounted) return;
    navigator.pushAndRemoveUntil(
      MaterialPageRoute(builder: (context) => const LoginView()),
      (route) => false,
    );
  }

  Future<void> _openCreatePost() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const CreatePostView()),
    );
    if (mounted) {
      _loadPosts();
    }
  }

  Future<void> _openCreateReel() async {
    final created = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (context) => const CreateReelView()),
    );
    if (mounted && created == true) {
      setState(() => _currentIndex = 2);
    }
  }

  void _openCreateOptions() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(
                  Icons.photo_library_outlined,
                  color: AppColors.primary,
                ),
                title: const Text(
                  'Create Post',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: const Text('Bagikan foto dan cerita ke feed'),
                onTap: () {
                  Navigator.pop(ctx);
                  _openCreatePost();
                },
              ),
              ListTile(
                leading: const Icon(
                  Icons.video_collection_outlined,
                  color: AppColors.primary,
                ),
                title: const Text(
                  'Create Reel',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: const Text('Unggah video pendek hingga 60 detik'),
                onTap: () {
                  Navigator.pop(ctx);
                  _openCreateReel();
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openActivity() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => Scaffold(
          backgroundColor: AppColors.surface,
          appBar: AppBar(
            backgroundColor: AppColors.surface,
            foregroundColor: AppColors.onSurface,
            elevation: 0,
            title: const Text(
              'Activity',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
          body: Consumer<PostViewModel>(
            builder: (_, vm, _) => _buildActivityFeed(vm),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(String userAvatar) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface.withValues(alpha: 0.92),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: SafeArea(
        bottom: false,
        child: SizedBox(
          height: 56,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                // Brand Logo & Name
                GestureDetector(
                  onTap: () => setState(() => _currentIndex = 0),
                  behavior: HitTestBehavior.opaque,
                  child: Row(
                    children: [
                      Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [AppColors.primary, AppColors.primaryContainer],
                          ),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        alignment: Alignment.center,
                        child: const Text(
                          'z',
                          style: TextStyle(
                            color: AppColors.onPrimary,
                            fontSize: 18,
                            height: 1.0,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.4,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      const Text(
                        'ziesocial',
                        style: TextStyle(
                          fontSize: 18,
                          height: 24 / 18,
                          letterSpacing: -0.27,
                          fontWeight: FontWeight.w600,
                          color: AppColors.onSurface,
                        ),
                      ),
                    ],
                  ),
                ),

                // Header Right Actions
                Row(
                  children: [
                    // Activity / Notifications Button (Heart Icon)
                    GestureDetector(
                      onTap: _openActivity,
                      behavior: HitTestBehavior.opaque,
                      child: SizedBox(
                        width: 44,
                        height: 44,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            const Icon(
                              Icons.favorite_border_rounded,
                              size: 24,
                              color: AppColors.onSurface,
                            ),
                            Positioned(
                              top: 10,
                              right: 10,
                              child: Container(
                                width: 8,
                                height: 8,
                                decoration: BoxDecoration(
                                  color: AppColors.primaryContainer,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: AppColors.surface,
                                    width: 1.5,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),

                    // Direct Messages Button
                    GestureDetector(
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => const InboxView(),
                          ),
                        );
                      },
                      behavior: HitTestBehavior.opaque,
                      child: const SizedBox(
                        width: 44,
                        height: 44,
                        child: Icon(
                          Icons.send_outlined,
                          size: 22,
                          color: AppColors.onSurface,
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),

                    // User Profile Avatar (with Profile & Logout menu)
                    SizedBox(
                      width: 44,
                      height: 44,
                      child: Padding(
                        padding: const EdgeInsets.only(left: 4),
                        child: PopupMenuButton<String>(
                          padding: EdgeInsets.zero,
                          tooltip: 'Menu Akun',
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          onSelected: (value) {
                            if (value == 'profile') {
                              setState(() => _currentIndex = 3);
                            } else if (value == 'logout') {
                              _logout();
                            }
                          },
                          itemBuilder: (context) => [
                            const PopupMenuItem(
                              value: 'profile',
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.person_outline,
                                    size: 20,
                                    color: AppColors.onSurface,
                                  ),
                                  SizedBox(width: 10),
                                  Text(
                                    'Profile',
                                    style: TextStyle(fontSize: 14),
                                  ),
                                ],
                              ),
                            ),
                            const PopupMenuItem(
                              value: 'logout',
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.logout,
                                    size: 20,
                                    color: AppColors.error,
                                  ),
                                  SizedBox(width: 10),
                                  Text(
                                    'Logout',
                                    style: TextStyle(
                                      fontSize: 14,
                                      color: AppColors.error,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                          child: Center(
                            child: Container(
                              width: 32,
                              height: 32,
                              decoration: const BoxDecoration(
                                color: AppColors.surfaceContainer,
                                shape: BoxShape.circle,
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: Image.network(
                                userAvatar,
                                key: ValueKey(userAvatar),
                                fit: BoxFit.cover,
                                errorBuilder: (context, error, stackTrace) =>
                                    const Icon(
                                      Icons.person,
                                      size: 18,
                                      color: AppColors.secondary,
                                    ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCatchUpCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: const BoxDecoration(
                    color: AppColors.primaryFixed,
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: const Icon(
                    Icons.auto_awesome,
                    size: 22,
                    color: AppColors.primary,
                  ),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Catch up on friends',
                        style: TextStyle(
                          fontSize: 15,
                          height: 20 / 15,
                          letterSpacing: -0.15,
                          fontWeight: FontWeight.w600,
                          color: AppColors.onSurface,
                        ),
                      ),
                      SizedBox(height: 2),
                      Text(
                        "You're all caught up for this morning!",
                        style: TextStyle(
                          fontSize: 13,
                          height: 18 / 13,
                          fontWeight: FontWeight.w400,
                          color: AppColors.secondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Material(
            color: AppColors.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(999),
            child: InkWell(
              onTap: () => setState(() => _currentIndex = 1),
              borderRadius: BorderRadius.circular(999),
              child: Container(
                height: 32,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                alignment: Alignment.center,
                child: const Text(
                  'Discover',
                  style: TextStyle(
                    fontSize: 12,
                    height: 16 / 12,
                    letterSpacing: 0.12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.primary,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHomeFeed(PostViewModel postViewModel) {
    return RefreshIndicator(
      color: AppColors.primary,
      onRefresh: _loadPosts,
      child: SingleChildScrollView(
        controller: _feedScrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(top: 16, bottom: 24),
        child: Column(
          children: [
            // Feed Section
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(
                children: [
                  if (postViewModel.isLoading)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 40),
                      child: CircularProgressIndicator(color: AppColors.primary),
                    )
                  else if (postViewModel.errorMessage != null)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 40),
                      child: Column(
                        children: [
                          Text(
                            postViewModel.errorMessage!,
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: AppColors.error),
                          ),
                          const SizedBox(height: 12),
                          ElevatedButton(
                            onPressed: _loadPosts,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.primaryContainer,
                              foregroundColor: AppColors.onPrimary,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            child: const Text('Coba Lagi'),
                          ),
                        ],
                      ),
                    )
                  else if (postViewModel.posts.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 40),
                      child: Text(
                        'Belum ada postingan.',
                        style: TextStyle(color: AppColors.secondary),
                      ),
                    )
                  else ...[
                    ListView.separated(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: postViewModel.posts.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 24),
                      itemBuilder: (context, index) {
                        final post = postViewModel.posts[index];
                        return PostCard(key: ValueKey(post.id), post: post);
                      },
                    ),
                    const SizedBox(height: 20),
                    if (postViewModel.isLoadingMore)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 12),
                        child: SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            color: AppColors.primary,
                          ),
                        ),
                      )
                    else if (postViewModel.loadMoreError != null)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Column(
                          children: [
                            Text(
                              postViewModel.loadMoreError!,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: AppColors.secondary,
                                fontSize: 13,
                              ),
                            ),
                            const SizedBox(height: 6),
                            TextButton(
                              onPressed: _retryLoadMore,
                              style: TextButton.styleFrom(
                                foregroundColor: AppColors.primary,
                                minimumSize: const Size(48, 48),
                              ),
                              child: const Text(
                                'Muat ulang',
                                style: TextStyle(fontWeight: FontWeight.w600),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],

                  // Community Delight Teaser Card
                  if (!postViewModel.hasMorePosts &&
                      !postViewModel.isLoading &&
                      postViewModel.errorMessage == null) ...[
                    const SizedBox(height: 8),
                    _buildCatchUpCard(),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActivityFeed(PostViewModel postViewModel) {
    final likedPosts = postViewModel.posts.where((p) => p.isLiked).toList();

    return RefreshIndicator(
      color: AppColors.primary,
      onRefresh: _loadPosts,
      child: likedPosts.isEmpty
          ? ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(24),
              children: [
                const SizedBox(height: 60),
                Container(
                  width: 56,
                  height: 56,
                  decoration: const BoxDecoration(
                    color: AppColors.primaryFixed,
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: const Icon(
                    Icons.favorite_outline,
                    size: 28,
                    color: AppColors.primary,
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Activity Feed',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    color: AppColors.onSurface,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Posts you like and recent interactions will appear here.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 14,
                    color: AppColors.secondary,
                  ),
                ),
              ],
            )
          : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: likedPosts.length,
              separatorBuilder: (_, _) => const SizedBox(height: 24),
              itemBuilder: (context, index) {
                final post = likedPosts[index];
                return PostCard(
                  key: ValueKey('act_${post.id}'),
                  post: post,
                );
              },
            ),
    );
  }

  Widget _buildBottomNavItem({
    required int index,
    required IconData icon,
    required IconData activeIcon,
    required String label,
    bool isDark = false,
  }) {
    final isSelected = _currentIndex == index;
    final color = isDark
        ? (isSelected ? Colors.white : Colors.white60)
        : (isSelected ? AppColors.primaryContainer : AppColors.onSurfaceVariant);

    return GestureDetector(
      onTap: () => setState(() => _currentIndex = index),
      behavior: HitTestBehavior.opaque,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              isSelected ? activeIcon : icon,
              size: 26,
              color: color,
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                height: 14 / 11,
                letterSpacing: 0.22,
                fontWeight: isSelected ? FontWeight.w500 : FontWeight.w400,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final loginUser = context.watch<LoginViewModel>().user;
    final profileUser = context.watch<ProfileViewModel>().profileUser;
    final activeUser = profileUser ?? loginUser;
    final userAvatar = ApiConstants.getImageUrl(activeUser?.avatar);
    final postViewModel = context.watch<PostViewModel>();

    final isReelsTab = _currentIndex == 2;

    return Scaffold(
      backgroundColor: isReelsTab ? Colors.black : AppColors.surface,
      body: Column(
        children: [
          if (!isReelsTab) _buildHeader(userAvatar),
          Expanded(
            child: IndexedStack(
              index: _currentIndex,
              children: [
                _buildHomeFeed(postViewModel),
                const SearchUsersView(),
                ReelsView(isActive: isReelsTab),
                const ProfileView(),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: isReelsTab
              ? const Color(0xFF0E0E10)
              : AppColors.surface.withValues(alpha: 0.94),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 8,
              offset: const Offset(0, -1),
            ),
          ],
        ),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 64,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _buildBottomNavItem(
                    index: 0,
                    icon: Icons.home_outlined,
                    activeIcon: Icons.home_rounded,
                    label: 'Home',
                    isDark: isReelsTab,
                  ),
                  _buildBottomNavItem(
                    index: 1,
                    icon: Icons.explore_outlined,
                    activeIcon: Icons.explore,
                    label: 'Explore',
                    isDark: isReelsTab,
                  ),
                  // Create Post / Reel Center Button
                  GestureDetector(
                    onTap: _openCreateOptions,
                    behavior: HitTestBehavior.opaque,
                    child: Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: AppColors.primaryContainer,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.08),
                            blurRadius: 4,
                            offset: const Offset(0, 1),
                          ),
                        ],
                      ),
                      alignment: Alignment.center,
                      child: const Icon(
                        Icons.add,
                        size: 24,
                        color: AppColors.onPrimary,
                      ),
                    ),
                  ),
                  _buildBottomNavItem(
                    index: 2,
                    icon: Icons.video_collection_outlined,
                    activeIcon: Icons.video_collection_rounded,
                    label: 'Reels',
                    isDark: isReelsTab,
                  ),
                  _buildBottomNavItem(
                    index: 3,
                    icon: Icons.person_outline,
                    activeIcon: Icons.person,
                    label: 'Profile',
                    isDark: isReelsTab,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

