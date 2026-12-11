// ziesocial/flutter/ziesocial/lib/view/search_users_view.dart
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:ziesocial/core/app_colors.dart';
import 'package:gap/gap.dart';
import 'package:provider/provider.dart';
import 'package:ziesocial/core/constants.dart';
import 'package:ziesocial/view/profile_view.dart';
import 'package:ziesocial/viewmodel/login_viewmodel.dart';
import 'package:ziesocial/viewmodel/post_viewmodel.dart';
import 'package:ziesocial/viewmodel/profile_viewmodel.dart';

class SearchUsersView extends StatefulWidget {
  const SearchUsersView({super.key});

  @override
  State<SearchUsersView> createState() => _SearchUsersViewState();
}

class _SearchUsersViewState extends State<SearchUsersView> {
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  Timer? _debounce;
  final Set<int> _pendingFollowIds = {};


  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadUsers();
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final position = _scrollController.position;
    if (position.pixels < position.maxScrollExtent - 250) return;

    final currentUser = context.read<LoginViewModel>().user;
    final userId = currentUser != null ? int.tryParse(currentUser.id) : null;
    if (userId == null) return;

    context.read<ProfileViewModel>().loadMoreUsers(
      currentUserId: userId,
      search: _searchController.text,
    );
  }

  void _onSearchChanged(String value) {
    setState(() {});
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      if (!mounted) return;
      _loadUsers(value);
    });
  }

  Future<void> _loadUsers([String query = '']) async {
    final currentUser = context.read<LoginViewModel>().user;
    if (currentUser == null) return;
    final userId = int.tryParse(currentUser.id);
    if (userId != null) {
      await context.read<ProfileViewModel>().fetchUsers(
        currentUserId: userId,
        search: query,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentUser = context.watch<LoginViewModel>().user;
    final profileVM = context.watch<ProfileViewModel>();
    final users = profileVM.discoveredUsers;
    final errorMessage = profileVM.usersErrorMessage;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: TextField(
            controller: _searchController,
            onChanged: _onSearchChanged,
            textInputAction: TextInputAction.search,
            onSubmitted: (value) {
              _debounce?.cancel();
              _loadUsers(value);
            },
            decoration: InputDecoration(
              hintText: 'Cari nama atau username...',
              hintStyle: const TextStyle(color: AppColors.secondary, fontSize: 14),
              prefixIcon: const Icon(Icons.search, color: AppColors.secondary),
              suffixIcon: _searchController.text.isNotEmpty
                  ? IconButton(
                      icon: const Icon(
                        Icons.clear,
                        size: 18,
                        color: AppColors.secondary,
                      ),
                      onPressed: () {
                        _debounce?.cancel();
                        _searchController.clear();
                        setState(() {});
                        _loadUsers('');
                      },
                    )
                  : null,
              filled: true,
              fillColor: AppColors.surfaceContainerLow,
              contentPadding: const EdgeInsets.symmetric(vertical: 12),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none,
              ),
            ),
          ),
        ),
        if (profileVM.isLoadingUsers && users.isNotEmpty)
          const LinearProgressIndicator(
            minHeight: 2,
            color: AppColors.primaryContainer,
            backgroundColor: AppColors.surfaceContainerHighest,
          )
        else
          const Divider(height: 1, color: AppColors.surfaceContainerHighest),
        Expanded(
          child: profileVM.isLoadingUsers && users.isEmpty
              ? const Center(child: CircularProgressIndicator(color: AppColors.primary))
              : errorMessage != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(
                          Icons.error_outline,
                          size: 40,
                          color: AppColors.error,
                        ),
                        const Gap(10),
                        Text(
                          errorMessage,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: AppColors.secondary,
                            fontSize: 13,
                          ),
                        ),
                        const Gap(14),
                        ElevatedButton(
                          onPressed: () => _loadUsers(_searchController.text),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primaryContainer,
                            foregroundColor: Colors.white,
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          child: const Text('Coba Lagi'),
                        ),
                      ],
                    ),
                  ),
                )
              : users.isEmpty
              ? Center(
                  child: Text(
                    _searchController.text.trim().isEmpty
                        ? 'Belum ada pengguna lain.'
                        : 'Tidak ada pengguna ditemukan untuk "${_searchController.text.trim()}".',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: AppColors.secondary),
                  ),
                )
              : RefreshIndicator(
                  color: AppColors.primary,
                  onRefresh: () => _loadUsers(_searchController.text),
                  child: ListView.separated(
                    controller: _scrollController,
                    physics: const AlwaysScrollableScrollPhysics(),
                    itemCount:
                        users.length + (profileVM.isLoadingMoreUsers ? 1 : 0),
                    separatorBuilder: (_, _) =>
                        const Divider(height: 1, color: AppColors.surfaceContainerLow),
                    itemBuilder: (context, index) {
                      if (index >= users.length) {
                        return const Padding(
                          padding: EdgeInsets.symmetric(vertical: 16),
                          child: Center(
                            child: SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: AppColors.primary,
                              ),
                            ),
                          ),
                        );
                      }

                      final item = users[index];
                      final targetId = int.tryParse(item.id) ?? 0;
                      final isBusy = _pendingFollowIds.contains(targetId);

                      return ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 6,
                        ),
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) =>
                                  ProfileView(userId: targetId),
                            ),
                          );
                        },
                        leading: CircleAvatar(
                          radius: 24,
                          backgroundColor: AppColors.surfaceContainerLow,
                          backgroundImage: NetworkImage(
                            ApiConstants.getImageUrl(item.avatar),
                          ),
                        ),
                        title: Text(
                          item.name,
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 14,
                            color: AppColors.onSurface,
                          ),
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '@${item.username}',
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppColors.secondary,
                              ),
                            ),
                            const Gap(2),
                            Text(
                              '${item.followersCount} Followers',
                              style: const TextStyle(
                                fontSize: 11,
                                color: AppColors.secondary,
                              ),
                            ),
                          ],
                        ),
                        trailing: SizedBox(
                          height: 34,
                          child: ElevatedButton(
                            onPressed: isBusy
                                ? null
                                : () async {
                                    final myId = int.tryParse(
                                      currentUser?.id ?? '',
                                    );
                                    if (myId == null) return;

                                    final profileViewModel =
                                        context.read<ProfileViewModel>();
                                    final postViewModel =
                                        context.read<PostViewModel>();

                                    setState(() {
                                      _pendingFollowIds.add(targetId);
                                    });

                                    final newStatus = await profileViewModel
                                        .toggleFollow(
                                          followerId: myId,
                                          followingId: targetId,
                                        );

                                    if (!mounted) return;
                                    setState(() {
                                      _pendingFollowIds.remove(targetId);
                                    });

                                    if (newStatus != null) {
                                      postViewModel.syncFollowStatus(
                                        targetId,
                                        newStatus,
                                      );
                                    }
                                  },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: item.isFollowed
                                  ? AppColors.surfaceContainerLow
                                  : AppColors.primaryContainer,
                              foregroundColor: item.isFollowed
                                  ? AppColors.onSurface
                                  : Colors.white,
                              elevation: 0,
                              side: item.isFollowed
                                  ? const BorderSide(color: AppColors.surfaceContainerHighest)
                                  : BorderSide.none,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8),
                              ),
                            ),
                            child: Text(
                              item.isFollowed ? 'Following' : 'Follow',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
        ),
      ],
    );
  }
}

