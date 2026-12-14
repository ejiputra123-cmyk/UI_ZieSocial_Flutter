import 'package:flutter/material.dart';
import 'package:gap/gap.dart';
import 'package:provider/provider.dart';
import 'package:ziesocial/core/app_colors.dart';
import 'package:ziesocial/viewmodel/login_viewmodel.dart';
import 'package:ziesocial/viewmodel/reel_comment_viewmodel.dart';
import 'package:ziesocial/viewmodel/reel_viewmodel.dart';

class ReelCommentBottomSheet extends StatefulWidget {
  final int reelId;

  const ReelCommentBottomSheet({super.key, required this.reelId});

  static Future<void> show(BuildContext context, int reelId) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF141416),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => ReelCommentBottomSheet(reelId: reelId),
    );
  }

  @override
  State<ReelCommentBottomSheet> createState() => _ReelCommentBottomSheetState();
}

class _ReelCommentBottomSheetState extends State<ReelCommentBottomSheet> {
  final TextEditingController _controller = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<ReelCommentViewModel>().fetchComments(widget.reelId);
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submitComment() async {
    final text = _controller.text.trim();
    if (text.isEmpty) return;

    final commentVM = context.read<ReelCommentViewModel>();
    final reelVM = context.read<ReelViewModel>();
    final ok = await commentVM.addComment(
      reelId: widget.reelId,
      comment: text,
    );
    if (!mounted) return;
    if (ok) {
      _controller.clear();
      reelVM.incrementCommentCount(widget.reelId, 1);
    } else if (commentVM.errorMessage != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(commentVM.errorMessage!)),
      );
    }
  }

  Future<void> _deleteComment(int commentId) async {
    final commentVM = context.read<ReelCommentViewModel>();
    final reelVM = context.read<ReelViewModel>();
    final ok = await commentVM.deleteComment(commentId);
    if (!mounted) return;
    if (ok) {
      reelVM.incrementCommentCount(widget.reelId, -1);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final commentVM = context.watch<ReelCommentViewModel>();
    final currentUserId =
        int.tryParse(context.watch<LoginViewModel>().user?.id ?? '') ?? 0;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.65,
        child: Column(
          children: [
            const Gap(10),
            Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.white24,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const Gap(12),
            const Text(
              'Komentar',
              style: TextStyle(
                color: Colors.white,
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
            const Gap(10),
            const Divider(height: 1, color: Colors.white12),
            Expanded(
              child: commentVM.isLoading
                  ? const Center(
                      child: CircularProgressIndicator(color: Colors.white),
                    )
                  : commentVM.comments.isEmpty
                  ? const Center(
                      child: Text(
                        'Belum ada komentar. Jadilah yang pertama!',
                        style: TextStyle(color: Colors.white60, fontSize: 13),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                      itemCount: commentVM.comments.length,
                      itemBuilder: (context, index) {
                        final item = commentVM.comments[index];
                        final isOwn = item.userId == currentUserId;
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 14),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              CircleAvatar(
                                radius: 17,
                                backgroundColor: Colors.white12,
                                backgroundImage: NetworkImage(item.userAvatar),
                                onBackgroundImageError: (_, _) {},
                              ),
                              const Gap(12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Text(
                                          item.username,
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontWeight: FontWeight.w600,
                                            fontSize: 13,
                                          ),
                                        ),
                                        const Gap(8),
                                        Text(
                                          item.timeAgo,
                                          style: const TextStyle(
                                            color: Colors.white54,
                                            fontSize: 11,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const Gap(3),
                                    Text(
                                      item.comment,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 13.5,
                                        height: 1.35,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (isOwn)
                                IconButton(
                                  onPressed: () => _deleteComment(item.id),
                                  icon: const Icon(
                                    Icons.delete_outline,
                                    color: Colors.white54,
                                    size: 18,
                                  ),
                                  constraints: const BoxConstraints(
                                    minWidth: 44,
                                    minHeight: 44,
                                  ),
                                ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
            const Divider(height: 1, color: Colors.white12),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _controller,
                        style: const TextStyle(color: Colors.white, fontSize: 14),
                        decoration: InputDecoration(
                          hintText: 'Tulis komentar...',
                          hintStyle: const TextStyle(color: Colors.white54),
                          filled: true,
                          fillColor: Colors.white10,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(22),
                            borderSide: BorderSide.none,
                          ),
                        ),
                        textInputAction: TextInputAction.send,
                        onSubmitted: (_) => _submitComment(),
                      ),
                    ),
                    const Gap(6),
                    IconButton(
                      onPressed: commentVM.isSubmitting ? null : _submitComment,
                      icon: commentVM.isSubmitting
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(
                              Icons.send_rounded,
                              color: AppColors.primaryContainer,
                            ),
                      constraints: const BoxConstraints(
                        minWidth: 44,
                        minHeight: 44,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
