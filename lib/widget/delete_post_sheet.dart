import 'package:flutter/material.dart';
import 'package:ziesocial/core/app_colors.dart';
import 'package:flutter/services.dart';
import 'package:gap/gap.dart';
import 'package:ziesocial/model/post_model.dart';

class DeletePostSheet extends StatefulWidget {
  final PostModel post;
  final Future<bool> Function() onConfirmDelete;
  final String? Function()? errorMessageProvider;

  const DeletePostSheet({
    super.key,
    required this.post,
    required this.onConfirmDelete,
    this.errorMessageProvider,
  });

  static Future<bool> show(
    BuildContext context, {
    required PostModel post,
    required Future<bool> Function() onConfirmDelete,
    String? Function()? errorMessageProvider,
  }) async {
    final result = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      isDismissible: true,
      enableDrag: false,
      backgroundColor: AppColors.surfaceContainerLowest,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => DeletePostSheet(
        post: post,
        onConfirmDelete: onConfirmDelete,
        errorMessageProvider: errorMessageProvider,
      ),
    );
    return result ?? false;
  }


  @override
  State<DeletePostSheet> createState() => _DeletePostSheetState();
}

class _DeletePostSheetState extends State<DeletePostSheet> {
  bool _isDeleting = false;
  String? _errorMessage;

  Future<void> _handleConfirm() async {
    if (_isDeleting) return;

    setState(() {
      _isDeleting = true;
      _errorMessage = null;
    });

    final success = await widget.onConfirmDelete();
    if (!mounted) return;

    if (success) {
      HapticFeedback.mediumImpact();
      Navigator.of(context).pop(true);
    } else {
      setState(() {
        _isDeleting = false;
        _errorMessage =
            widget.errorMessageProvider?.call() ??
            'Gagal menghapus postingan. Coba lagi.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final trimmedCaption = widget.post.caption.trim();
    final previewSubtitle = trimmedCaption.isNotEmpty
        ? trimmedCaption
        : '@${widget.post.username} • ${widget.post.timeAgo}';

    return PopScope(
      canPop: !_isDeleting,
      child: ModalBarrierDismissGuard(
        locked: _isDeleting,
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ),
                const Gap(18),
                Row(
                  children: [
                    _PostThumbnail(imageUrl: widget.post.imageUrl),
                    const Gap(12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Hapus postingan ini?',
                            style: TextStyle(
                              color: AppColors.onSurface,
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.2,
                            ),
                          ),
                          const Gap(3),
                          Text(
                            previewSubtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppColors.secondary,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const Gap(14),
                const Text(
                  'Postingan beserta foto, suka, dan komentarnya akan dihapus secara permanen dan tidak dapat dikembalikan.',
                  style: TextStyle(
                    color: AppColors.secondary,
                    fontSize: 14,
                    height: 1.45,
                  ),
                ),
                if (_errorMessage != null) ...[
                  const Gap(14),
                  Semantics(
                    liveRegion: true,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.errorContainer,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.error_outline_rounded,
                            color: AppColors.error,
                            size: 20,
                          ),
                          const Gap(10),
                          Expanded(
                            child: Text(
                              _errorMessage!,
                              style: const TextStyle(
                                color: AppColors.error,
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                                height: 1.35,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                const Gap(20),
                Semantics(
                  button: true,
                  label: 'Hapus postingan secara permanen',
                  child: FilledButton(
                    onPressed: _isDeleting ? null : _handleConfirm,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.error,
                      foregroundColor: Colors.white,
                      disabledBackgroundColor: AppColors.error
                          .withValues(alpha: 0.72),
                      disabledForegroundColor: Colors.white,
                      minimumSize: const Size.fromHeight(48),
                      shape: const StadiumBorder(),
                      elevation: 0,
                    ),
                    child: AnimatedSwitcher(
                      duration: disableAnimations
                          ? Duration.zero
                          : const Duration(milliseconds: 180),
                      child: _isDeleting
                          ? const Row(
                              key: ValueKey('deleting'),
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                ),
                                Gap(10),
                                Text(
                                  'Menghapus...',
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            )
                          : const Text(
                              'Hapus Permanen',
                              key: ValueKey('idle'),
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                    ),
                  ),
                ),
                const Gap(10),
                Semantics(
                  button: true,
                  label: 'Batal menghapus postingan',
                  child: FilledButton(
                    onPressed: _isDeleting
                        ? null
                        : () => Navigator.of(context).pop(false),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.surfaceContainer,
                      foregroundColor: AppColors.onSurface,
                      disabledBackgroundColor: AppColors.surfaceContainer
                          .withValues(alpha: 0.6),
                      disabledForegroundColor: AppColors.secondary,
                      minimumSize: const Size.fromHeight(48),
                      shape: const StadiumBorder(),
                      elevation: 0,
                    ),
                    child: const Text(
                      'Batal',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class ModalBarrierDismissGuard extends StatelessWidget {
  final bool locked;
  final Widget child;

  const ModalBarrierDismissGuard({
    super.key,
    required this.locked,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return AbsorbPointer(absorbing: locked, child: child);
  }
}

class _PostThumbnail extends StatelessWidget {
  final String imageUrl;

  const _PostThumbnail({required this.imageUrl});

  @override
  Widget build(BuildContext context) {
    final fallback = Container(
      width: 48,
      height: 48,
      color: AppColors.surfaceContainerLow,
      alignment: Alignment.center,
      child: const Icon(
        Icons.image_outlined,
        color: AppColors.secondary,
        size: 22,
      ),
    );

    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: SizedBox(
        width: 48,
        height: 48,
        child: imageUrl.trim().isNotEmpty
            ? Image.network(
                imageUrl,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => fallback,
              )
            : fallback,
      ),
    );
  }
}
