import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:gap/gap.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';

import '../model/post_model.dart';
import '../viewmodel/login_viewmodel.dart';
import '../viewmodel/post_viewmodel.dart';
import '../viewmodel/profile_viewmodel.dart';

class EditPostView extends StatefulWidget {
  final PostModel post;
  final ImagePicker? imagePicker;

  const EditPostView({
    super.key,
    required this.post,
    this.imagePicker,
  });

  @override
  State<EditPostView> createState() => _EditPostViewState();
}

class _EditPostViewState extends State<EditPostView> {
  static const int _maxCaptionLength = 500;
  static const int _maxImageBytes = 5 * 1024 * 1024;

  // Design System tokens aligned with HomeView & PostCard
  static const Color _surface = Color(0xFFFCF9F8);
  static const Color _surfaceContainerLowest = Color(0xFFFFFFFF);
  static const Color _surfaceContainerLow = Color(0xFFF6F3F2);
  static const Color _surfaceContainerHighest = Color(0xFFE5E2E1);
  static const Color _primary = Color(0xFF4D3BCE);
  static const Color _primaryFixed = Color(0xFFE4DFFF);
  static const Color _onPrimary = Color(0xFFFFFFFF);
  static const Color _onSurface = Color(0xFF1C1B1B);
  static const Color _secondary = Color(0xFF5E5D6C);
  static const Color _warning = Color(0xFFB45309);
  static const Color _error = Color(0xFFBA1A1A);
  static const Color _errorContainer = Color(0xFFFFDAD6);

  late final ImagePicker _picker = widget.imagePicker ?? ImagePicker();
  late final String _initialCaption = widget.post.caption.trim();
  late final TextEditingController _captionController =
      TextEditingController(text: widget.post.caption);
  final FocusNode _captionFocusNode = FocusNode();

  File? _selectedImage;
  int? _selectedImageBytes;
  String? _inlineError;
  late bool _isCaptionValid = widget.post.caption.length <= _maxCaptionLength;
  bool _isCaptionDirty = false;
  bool _isPickingImage = false;
  bool _isPromptingDiscard = false;

  bool get _hasChanges => _isCaptionDirty || _selectedImage != null;

  @override
  void initState() {
    super.initState();
    _captionController.addListener(_onCaptionChanged);
  }

  @override
  void dispose() {
    _captionController.removeListener(_onCaptionChanged);
    _captionController.dispose();
    _captionFocusNode.dispose();
    super.dispose();
  }

  void _onCaptionChanged() {
    final text = _captionController.text;
    final captionDirty = text.trim() != _initialCaption;
    final isValid = text.length <= _maxCaptionLength;

    if (captionDirty != _isCaptionDirty || isValid != _isCaptionValid) {
      setState(() {
        _isCaptionDirty = captionDirty;
        _isCaptionValid = isValid;
      });
    }
  }

  Future<void> _pickImage(ImageSource source) async {
    if (_isPickingImage || context.read<PostViewModel>().isSubmitting) {
      return;
    }

    setState(() {
      _isPickingImage = true;
      _inlineError = null;
    });

    try {
      final XFile? picked = await _picker.pickImage(
        source: source,
        imageQuality: 85,
        maxWidth: 1600,
      );

      if (picked == null) {
        return;
      }

      final ext = p.extension(picked.path).toLowerCase();
      if (ext != '.jpg' && ext != '.jpeg') {
        if (!mounted) return;
        setState(() {
          _inlineError = 'Format foto harus JPG atau JPEG.';
        });
        return;
      }

      final file = File(picked.path);
      final fileBytes = await file.length();
      if (fileBytes > _maxImageBytes) {
        if (!mounted) return;
        setState(() {
          _inlineError = 'Ukuran foto melebihi batas maksimal 5MB.';
        });
        return;
      }

      if (!mounted) return;
      setState(() {
        _selectedImage = file;
        _selectedImageBytes = fileBytes;
        _inlineError = null;
      });
    } on PlatformException catch (e) {
      if (!mounted) return;
      final isDenied =
          e.code.toLowerCase().contains('denied') ||
          e.code.toLowerCase().contains('permission');
      setState(() {
        _inlineError = isDenied
            ? 'Izin akses kamera atau galeri ditolak. Aktifkan di pengaturan perangkat.'
            : 'Gagal mengambil foto. Silakan coba lagi.';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _inlineError = 'Gagal mengambil foto. Silakan coba lagi.';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isPickingImage = false;
        });
      }
    }
  }

  void _revertSelectedImage() {
    if (context.read<PostViewModel>().isSubmitting) return;
    setState(() {
      _selectedImage = null;
      _selectedImageBytes = null;
      _inlineError = null;
    });
  }

  Future<void> _showSourceSheet() async {
    if (_isPickingImage || context.read<PostViewModel>().isSubmitting) {
      return;
    }

    final ImageSource? selectedSource = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: _surfaceContainerLowest,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: _surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ),
                const Gap(16),
                const Text(
                  'Ganti Foto Postingan',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: _onSurface,
                  ),
                ),
                const Gap(8),
                ListTile(
                  minTileHeight: 52,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  leading: const Icon(
                    Icons.photo_library_outlined,
                    color: _primary,
                  ),
                  title: const Text(
                    'Pilih dari Galeri',
                    style: TextStyle(
                      color: _onSurface,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  onTap: () =>
                      Navigator.of(sheetContext).pop(ImageSource.gallery),
                ),
                ListTile(
                  minTileHeight: 52,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  leading: const Icon(
                    Icons.photo_camera_outlined,
                    color: _primary,
                  ),
                  title: const Text(
                    'Ambil dengan Kamera',
                    style: TextStyle(
                      color: _onSurface,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  onTap: () =>
                      Navigator.of(sheetContext).pop(ImageSource.camera),
                ),
              ],
            ),
          ),
        );
      },
    );

    if (selectedSource != null && mounted) {
      await _pickImage(selectedSource);
    }
  }

  Future<void> _openFullScreenPreview() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => _EditImagePreviewPage(
          localImage: _selectedImage,
          networkImageUrl: widget.post.imageUrl,
        ),
      ),
    );
  }

  Future<void> _handleAttemptClose() async {
    final isSubmitting = context.read<PostViewModel>().isSubmitting;
    if (isSubmitting) return;

    if (!_hasChanges) {
      Navigator.of(context).pop();
      return;
    }

    final shouldDiscard = await _confirmDiscardChanges();
    if (shouldDiscard && mounted) {
      Navigator.of(context).pop();
    }
  }

  Future<bool> _confirmDiscardChanges() async {
    if (_isPromptingDiscard) return false;
    _isPromptingDiscard = true;

    try {
      final result = await showModalBottomSheet<bool>(
        context: context,
        backgroundColor: _surfaceContainerLowest,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        builder: (sheetContext) {
          return SafeArea(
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
                        color: _surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                  ),
                  const Gap(16),
                  const Text(
                    'Buang perubahan?',
                    style: TextStyle(
                      color: _onSurface,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const Gap(6),
                  const Text(
                    'Perubahan caption atau foto yang kamu buat belum disimpan dan akan hilang.',
                    style: TextStyle(
                      color: _secondary,
                      fontSize: 14,
                      height: 1.45,
                    ),
                  ),
                  const Gap(20),
                  FilledButton(
                    onPressed: () => Navigator.of(sheetContext).pop(false),
                    style: FilledButton.styleFrom(
                      backgroundColor: _primary,
                      foregroundColor: _onPrimary,
                      minimumSize: const Size.fromHeight(48),
                      shape: const StadiumBorder(),
                      elevation: 0,
                    ),
                    child: const Text(
                      'Lanjut Edit',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                  const Gap(10),
                  OutlinedButton(
                    onPressed: () => Navigator.of(sheetContext).pop(true),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _error,
                      side: BorderSide(
                        color: _error.withValues(alpha: 0.35),
                      ),
                      minimumSize: const Size.fromHeight(48),
                      shape: const StadiumBorder(),
                    ),
                    child: const Text(
                      'Buang Perubahan',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      );
      return result ?? false;
    } finally {
      _isPromptingDiscard = false;
    }
  }

  Future<void> _saveChanges() async {
    final postViewModel = context.read<PostViewModel>();
    if (postViewModel.isSubmitting || !_hasChanges) return;

    if (_captionController.text.length > _maxCaptionLength) {
      setState(() {
        _inlineError = 'Caption maksimal $_maxCaptionLength karakter.';
      });
      return;
    }

    final currentUser = context.read<LoginViewModel>().user;
    final userId = currentUser != null ? int.tryParse(currentUser.id) : null;
    if (userId == null) {
      setState(() {
        _inlineError = 'Sesi login tidak ditemukan. Silakan masuk kembali.';
      });
      return;
    }

    _captionFocusNode.unfocus();
    setState(() {
      _inlineError = null;
    });

    final trimmedCaption = _captionController.text.trim();
    final updated = await postViewModel.updatePost(
      postId: widget.post.id,
      userId: userId,
      caption: trimmedCaption,
      newImagePath: _selectedImage?.path,
    );

    if (!mounted) return;

    if (updated != null) {
      widget.post.caption = updated.caption;
      if (updated.imageUrl != null && updated.imageUrl!.isNotEmpty) {
        widget.post.imageUrl = updated.imageUrl!;
      }
      if (updated.updatedDate != null && updated.updatedDate!.isNotEmpty) {
        widget.post.updatedDate = updated.updatedDate;
      }

      context.read<ProfileViewModel>().syncEditedPost(
        postId: widget.post.id,
        caption: updated.caption,
        imageUrl: updated.imageUrl,
        updatedDate: updated.updatedDate,
      );

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Postingan berhasil diperbarui.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      Navigator.of(context).pop(true);
    } else {
      setState(() {
        _inlineError =
            postViewModel.errorMessage ?? 'Gagal memperbarui postingan.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isSubmitting = context.select<PostViewModel, bool>(
      (vm) => vm.isSubmitting,
    );
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final canSubmit = _hasChanges && _isCaptionValid && !isSubmitting;

    return PopScope(
      canPop: !isSubmitting && !_hasChanges,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop || isSubmitting) return;
        final shouldDiscard = await _confirmDiscardChanges();
        if (shouldDiscard && context.mounted) {
          Navigator.of(context).pop();
        }
      },
      child: Scaffold(
        backgroundColor: _surface,
        resizeToAvoidBottomInset: true,
        appBar: AppBar(
          backgroundColor: _surface,
          foregroundColor: _onSurface,
          elevation: 0,
          scrolledUnderElevation: 0,
          surfaceTintColor: Colors.transparent,
          centerTitle: false,
          leadingWidth: 56,
          leading: Semantics(
            button: true,
            label: 'Tutup halaman edit postingan',
            child: IconButton(
              icon: const Icon(Icons.close_rounded),
              tooltip: 'Tutup',
              onPressed: isSubmitting ? null : _handleAttemptClose,
            ),
          ),
          title: const Text(
            'Edit Postingan',
            style: TextStyle(
              color: _onSurface,
              fontSize: 18,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.2,
            ),
          ),
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: FilledButton(
                onPressed: canSubmit ? _saveChanges : null,
                style: FilledButton.styleFrom(
                  backgroundColor: _primary,
                  foregroundColor: _onPrimary,
                  disabledBackgroundColor: _surfaceContainerHighest,
                  disabledForegroundColor: _secondary,
                  minimumSize: const Size(84, 40),
                  tapTargetSize: MaterialTapTargetSize.padded,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 10,
                  ),
                  shape: const StadiumBorder(),
                  elevation: 0,
                ),
                child: isSubmitting
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: _secondary,
                        ),
                      )
                    : const Text(
                        'Simpan',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
              ),
            ),
          ],
          bottom: PreferredSize(
            preferredSize: Size.fromHeight(isSubmitting ? 3 : 1),
            child: isSubmitting
                ? const LinearProgressIndicator(
                    minHeight: 3,
                    color: _primary,
                    backgroundColor: _primaryFixed,
                  )
                : Container(height: 1, color: _surfaceContainerHighest),
          ),
        ),
        body: SafeArea(
          top: false,
          bottom: false,
          child: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _OriginalPostHeader(post: widget.post),
                if (_inlineError != null) ...[
                  const Gap(12),
                  _InlineErrorBanner(
                    message: _inlineError!,
                    onDismiss: isSubmitting
                        ? null
                        : () => setState(() => _inlineError = null),
                  ),
                ],
                const Gap(16),
                _EditMediaPreviewStage(
                  localImage: _selectedImage,
                  networkImageUrl: widget.post.imageUrl,
                  fileSizeBytes: _selectedImageBytes,
                  isBusy: isSubmitting || _isPickingImage,
                  disableAnimations: disableAnimations,
                  onTapPreview: _openFullScreenPreview,
                  onReplace: _showSourceSheet,
                  onRevert: _selectedImage != null ? _revertSelectedImage : null,
                ),
                const Gap(16),
                TextField(
                  controller: _captionController,
                  focusNode: _captionFocusNode,
                  enabled: !isSubmitting,
                  minLines: 3,
                  maxLines: null,
                  textCapitalization: TextCapitalization.sentences,
                  keyboardType: TextInputType.multiline,
                  style: const TextStyle(
                    color: _onSurface,
                    fontSize: 15,
                    height: 1.5,
                  ),
                  decoration: const InputDecoration(
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    disabledBorder: InputBorder.none,
                    isDense: true,
                    contentPadding: EdgeInsets.zero,
                    hintText: 'Tulis caption untuk postinganmu...',
                    hintStyle: TextStyle(
                      color: _secondary,
                      fontSize: 15,
                      height: 1.5,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        bottomNavigationBar: Material(
          color: _surfaceContainerLowest,
          child: DecoratedBox(
            decoration: const BoxDecoration(
              border: Border(
                top: BorderSide(color: _surfaceContainerHighest),
              ),
            ),
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 6,
                ),
                child: Row(
                  children: [
                    Semantics(
                      button: true,
                      label: 'Pilih foto pengganti dari galeri',
                      child: IconButton(
                        onPressed: (isSubmitting || _isPickingImage)
                            ? null
                            : () => _pickImage(ImageSource.gallery),
                        icon: const Icon(Icons.photo_library_outlined),
                        color: _primary,
                        tooltip: 'Galeri',
                      ),
                    ),
                    Semantics(
                      button: true,
                      label: 'Ambil foto pengganti dari kamera',
                      child: IconButton(
                        onPressed: (isSubmitting || _isPickingImage)
                            ? null
                            : () => _pickImage(ImageSource.camera),
                        icon: const Icon(Icons.photo_camera_outlined),
                        color: _primary,
                        tooltip: 'Kamera',
                      ),
                    ),
                    if (_selectedImage != null)
                      Semantics(
                        button: true,
                        label: 'Kembalikan ke foto asli',
                        child: IconButton(
                          onPressed: isSubmitting ? null : _revertSelectedImage,
                          icon: const Icon(Icons.undo_rounded),
                          color: _secondary,
                          tooltip: 'Kembalikan foto asli',
                        ),
                      ),
                    const Spacer(),
                    Padding(
                      padding: const EdgeInsets.only(right: 12),
                      child: ValueListenableBuilder<TextEditingValue>(
                        valueListenable: _captionController,
                        builder: (_, value, _) {
                          final length = value.text.length;
                          final Color counterColor;
                          if (length > _maxCaptionLength) {
                            counterColor = _error;
                          } else if (length > (_maxCaptionLength * 0.85)) {
                            counterColor = _warning;
                          } else {
                            counterColor = _secondary;
                          }

                          return Text(
                            '$length / $_maxCaptionLength',
                            style: TextStyle(
                              color: counterColor,
                              fontSize: 12,
                              fontWeight: length > _maxCaptionLength
                                  ? FontWeight.w600
                                  : FontWeight.w500,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _OriginalPostHeader extends StatelessWidget {
  final PostModel post;

  const _OriginalPostHeader({required this.post});

  String _resolveInitial() {
    final source = post.location.trim().isNotEmpty
        ? post.location.trim()
        : post.username.trim();
    if (source.isEmpty) return 'Z';
    return source[0].toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final displayName = post.location.trim().isNotEmpty
        ? post.location
        : post.username;
    final avatarFallback = Container(
      width: 40,
      height: 40,
      color: _EditPostViewState._primaryFixed,
      alignment: Alignment.center,
      child: Text(
        _resolveInitial(),
        style: const TextStyle(
          color: _EditPostViewState._primary,
          fontWeight: FontWeight.w700,
          fontSize: 15,
        ),
      ),
    );

    return Row(
      children: [
        ClipOval(
          child: SizedBox(
            width: 40,
            height: 40,
            child: post.userAvatar.trim().isNotEmpty
                ? Image.network(
                    post.userAvatar,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => avatarFallback,
                  )
                : avatarFallback,
          ),
        ),
        const Gap(12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                displayName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: _EditPostViewState._onSurface,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Gap(2),
              Text(
                '@${post.username} • ${post.timeAgo}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: _EditPostViewState._secondary,
                  fontSize: 13,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _InlineErrorBanner extends StatelessWidget {
  final String message;
  final VoidCallback? onDismiss;

  const _InlineErrorBanner({
    required this.message,
    required this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
        decoration: BoxDecoration(
          color: _EditPostViewState._errorContainer,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            const Icon(
              Icons.error_outline_rounded,
              color: _EditPostViewState._error,
              size: 20,
            ),
            const Gap(10),
            Expanded(
              child: Text(
                message,
                style: const TextStyle(
                  color: _EditPostViewState._error,
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  height: 1.35,
                ),
              ),
            ),
            IconButton(
              onPressed: onDismiss,
              icon: const Icon(
                Icons.close_rounded,
                size: 18,
                color: _EditPostViewState._error,
              ),
              tooltip: 'Tutup pesan',
            ),
          ],
        ),
      ),
    );
  }
}

class _EditMediaPreviewStage extends StatelessWidget {
  final File? localImage;
  final String networkImageUrl;
  final int? fileSizeBytes;
  final bool isBusy;
  final bool disableAnimations;
  final VoidCallback onTapPreview;
  final VoidCallback onReplace;
  final VoidCallback? onRevert;

  const _EditMediaPreviewStage({
    required this.localImage,
    required this.networkImageUrl,
    required this.fileSizeBytes,
    required this.isBusy,
    required this.disableAnimations,
    required this.onTapPreview,
    required this.onReplace,
    required this.onRevert,
  });

  @override
  Widget build(BuildContext context) {
    final screenHeight = MediaQuery.sizeOf(context).height;
    final maxPreviewHeight = (screenHeight * 0.40).clamp(220.0, 360.0);
    final sizeLabel = (localImage != null && fileSizeBytes != null)
        ? '${(fileSizeBytes! / (1024 * 1024)).toStringAsFixed(2)} MB'
        : null;

    Widget buildFallback({required IconData icon}) {
      return Container(
        color: _EditPostViewState._surfaceContainerLow,
        alignment: Alignment.center,
        child: Icon(
          icon,
          color: _EditPostViewState._secondary,
          size: 40,
        ),
      );
    }

    final Widget imageWidget = localImage != null
        ? Image.file(
            localImage!,
            key: ValueKey(localImage!.path),
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) =>
                buildFallback(icon: Icons.broken_image_outlined),
          )
        : (networkImageUrl.trim().isNotEmpty
            ? Image.network(
                networkImageUrl,
                key: ValueKey(networkImageUrl),
                fit: BoxFit.cover,
                loadingBuilder: (_, child, loadingProgress) {
                  if (loadingProgress == null) return child;
                  return Container(
                    color: _EditPostViewState._surfaceContainerLow,
                    alignment: Alignment.center,
                    child: const CircularProgressIndicator(
                      strokeWidth: 2,
                      color: _EditPostViewState._primary,
                    ),
                  );
                },
                errorBuilder: (_, _, _) =>
                    buildFallback(icon: Icons.broken_image_outlined),
              )
            : buildFallback(icon: Icons.image_outlined));

    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxPreviewHeight),
        child: AspectRatio(
          aspectRatio: 4 / 5,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: Stack(
              fit: StackFit.expand,
              children: [
                GestureDetector(
                  onTap: onTapPreview,
                  child: Semantics(
                    image: true,
                    button: true,
                    label: 'Pratinjau foto postingan, ketuk untuk memperbesar',
                    child: AnimatedSwitcher(
                      duration: disableAnimations
                          ? Duration.zero
                          : const Duration(milliseconds: 200),
                      switchInCurve: Curves.easeOutCubic,
                      switchOutCurve: Curves.easeInCubic,
                      child: SizedBox.expand(child: imageWidget),
                    ),
                  ),
                ),
                if (localImage != null)
                  Positioned(
                    top: 12,
                    left: 12,
                    child: IgnorePointer(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: _EditPostViewState._primary,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: const Text(
                          'Foto baru',
                          style: TextStyle(
                            color: _EditPostViewState._onPrimary,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ),
                Positioned(
                  top: 8,
                  right: 8,
                  child: Semantics(
                    button: true,
                    label: 'Ganti foto',
                    child: TextButton.icon(
                      onPressed: isBusy ? null : onReplace,
                      style: TextButton.styleFrom(
                        backgroundColor: Colors.black.withValues(alpha: 0.65),
                        foregroundColor: Colors.white,
                        minimumSize: const Size(48, 48),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                        shape: const StadiumBorder(),
                      ),
                      icon: const Icon(Icons.swap_horiz_rounded, size: 18),
                      label: const Text(
                        'Ganti Foto',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ),
                if (sizeLabel != null)
                  Positioned(
                    left: 12,
                    bottom: 12,
                    child: IgnorePointer(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.65),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          sizeLabel,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                    ),
                  ),
                if (onRevert != null)
                  Positioned(
                    right: 8,
                    bottom: 8,
                    child: Semantics(
                      button: true,
                      label: 'Kembalikan ke foto asli',
                      child: TextButton.icon(
                        onPressed: isBusy ? null : onRevert,
                        style: TextButton.styleFrom(
                          backgroundColor: Colors.black.withValues(alpha: 0.65),
                          foregroundColor: Colors.white,
                          minimumSize: const Size(48, 48),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                          shape: const StadiumBorder(),
                        ),
                        icon: const Icon(Icons.undo_rounded, size: 18),
                        label: const Text(
                          'Kembalikan',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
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

class _EditImagePreviewPage extends StatelessWidget {
  final File? localImage;
  final String networkImageUrl;

  const _EditImagePreviewPage({
    required this.localImage,
    required this.networkImageUrl,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(
          children: [
            Center(
              child: InteractiveViewer(
                minScale: 1.0,
                maxScale: 4.0,
                child: localImage != null
                    ? Image.file(localImage!, fit: BoxFit.contain)
                    : Image.network(
                        networkImageUrl,
                        fit: BoxFit.contain,
                        errorBuilder: (_, _, _) => const Icon(
                          Icons.broken_image_outlined,
                          color: Colors.white54,
                          size: 56,
                        ),
                      ),
              ),
            ),
            Positioned(
              top: 8,
              left: 8,
              child: Semantics(
                button: true,
                label: 'Tutup pratinjau layar penuh',
                child: IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  style: IconButton.styleFrom(
                    backgroundColor: Colors.black.withValues(alpha: 0.56),
                    foregroundColor: Colors.white,
                    minimumSize: const Size(48, 48),
                  ),
                  icon: const Icon(Icons.close_rounded),
                  tooltip: 'Tutup',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
