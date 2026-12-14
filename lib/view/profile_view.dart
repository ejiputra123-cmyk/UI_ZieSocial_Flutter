// ziesocial/flutter/ziesocial/lib/view/profile_view.dart
import 'package:flutter/material.dart';
import 'package:gap/gap.dart';
import 'package:provider/provider.dart';
import 'package:ziesocial/core/app_colors.dart';
import 'package:ziesocial/core/constants.dart';
import 'package:ziesocial/view/chat_room_view.dart';
import 'package:ziesocial/view/edit_profile_view.dart';
import 'package:ziesocial/view/reels_view.dart';
import 'package:ziesocial/viewmodel/login_viewmodel.dart';
import 'package:ziesocial/viewmodel/post_viewmodel.dart';
import 'package:ziesocial/viewmodel/profile_viewmodel.dart';
import 'package:ziesocial/viewmodel/reel_viewmodel.dart';
import 'package:ziesocial/widget/post_card.dart';

class ProfileView extends StatefulWidget {
  final int?
  userId; // Jika diisi dengan ID user lain, tampilkan mode profil orang lain

  const ProfileView({super.key, this.userId});

  @override
  State<ProfileView> createState() => _ProfileViewState();
}

class _ProfileViewState extends State<ProfileView> {
  // 0: Grid Post, 1: List Post, 2: Reels Grid
  int _selectedTab = 0;

  bool _isViewingOtherUser(String? loggedInId) {
    if (widget.userId == null || loggedInId == null) return false;
    return widget.userId.toString() != loggedInId;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadProfile();
    });
  }

  Future<void> _loadProfile() async {
    final currentUser = context.read<LoginViewModel>().user;
    if (currentUser == null) return;
    final myId = int.tryParse(currentUser.id);
    if (myId == null) return;

    if (_isViewingOtherUser(currentUser.id)) {
      await context.read<ProfileViewModel>().fetchOtherUserProfile(
        targetUserId: widget.userId!,
        viewerId: myId,
      );
      if (mounted) {
        await context.read<ReelViewModel>().fetchUserReels(widget.userId!);
      }
    } else {
      final profileVM = context.read<ProfileViewModel>();
      await profileVM.fetchProfile(myId);
      if (mounted && profileVM.profileUser != null) {
        context.read<LoginViewModel>().updateUser(profileVM.profileUser!);
      }
      if (mounted) {
        await context.read<ReelViewModel>().fetchUserReels(myId);
      }
    }
  }

  Future<void> _handleToggleFollow(int followerId, int followingId) async {
    final profileVM = context.read<ProfileViewModel>();
    final newStatus = await profileVM.toggleFollow(
      followerId: followerId,
      followingId: followingId,
    );

    if (!mounted || newStatus == null) return;

    // Sinkronkan status follow di feed beranda
    context.read<PostViewModel>().syncFollowStatus(followingId, newStatus);
  }

  @override
  Widget build(BuildContext context) {
    final loginUser = context.watch<LoginViewModel>().user;
    final profileVM = context.watch<ProfileViewModel>();

    final isOtherUser = _isViewingOtherUser(loginUser?.id);
    final displayUser = isOtherUser
        ? profileVM.viewedUser
        : (profileVM.profileUser ?? loginUser);
    final userPosts = isOtherUser
        ? profileVM.viewedUserPosts
        : profileVM.userPosts;

    final content = displayUser == null
        ? (profileVM.isLoading
              ? const Center(child: CircularProgressIndicator())
              : const Center(child: Text('User tidak ditemukan.')))
        : RefreshIndicator(
            onRefresh: _loadProfile,
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Header Profile (Avatar + Stats)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 42,
                          backgroundColor: const Color(0xFFE5E7EB),
                          backgroundImage: NetworkImage(
                            ApiConstants.getImageUrl(displayUser.avatar),
                          ),
                        ),
                        const Gap(24),
                        Expanded(
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceAround,
                            children: [
                              _buildStatItem(
                                count: userPosts.length.toString(),
                                label: 'Posts',
                              ),
                              _buildStatItem(
                                count: displayUser.followersCount.toString(),
                                label: 'Followers',
                              ),
                              _buildStatItem(
                                count: displayUser.followingCount.toString(),
                                label: 'Following',
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Nama Lengkap & Username
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          displayUser.name,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF111827),
                          ),
                        ),
                        const Gap(2),
                        Text(
                          '@${displayUser.username}',
                          style: const TextStyle(
                            fontSize: 13,
                            color: Color(0xFF6B7280),
                          ),
                        ),
                      ],
                    ),
                  ),

                  const Gap(16),

                  // Tombol Aksi: Edit Profile (Akun Sendiri) ATAU Follow & Message (Akun Orang Lain)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: isOtherUser
                        ? Row(
                            children: [
                              // Tombol Follow / Following
                              Expanded(
                                child: SizedBox(
                                  height: 40,
                                  child: ElevatedButton.icon(
                                    onPressed: profileVM.isFollowLoading
                                        ? null
                                        : () {
                                            final myId = int.tryParse(
                                              loginUser?.id ?? '',
                                            );
                                            final targetId = int.tryParse(
                                              displayUser.id,
                                            );
                                            if (myId != null &&
                                                targetId != null) {
                                              _handleToggleFollow(
                                                myId,
                                                targetId,
                                              );
                                            }
                                          },
                                    icon: Icon(
                                      displayUser.isFollowed
                                          ? Icons.check_rounded
                                          : Icons.person_add_alt_1_rounded,
                                      size: 18,
                                    ),
                                    label: Text(
                                      displayUser.isFollowed
                                          ? 'Following'
                                          : 'Follow',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 14,
                                      ),
                                    ),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: displayUser.isFollowed
                                          ? AppColors.surfaceContainerLow
                                          : AppColors.primary,
                                      foregroundColor: displayUser.isFollowed
                                          ? AppColors.onSurface
                                          : AppColors.onPrimary,
                                      elevation: 0,
                                      side: displayUser.isFollowed
                                          ? const BorderSide(
                                              color: AppColors
                                                  .surfaceContainerHighest,
                                            )
                                          : BorderSide.none,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const Gap(8),
                              // Tombol Message (DM)
                              Expanded(
                                child: SizedBox(
                                  height: 40,
                                  child: OutlinedButton.icon(
                                    onPressed: () {
                                      Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                          builder: (context) => ChatRoomView(
                                            targetUserId: int.parse(
                                              displayUser.id,
                                            ),
                                            targetUserName: displayUser.name,
                                            targetUserAvatar:
                                                ApiConstants.getImageUrl(
                                                  displayUser.avatar,
                                                ),
                                          ),
                                        ),
                                      );
                                    },
                                    icon: const Icon(
                                      Icons.chat_bubble_outline_rounded,
                                      size: 18,
                                    ),
                                    label: const Text(
                                      'Message',
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 14,
                                      ),
                                    ),
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: AppColors.primary,
                                      side: const BorderSide(
                                        color: AppColors.primary,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          )
                        : SizedBox(
                            width: double.infinity,
                            height: 40,
                            child: OutlinedButton.icon(
                              onPressed: () async {
                                await Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (context) =>
                                        EditProfileView(user: displayUser),
                                  ),
                                );
                                _loadProfile();
                              },
                              icon: const Icon(Icons.edit_outlined, size: 18),
                              label: const Text(
                                'Edit Profile',
                                style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 14,
                                ),
                              ),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppColors.primary,
                                side: const BorderSide(
                                  color: AppColors.primary,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                              ),
                            ),
                          ),
                  ),

                  const Gap(16),
                  const Divider(height: 1, color: Color(0xFFE5E7EB)),

                  // Toggle Tampilan Postingan (Grid / List / Reels)
                  Row(
                    children: [
                      Expanded(
                        child: IconButton(
                          icon: Icon(
                            Icons.grid_on_rounded,
                            color: _selectedTab == 0
                                ? AppColors.primary
                                : AppColors.secondary,
                          ),
                          onPressed: () => setState(() => _selectedTab = 0),
                        ),
                      ),
                      Expanded(
                        child: IconButton(
                          icon: Icon(
                            Icons.view_agenda_outlined,
                            color: _selectedTab == 1
                                ? AppColors.primary
                                : AppColors.secondary,
                          ),
                          onPressed: () => setState(() => _selectedTab = 1),
                        ),
                      ),
                      Expanded(
                        child: IconButton(
                          icon: Icon(
                            Icons.video_collection_outlined,
                            color: _selectedTab == 2
                                ? AppColors.primary
                                : AppColors.secondary,
                          ),
                          onPressed: () => setState(() => _selectedTab = 2),
                        ),
                      ),
                    ],
                  ),
                  const Divider(height: 1, color: Color(0xFFE5E7EB)),

                  // Daftar Postingan / Reels
                  if (_selectedTab == 2)
                    _buildProfileReelsGrid(context)
                  else if (profileVM.isLoading)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 48),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (userPosts.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 48),
                      child: Center(
                        child: Column(
                          children: [
                            Icon(
                              Icons.photo_library_outlined,
                              size: 52,
                              color: Colors.grey[400],
                            ),
                            const Gap(12),
                            const Text(
                              'Belum ada postingan',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF4B5563),
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  else if (_selectedTab == 0)
                    GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      padding: const EdgeInsets.all(2),
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 3,
                            crossAxisSpacing: 2,
                            mainAxisSpacing: 2,
                          ),
                      itemCount: userPosts.length,
                      itemBuilder: (context, index) {
                        final post = userPosts[index];
                        return GestureDetector(
                          onTap: () {
                            setState(() => _selectedTab = 1);
                          },
                          child: Image.network(
                            post.imageUrl,
                            fit: BoxFit.cover,
                            errorBuilder: (context, error, stackTrace) =>
                                Container(
                                  color: Colors.grey[200],
                                  child: const Icon(
                                    Icons.broken_image,
                                    color: Colors.grey,
                                  ),
                                ),
                          ),
                        );
                      },
                    )
                  else
                    ListView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: userPosts.length,
                      itemBuilder: (context, index) {
                        final post = userPosts[index];
                        return PostCard(
                          key: ValueKey('prof_${post.id}'),
                          post: post,
                        );
                      },
                    ),
                ],
              ),
            ),
          );

    // Jika membuka profil user lain lewat navigasi, bungkus dengan Scaffold & AppBar
    if (isOtherUser) {
      return Scaffold(
        backgroundColor: Colors.white,
        appBar: AppBar(
          backgroundColor: Colors.white,
          elevation: 0,
          iconTheme: const IconThemeData(color: Color(0xFF1F2937)),
          title: Text(
            displayUser?.username ?? 'Profile',
            style: const TextStyle(
              color: Color(0xFF1F2937),
              fontWeight: FontWeight.bold,
              fontSize: 18,
            ),
          ),
          centerTitle: true,
        ),
        body: content,
      );
    }

    return content;
  }

  Widget _buildProfileReelsGrid(BuildContext context) {
    final reelVM = context.watch<ReelViewModel>();
    final userReels = reelVM.userReels;

    if (reelVM.isLoadingUserReels) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 48),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    if (userReels.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 48),
        child: Center(
          child: Column(
            children: [
              Icon(
                Icons.video_collection_outlined,
                size: 52,
                color: Colors.grey[400],
              ),
              const Gap(12),
              const Text(
                'Belum ada Reels',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF4B5563),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.all(2),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 2,
        mainAxisSpacing: 2,
        childAspectRatio: 9 / 16,
      ),
      itemCount: userReels.length,
      itemBuilder: (context, index) {
        final reel = userReels[index];
        return GestureDetector(
          onTap: () async {
            await Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => ReelsView(
                  initialReels: userReels,
                  initialIndex: index,
                  showBackButton: true,
                ),
              ),
            );
          },
          child: Stack(
            fit: StackFit.expand,
            children: [
              Container(
                color: const Color(0xFF18181B),
                child: reel.thumbnailUrl != null
                    ? Image.network(
                        reel.thumbnailUrl!,
                        fit: BoxFit.cover,
                        errorBuilder: (context, error, stackTrace) =>
                            const Center(
                              child: Icon(
                                Icons.play_circle_outline_rounded,
                                color: Colors.white54,
                                size: 32,
                              ),
                            ),
                      )
                    : const Center(
                        child: Icon(
                          Icons.play_circle_outline_rounded,
                          color: Colors.white54,
                          size: 32,
                        ),
                      ),
              ),
              Positioned(
                left: 6,
                bottom: 6,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.play_arrow_rounded,
                      color: Colors.white,
                      size: 15,
                    ),
                    const Gap(2),
                    Text(
                      reel.likesCount.toString(),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildStatItem({required String count, required String label}) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          count,
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: Color(0xFF111827),
          ),
        ),
        const Gap(2),
        Text(
          label,
          style: const TextStyle(fontSize: 13, color: Color(0xFF6B7280)),
        ),
      ],
    );
  }
}
