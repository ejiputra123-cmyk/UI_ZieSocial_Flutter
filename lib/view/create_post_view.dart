import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:gap/gap.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';

import '../core/constants.dart';
import '../model/user_model.dart';
import '../viewmodel/create_post_viewmodel.dart';
import '../viewmodel/login_viewmodel.dart';

class CreatePostView extends StatefulWidget {
  final ImagePicker? imagePicker;

  const CreatePostView({super.key, this.imagePicker});

  @override
  State<CreatePostView> createState() => _CreatePostViewState();
}

class _CreatePostViewState extends State<CreatePostView> {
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
  final TextEditingController _captionController = TextEditingController();
  final FocusNode _captionFocusNode = FocusNode();

  File? _selectedImage;
  int? _selectedImageBytes;
  String? _inlineError;
  bool _hasCaptionText = false;
  bool _isCaptionValid = true;
  bool _isPickingImage = false;
  bool _isPromptingDiscard = false;

  bool get _hasDraft => _selectedImage != null || _hasCaptionText;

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
    final hasText = text.trim().isNotEmpty;
    final isValid = text.length <= _maxCaptionLength;

    if (hasText != _hasCaptionText || isValid != _isCaptionValid) {
      setState(() {
        _hasCaptionText = hasText;
        _isCaptionValid = isValid;
      });
    }
  }

  Future<void> _pickImage(ImageSource source) async {
    if (_isPickingImage || context.read<CreatePostViewModel>().isLoading) {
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
      final isDenied = e.code.toLowerCase().contains('denied') ||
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

  void _removeImage() {
    if (context.read<CreatePostViewModel>().isLoading) return;
    setState(() {
      _selectedImage = null;
      _selectedImageBytes = null;
      _inlineError = null;
    });
  }

  Future<void> _showSourceSheet() async {
    if (_isPickingImage || context.read<CreatePostViewModel>().isLoading) {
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
                  'Pilih Sumber Foto',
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
    final image = _selectedImage;
    if (image == null) return;

    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => _LocalImagePreviewPage(imageFile: image),
      ),
    );
  }

  Future<void> _handleAttemptClose() async {
    final isLoading = context.read<CreatePostViewModel>().isLoading;
    if (isLoading) return;

    if (!_hasDraft) {
      Navigator.of(context).pop();
      return;
    }

    final shouldDiscard = await _confirmDiscardDraft();
    if (shouldDiscard && mounted) {
      Navigator.of(context).pop();
    }
  }

  Future<bool> _confirmDiscardDraft() async {
    if (_isPromptingDiscard) return false;
    _isPromptingDiscard = true;

    try {
      final result = await showDialog<bool>(
        context: context,
        builder: (dialogContext) {
          return AlertDialog(
            backgroundColor: _surfaceContainerLowest,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            title: const Text(
              'Buang draf postingan?',
              style: TextStyle(
                color: _onSurface,
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
            ),
            content: const Text(
              'Foto atau caption yang sudah kamu buat belum diposting dan akan hilang.',
              style: TextStyle(
                color: _secondary,
                fontSize: 14,
                height: 1.45,
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                style: TextButton.styleFrom(
                  minimumSize: const Size(48, 48),
                  foregroundColor: _onSurface,
                ),
                child: const Text(
                  'Lanjut Edit',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(true),
                style: TextButton.styleFrom(
                  minimumSize: const Size(48, 48),
                  foregroundColor: _error,
                ),
                child: const Text(
                  'Buang',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          );
        },
      );
      return result ?? false;
    } finally {
      _isPromptingDiscard = false;
    }
  }

  Future<void> _submitPost() async {
    final createPostVM = context.read<CreatePostViewModel>();
    if (createPostVM.isLoading) return;

    final image = _selectedImage;
    if (image == null) {
      setState(() {
        _inlineError = 'Silakan pilih foto terlebih dahulu.';
      });
      return;
    }

    if (_captionController.text.length > _maxCaptionLength) {
      setState(() {
        _inlineError =
            'Caption maksimal $_maxCaptionLength karakter.';
      });
      return;
    }

    final user = context.read<LoginViewModel>().user;
    final userId = user != null ? int.tryParse(user.id) : null;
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

    final success = await createPostVM.createPost(
      userId: userId,
      imagePath: image.path,
      caption: _captionController.text.trim(),
    );

    if (!mounted) return;

    if (success) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            createPostVM.successMessage ?? 'Postingan berhasil diunggah!',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
      Navigator.of(context).pop(true);
    } else {
      setState(() {
        _inlineError =
            createPostVM.errorMessage ??
            'Gagal mengunggah postingan. Coba lagi.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isLoading = context.select<CreatePostViewModel, bool>(
      (vm) => vm.isLoading,
    );
    final user = context.watch<LoginViewModel>().user;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final canSubmit = _selectedImage != null && _isCaptionValid && !isLoading;

    return PopScope(
      canPop: !isLoading && !_hasDraft,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop || isLoading) return;
        final shouldDiscard = await _confirmDiscardDraft();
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
            label: 'Tutup halaman postingan',
            child: IconButton(
              icon: const Icon(Icons.close_rounded),
              tooltip: 'Tutup',
              onPressed: isLoading ? null : _handleAttemptClose,
            ),
          ),
          title: const Text(
            'Postingan Baru',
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
                onPressed: canSubmit ? _submitPost : null,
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
                child: isLoading
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: _secondary,
                        ),
                      )
                    : const Text(
                        'Posting',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
              ),
            ),
          ],
          bottom: PreferredSize(
            preferredSize: Size.fromHeight(isLoading ? 3 : 1),
            child: isLoading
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
                _AuthorHeader(user: user),
                if (_inlineError != null) ...[
                  const Gap(12),
                  _InlineErrorBanner(
                    message: _inlineError!,
                    onDismiss: isLoading
                        ? null
                        : () => setState(() => _inlineError = null),
                  ),
                ],
                const Gap(16),
                AnimatedSwitcher(
                  duration: disableAnimations
                      ? Duration.zero
                      : const Duration(milliseconds: 220),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  child: _selectedImage == null
                      ? _MediaEmptyState(
                          key: const ValueKey('media-empty'),
                          isBusy: isLoading || _isPickingImage,
                          onPickGallery: () => _pickImage(ImageSource.gallery),
                          onPickCamera: () => _pickImage(ImageSource.camera),
                        )
                      : _MediaPreviewStage(
                          key: ValueKey(_selectedImage!.path),
                          imageFile: _selectedImage!,
                          fileSizeBytes: _selectedImageBytes,
                          isBusy: isLoading || _isPickingImage,
                          onTapPreview: _openFullScreenPreview,
                          onReplace: _showSourceSheet,
                          onRemove: _removeImage,
                        ),
                ),
                const Gap(16),
                TextField(
                  controller: _captionController,
                  focusNode: _captionFocusNode,
                  enabled: !isLoading,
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
                      label: 'Pilih foto dari galeri',
                      child: IconButton(
                        onPressed: (isLoading || _isPickingImage)
                            ? null
                            : () => _pickImage(ImageSource.gallery),
                        icon: const Icon(Icons.photo_library_outlined),
                        color: _primary,
                        tooltip: 'Galeri',
                      ),
                    ),
                    Semantics(
                      button: true,
                      label: 'Ambil foto dari kamera',
                      child: IconButton(
                        onPressed: (isLoading || _isPickingImage)
                            ? null
                            : () => _pickImage(ImageSource.camera),
                        icon: const Icon(Icons.photo_camera_outlined),
                        color: _primary,
                        tooltip: 'Kamera',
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

class _AuthorHeader extends StatelessWidget {
  final UserModel? user;

  const _AuthorHeader({required this.user});

  String _resolveInitials(UserModel? user) {
    final source = user?.name.trim().isNotEmpty == true
        ? user!.name.trim()
        : (user?.username.trim() ?? '');
    if (source.isEmpty) return 'Z';
    return source[0].toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final avatarUrl = ApiConstants.getMediaUrl(user?.avatar);
    final displayName = user?.name.trim().isNotEmpty == true
        ? user!.name
        : 'Pengguna ZieSocial';
    final username = user?.username.trim() ?? '';

    return Row(
      children: [
        CircleAvatar(
          radius: 20,
          backgroundColor: _CreatePostViewState._primaryFixed,
          backgroundImage:
              avatarUrl != null ? NetworkImage(avatarUrl) : null,
          child: avatarUrl == null
              ? Text(
                  _resolveInitials(user),
                  style: const TextStyle(
                    color: _CreatePostViewState._primary,
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                  ),
                )
              : null,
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
                  color: _CreatePostViewState._onSurface,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (username.isNotEmpty) ...[
                const Gap(2),
                Text(
                  '@$username',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: _CreatePostViewState._secondary,
                    fontSize: 13,
                  ),
                ),
              ],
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
          color: _CreatePostViewState._errorContainer,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            const Icon(
              Icons.error_outline_rounded,
              color: _CreatePostViewState._error,
              size: 20,
            ),
            const Gap(10),
            Expanded(
              child: Text(
                message,
                style: const TextStyle(
                  color: _CreatePostViewState._error,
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
                color: _CreatePostViewState._error,
              ),
              tooltip: 'Tutup pesan',
            ),
          ],
        ),
      ),
    );
  }
}

class _MediaEmptyState extends StatelessWidget {
  final bool isBusy;
  final VoidCallback onPickGallery;
  final VoidCallback onPickCamera;

  const _MediaEmptyState({
    super.key,
    required this.isBusy,
    required this.onPickGallery,
    required this.onPickCamera,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
      decoration: BoxDecoration(
        color: _CreatePostViewState._surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: _CreatePostViewState._surfaceContainerHighest,
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: const BoxDecoration(
              color: _CreatePostViewState._primaryFixed,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.add_photo_alternate_outlined,
              color: _CreatePostViewState._primary,
              size: 28,
            ),
          ),
          const Gap(14),
          const Text(
            'Tambahkan Foto',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: _CreatePostViewState._onSurface,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
          const Gap(4),
          const Text(
            'Format JPG/JPEG • Maks 5MB',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: _CreatePostViewState._secondary,
              fontSize: 13,
            ),
          ),
          const Gap(18),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 10,
            runSpacing: 10,
            children: [
              FilledButton.icon(
                onPressed: isBusy ? null : onPickGallery,
                style: FilledButton.styleFrom(
                  backgroundColor: _CreatePostViewState._primary,
                  foregroundColor: _CreatePostViewState._onPrimary,
                  minimumSize: const Size(0, 48),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 12,
                  ),
                  shape: const StadiumBorder(),
                  elevation: 0,
                ),
                icon: const Icon(Icons.photo_library_outlined, size: 18),
                label: const Text(
                  'Pilih Galeri',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              OutlinedButton.icon(
                onPressed: isBusy ? null : onPickCamera,
                style: OutlinedButton.styleFrom(
                  backgroundColor:
                      _CreatePostViewState._surfaceContainerLowest,
                  foregroundColor: _CreatePostViewState._onSurface,
                  side: const BorderSide(
                    color: _CreatePostViewState._surfaceContainerHighest,
                  ),
                  minimumSize: const Size(0, 48),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 12,
                  ),
                  shape: const StadiumBorder(),
                ),
                icon: const Icon(Icons.photo_camera_outlined, size: 18),
                label: const Text(
                  'Ambil Kamera',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MediaPreviewStage extends StatelessWidget {
  final File imageFile;
  final int? fileSizeBytes;
  final bool isBusy;
  final VoidCallback onTapPreview;
  final VoidCallback onReplace;
  final VoidCallback onRemove;

  const _MediaPreviewStage({
    super.key,
    required this.imageFile,
    required this.fileSizeBytes,
    required this.isBusy,
    required this.onTapPreview,
    required this.onReplace,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final screenHeight = MediaQuery.sizeOf(context).height;
    final maxPreviewHeight = (screenHeight * 0.42).clamp(220.0, 380.0);
    final sizeLabel = fileSizeBytes != null
        ? '${(fileSizeBytes! / (1024 * 1024)).toStringAsFixed(2)} MB'
        : null;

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
                    child: Image.file(
                      imageFile,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => Container(
                        color: _CreatePostViewState._surfaceContainerLow,
                        alignment: Alignment.center,
                        child: const Icon(
                          Icons.broken_image_outlined,
                          color: _CreatePostViewState._secondary,
                          size: 40,
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  height: 68,
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.black.withValues(alpha: 0.48),
                            Colors.transparent,
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  top: 8,
                  left: 8,
                  right: 8,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Semantics(
                        button: true,
                        label: 'Ganti foto',
                        child: TextButton.icon(
                          onPressed: isBusy ? null : onReplace,
                          style: TextButton.styleFrom(
                            backgroundColor:
                                Colors.black.withValues(alpha: 0.6),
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
                            'Ganti',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                      Semantics(
                        button: true,
                        label: 'Hapus foto',
                        child: IconButton(
                          onPressed: isBusy ? null : onRemove,
                          style: IconButton.styleFrom(
                            backgroundColor:
                                Colors.black.withValues(alpha: 0.6),
                            foregroundColor: Colors.white,
                            minimumSize: const Size(48, 48),
                          ),
                          icon: const Icon(Icons.close_rounded, size: 20),
                          tooltip: 'Hapus foto',
                        ),
                      ),
                    ],
                  ),
                ),
                if (sizeLabel != null)
                  Positioned(
                    left: 10,
                    bottom: 10,
                    child: IgnorePointer(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.64),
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
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LocalImagePreviewPage extends StatelessWidget {
  final File imageFile;

  const _LocalImagePreviewPage({required this.imageFile});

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
                child: Image.file(
                  imageFile,
                  fit: BoxFit.contain,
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
