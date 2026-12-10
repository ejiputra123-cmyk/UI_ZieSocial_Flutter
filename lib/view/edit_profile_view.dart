import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:gap/gap.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';

import '../core/constants.dart';
import '../model/user_model.dart';
import '../viewmodel/login_viewmodel.dart';
import '../viewmodel/post_viewmodel.dart';
import '../viewmodel/profile_viewmodel.dart';
import '../widget/avatar_crop_view.dart';

class EditProfileView extends StatefulWidget {
  final UserModel user;
  final ImagePicker? imagePicker;

  const EditProfileView({
    super.key,
    required this.user,
    this.imagePicker,
  });

  @override
  State<EditProfileView> createState() => _EditProfileViewState();
}

class _EditProfileViewState extends State<EditProfileView> {
  static const int _maxNameLength = 50;
  static const int _minUsernameLength = 3;
  static const int _maxUsernameLength = 30;
  static const int _maxBioLength = 150;
  static const int _maxAvatarBytes = 5 * 1024 * 1024;
  static final RegExp _usernameRegex = RegExp(r'^[a-z0-9._]{3,30}$');

  // Design System tokens aligned with HomeView & PostCard
  static const Color _surface = Color(0xFFFCF9F8);
  static const Color _surfaceContainerLowest = Color(0xFFFFFFFF);
  static const Color _surfaceContainerLow = Color(0xFFF6F3F2);
  static const Color _surfaceContainer = Color(0xFFF0EDED);
  static const Color _surfaceContainerHighest = Color(0xFFE5E2E1);
  static const Color _primary = Color(0xFF4D3BCE);
  static const Color _primaryFixed = Color(0xFFE4DFFF);
  static const Color _onPrimary = Color(0xFFFFFFFF);
  static const Color _onSurface = Color(0xFF1C1B1B);
  static const Color _onSurfaceVariant = Color(0xFF474554);
  static const Color _secondary = Color(0xFF5E5D6C);
  static const Color _available = Color(0xFF15803D);
  static const Color _warning = Color(0xFFB45309);
  static const Color _error = Color(0xFFBA1A1A);
  static const Color _errorContainer = Color(0xFFFFDAD6);

  late final ImagePicker _picker = widget.imagePicker ?? ImagePicker();
  late final String _initialName = widget.user.name.trim();
  late final String _initialUsername = widget.user.username.trim().toLowerCase();
  late final String _initialBio = widget.user.bio.trim();
  late final String? _initialAvatarUrl = ApiConstants.getMediaUrl(
    widget.user.avatar,
  );

  late final TextEditingController _nameController = TextEditingController(
    text: widget.user.name,
  );
  late final TextEditingController _usernameController = TextEditingController(
    text: widget.user.username,
  );
  late final TextEditingController _bioController = TextEditingController(
    text: widget.user.bio,
  );

  final FocusNode _nameFocusNode = FocusNode();
  final FocusNode _usernameFocusNode = FocusNode();
  final FocusNode _bioFocusNode = FocusNode();

  File? _selectedAvatar;
  bool _removeAvatar = false;
  String? _avatarError;
  String? _serverUsernameError;
  String? _generalError;
  bool _isPickingAvatar = false;
  bool _isPromptingDiscard = false;

  Timer? _usernameDebounceTimer;
  int _usernameCheckRequestId = 0;
  UsernameCheckStatus _usernameCheckStatus = UsernameCheckStatus.idle;
  String? _usernameCheckMessage;
  final Set<String> _tempCroppedPaths = {};

  String? get _nameError {
    final trimmed = _nameController.text.trim();
    if (trimmed.isEmpty) return 'Nama lengkap tidak boleh kosong.';
    if (trimmed.length > _maxNameLength) {
      return 'Nama lengkap maksimal $_maxNameLength karakter.';
    }
    return null;
  }

  String? get _localUsernameError {
    final raw = _usernameController.text;
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return 'Username tidak boleh kosong.';
    if (trimmed.contains(RegExp(r'\s'))) {
      return 'Username tidak boleh mengandung spasi.';
    }
    if (trimmed.length < _minUsernameLength) {
      return 'Username minimal $_minUsernameLength karakter.';
    }
    if (trimmed.length > _maxUsernameLength) {
      return 'Username maksimal $_maxUsernameLength karakter.';
    }
    if (!_usernameRegex.hasMatch(trimmed)) {
      return 'Hanya boleh huruf kecil, angka, titik, atau garis bawah.';
    }
    return null;
  }

  String? get _usernameError {
    final local = _localUsernameError;
    if (local != null) return local;
    if (_serverUsernameError != null) return _serverUsernameError;
    if (_usernameCheckStatus == UsernameCheckStatus.taken) {
      return _usernameCheckMessage ?? 'Username sudah digunakan oleh pengguna lain.';
    }
    return null;
  }

  String? get _bioError {
    if (_bioController.text.trim().length > _maxBioLength) {
      return 'Bio maksimal $_maxBioLength karakter.';
    }
    return null;
  }

  bool get _isFormValid =>
      _nameError == null && _usernameError == null && _bioError == null;

  bool get _hasChanges =>
      _nameController.text.trim() != _initialName ||
      _usernameController.text.trim().toLowerCase() != _initialUsername ||
      _bioController.text.trim() != _initialBio ||
      _selectedAvatar != null ||
      _removeAvatar;

  bool get _hasActiveAvatar =>
      _selectedAvatar != null || (!_removeAvatar && _initialAvatarUrl != null);

  @override
  void initState() {
    super.initState();
    _nameController.addListener(_onTextChanged);
    _usernameController.addListener(_onUsernameChanged);
    _bioController.addListener(_onTextChanged);
  }

  @override
  void dispose() {
    _usernameDebounceTimer?.cancel();
    _cleanupAllTempFiles();
    _nameController.removeListener(_onTextChanged);
    _usernameController.removeListener(_onUsernameChanged);
    _bioController.removeListener(_onTextChanged);
    _nameController.dispose();
    _usernameController.dispose();
    _bioController.dispose();
    _nameFocusNode.dispose();
    _usernameFocusNode.dispose();
    _bioFocusNode.dispose();
    super.dispose();
  }

  void _cleanupTempFile(String? path) {
    if (path == null || !_tempCroppedPaths.contains(path)) return;
    _tempCroppedPaths.remove(path);
    try {
      final file = File(path);
      if (file.existsSync()) {
        file.deleteSync();
      }
    } catch (_) {
      // Best-effort cleanup for temporary crop files.
    }
  }

  void _cleanupAllTempFiles() {
    for (final path in _tempCroppedPaths.toList()) {
      _cleanupTempFile(path);
    }
  }

  void _onTextChanged() {
    if (_generalError != null) {
      _generalError = null;
    }
    setState(() {});
  }

  void _onUsernameChanged() {
    _usernameDebounceTimer?.cancel();
    final requestId = ++_usernameCheckRequestId;

    if (_serverUsernameError != null) {
      _serverUsernameError = null;
    }
    if (_generalError != null) {
      _generalError = null;
    }

    final normalized = _usernameController.text.trim().toLowerCase();
    if (normalized == _initialUsername || _localUsernameError != null) {
      setState(() {
        _usernameCheckStatus = UsernameCheckStatus.idle;
        _usernameCheckMessage = null;
      });
      return;
    }

    setState(() {
      _usernameCheckStatus = UsernameCheckStatus.checking;
      _usernameCheckMessage = 'Memeriksa ketersediaan...';
    });

    _usernameDebounceTimer = Timer(
      const Duration(milliseconds: 400),
      () => _checkUsernameAvailability(normalized, requestId),
    );
  }

  Future<void> _checkUsernameAvailability(
    String normalizedUsername,
    int requestId,
  ) async {
    final userId = int.tryParse(widget.user.id);
    if (userId == null) return;

    final profileVM = context.read<ProfileViewModel>();
    final result = await profileVM.checkUsernameAvailability(
      username: normalizedUsername,
      currentUserId: userId,
    );

    if (!mounted || requestId != _usernameCheckRequestId) return;

    setState(() {
      _usernameCheckStatus = result.status;
      _usernameCheckMessage = result.message;
    });
  }

  Future<void> _pickAvatar(ImageSource source) async {
    if (_isPickingAvatar || context.read<ProfileViewModel>().isUpdating) {
      return;
    }

    setState(() {
      _isPickingAvatar = true;
      _avatarError = null;
      _generalError = null;
    });

    try {
      final XFile? picked = await _picker.pickImage(
        source: source,
        imageQuality: 85,
        maxWidth: 1200,
      );

      if (picked == null) return;

      final ext = p.extension(picked.path).toLowerCase();
      if (ext != '.jpg' && ext != '.jpeg' && ext != '.png') {
        if (!mounted) return;
        setState(() {
          _avatarError = 'Format foto harus JPG, JPEG, atau PNG.';
        });
        return;
      }

      final file = File(picked.path);
      final fileBytes = await file.length();
      if (fileBytes > _maxAvatarBytes) {
        if (!mounted) return;
        setState(() {
          _avatarError = 'Ukuran foto maksimal 5MB.';
        });
        return;
      }

      if (!mounted) return;
      final croppedFile = await AvatarCropView.open(context, imageFile: file);
      if (croppedFile == null || !mounted) return;

      _cleanupTempFile(_selectedAvatar?.path);
      _tempCroppedPaths.add(croppedFile.path);

      setState(() {
        _selectedAvatar = croppedFile;
        _removeAvatar = false;
        _avatarError = null;
      });
    } on PlatformException catch (e) {
      if (!mounted) return;
      final isDenied =
          e.code.toLowerCase().contains('denied') ||
          e.code.toLowerCase().contains('permission');
      setState(() {
        _avatarError = isDenied
            ? 'Izin akses kamera atau galeri ditolak. Aktifkan di pengaturan perangkat.'
            : 'Gagal mengambil foto profil. Coba lagi.';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _avatarError = 'Gagal mengambil foto profil. Coba lagi.';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isPickingAvatar = false;
        });
      }
    }
  }

  Future<void> _showAvatarActionSheet() async {
    if (_isPickingAvatar || context.read<ProfileViewModel>().isUpdating) {
      return;
    }

    final hasPendingAvatarChange = _selectedAvatar != null || _removeAvatar;
    final canRemoveAvatar = _hasActiveAvatar;

    final action = await showModalBottomSheet<_AvatarAction>(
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
                  'Ubah Foto Profil',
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
                    Icons.photo_camera_outlined,
                    color: _primary,
                  ),
                  title: const Text(
                    'Ambil Foto',
                    style: TextStyle(
                      color: _onSurface,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  onTap: () => Navigator.of(sheetContext).pop(_AvatarAction.camera),
                ),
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
                      Navigator.of(sheetContext).pop(_AvatarAction.gallery),
                ),
                if (hasPendingAvatarChange)
                  ListTile(
                    minTileHeight: 52,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    leading: const Icon(
                      Icons.undo_rounded,
                      color: _onSurface,
                    ),
                    title: const Text(
                      'Kembalikan Foto Sebelumnya',
                      style: TextStyle(
                        color: _onSurface,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    onTap: () =>
                        Navigator.of(sheetContext).pop(_AvatarAction.revert),
                  ),
                if (canRemoveAvatar)
                  ListTile(
                    minTileHeight: 52,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    leading: const Icon(
                      Icons.delete_outline,
                      color: _error,
                    ),
                    title: const Text(
                      'Hapus Foto Profil',
                      style: TextStyle(
                        color: _error,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    onTap: () =>
                        Navigator.of(sheetContext).pop(_AvatarAction.remove),
                  ),
              ],
            ),
          ),
        );
      },
    );

    if (!mounted || action == null) return;

    switch (action) {
      case _AvatarAction.camera:
        await _pickAvatar(ImageSource.camera);
        break;
      case _AvatarAction.gallery:
        await _pickAvatar(ImageSource.gallery);
        break;
      case _AvatarAction.revert:
        _cleanupTempFile(_selectedAvatar?.path);
        setState(() {
          _selectedAvatar = null;
          _removeAvatar = false;
          _avatarError = null;
        });
        break;
      case _AvatarAction.remove:
        _cleanupTempFile(_selectedAvatar?.path);
        setState(() {
          _selectedAvatar = null;
          _removeAvatar = _initialAvatarUrl != null;
          _avatarError = null;
        });
        break;
    }
  }

  Future<void> _handleAttemptClose() async {
    final isUpdating = context.read<ProfileViewModel>().isUpdating;
    if (isUpdating) return;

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
                    'Buang perubahan profil?',
                    style: TextStyle(
                      color: _onSurface,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const Gap(6),
                  const Text(
                    'Perubahan informasi profil atau foto yang kamu buat belum disimpan dan akan hilang.',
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

  Future<void> _saveProfile() async {
    final profileVM = context.read<ProfileViewModel>();
    if (profileVM.isUpdating ||
        !_hasChanges ||
        !_isFormValid ||
        _usernameCheckStatus == UsernameCheckStatus.checking ||
        _usernameCheckStatus == UsernameCheckStatus.taken) {
      return;
    }

    final userId = int.tryParse(widget.user.id);
    if (userId == null) {
      setState(() {
        _generalError = 'ID akun tidak valid. Silakan masuk kembali.';
      });
      return;
    }

    FocusScope.of(context).unfocus();
    setState(() {
      _generalError = null;
      _serverUsernameError = null;
    });

    final name = _nameController.text.trim();
    final username = _usernameController.text.trim().toLowerCase();
    final bio = _bioController.text.trim();

    final updatedUser = await profileVM.updateProfile(
      userId: userId,
      name: name,
      username: username,
      bio: bio,
      avatarFilePath: _selectedAvatar?.path,
      removeAvatar: _removeAvatar,
    );

    if (!mounted) return;

    if (updatedUser != null) {
      context.read<LoginViewModel>().updateUser(updatedUser);
      context.read<PostViewModel>().syncAuthorProfile(
        userId: userId,
        username: updatedUser.username,
        name: updatedUser.name,
        avatarUrl: ApiConstants.getImageUrl(updatedUser.avatar),
      );
      context.read<PostViewModel>().fetchPosts(currentUserId: userId);

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Profil berhasil diperbarui.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      Navigator.of(context).pop(true);
    } else {
      final errorMsg = profileVM.errorMessage ?? 'Gagal memperbarui profil.';
      if (errorMsg.toLowerCase().contains('username')) {
        setState(() {
          _serverUsernameError = errorMsg;
        });
        _usernameFocusNode.requestFocus();
      } else {
        setState(() {
          _generalError = errorMsg;
        });
      }
    }
  }

  InputDecoration _fieldDecoration({
    required String hintText,
    String? errorText,
    String? helperText,
    String? prefixText,
    Widget? suffixIcon,
    bool forceErrorBorder = false,
  }) {
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(
        color: forceErrorBorder ? _error : _surfaceContainerHighest,
      ),
    );
    final focusedBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(
        color: forceErrorBorder ? _error : _primary,
        width: 1.5,
      ),
    );
    return InputDecoration(
      hintText: hintText,
      hintStyle: const TextStyle(color: _secondary, fontSize: 14),
      helperText: helperText,
      helperMaxLines: 2,
      helperStyle: const TextStyle(color: _secondary, fontSize: 12),
      errorText: errorText,
      errorMaxLines: 2,
      errorStyle: const TextStyle(color: _error, fontSize: 12),
      prefixText: prefixText,
      prefixStyle: const TextStyle(
        color: _secondary,
        fontSize: 15,
        fontWeight: FontWeight.w500,
      ),
      suffixIcon: suffixIcon,
      filled: true,
      fillColor: _surfaceContainerLow,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: border,
      enabledBorder: border,
      focusedBorder: focusedBorder,
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: _error),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: _error, width: 1.5),
      ),
    );
  }

  Widget _buildUsernameSuffixIcon(bool disableAnimations) {
    final Widget iconChild;
    switch (_usernameCheckStatus) {
      case UsernameCheckStatus.checking:
        iconChild = const Padding(
          key: ValueKey('username-checking'),
          padding: EdgeInsets.all(14),
          child: SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: _primary,
            ),
          ),
        );
        break;
      case UsernameCheckStatus.available:
        iconChild = const Icon(
          Icons.check_circle_outline,
          key: ValueKey('username-available'),
          color: _available,
          size: 20,
        );
        break;
      case UsernameCheckStatus.taken:
        iconChild = const Icon(
          Icons.cancel_outlined,
          key: ValueKey('username-taken'),
          color: _error,
          size: 20,
        );
        break;
      case UsernameCheckStatus.idle:
      case UsernameCheckStatus.error:
        iconChild = const SizedBox.shrink(key: ValueKey('username-idle'));
        break;
    }

    return AnimatedSwitcher(
      duration: disableAnimations
          ? Duration.zero
          : const Duration(milliseconds: 180),
      child: iconChild,
    );
  }

  Widget _buildUsernameStatusFeedback(bool disableAnimations) {
    final error = _usernameError;
    final String text;
    final Color color;
    final FontWeight fontWeight;
    final String keyValue;

    if (error != null) {
      text = error;
      color = _error;
      fontWeight = FontWeight.w500;
      keyValue = 'err:$error';
    } else if (_usernameCheckStatus == UsernameCheckStatus.checking) {
      text = 'Memeriksa ketersediaan...';
      color = _secondary;
      fontWeight = FontWeight.w400;
      keyValue = 'checking';
    } else if (_usernameCheckStatus == UsernameCheckStatus.available) {
      text = 'Username tersedia';
      color = _available;
      fontWeight = FontWeight.w600;
      keyValue = 'available';
    } else if (_usernameCheckStatus == UsernameCheckStatus.error) {
      text = 'Tidak dapat memeriksa saat ini; akan diverifikasi saat menyimpan.';
      color = _secondary;
      fontWeight = FontWeight.w400;
      keyValue = 'net-error';
    } else {
      text = '3–30 karakter: huruf kecil, angka, titik, atau garis bawah';
      color = _secondary;
      fontWeight = FontWeight.w400;
      keyValue = 'idle';
    }

    return Semantics(
      liveRegion: true,
      child: AnimatedSwitcher(
        duration: disableAnimations
            ? Duration.zero
            : const Duration(milliseconds: 180),
        child: Align(
          key: ValueKey(keyValue),
          alignment: Alignment.centerLeft,
          child: Text(
            text,
            style: TextStyle(
              color: color,
              fontSize: 12,
              fontWeight: fontWeight,
              height: 1.35,
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isUpdating = context.select<ProfileViewModel, bool>(
      (vm) => vm.isUpdating,
    );
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final canSubmit = _hasChanges &&
        _isFormValid &&
        _usernameCheckStatus != UsernameCheckStatus.checking &&
        _usernameCheckStatus != UsernameCheckStatus.taken &&
        !isUpdating;

    final nameLength = _nameController.text.trim().length;
    final bioLength = _bioController.text.trim().length;
    final Color bioCounterColor;
    if (bioLength > _maxBioLength) {
      bioCounterColor = _error;
    } else if (_maxBioLength - bioLength <= 20) {
      bioCounterColor = _warning;
    } else {
      bioCounterColor = _secondary;
    }

    return PopScope(
      canPop: !isUpdating && !_hasChanges,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop || isUpdating) return;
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
            label: 'Tutup halaman edit profil',
            child: IconButton(
              icon: const Icon(Icons.close_rounded),
              tooltip: 'Tutup',
              onPressed: isUpdating ? null : _handleAttemptClose,
            ),
          ),
          title: const Text(
            'Edit Profil',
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
                onPressed: canSubmit ? _saveProfile : null,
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
                child: isUpdating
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
            preferredSize: Size.fromHeight(isUpdating ? 3 : 1),
            child: isUpdating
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
          child: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _AvatarHeroSection(
                  displayName: _nameController.text.trim().isNotEmpty
                      ? _nameController.text.trim()
                      : widget.user.username,
                  selectedAvatar: _selectedAvatar,
                  initialAvatarUrl: _removeAvatar ? null : _initialAvatarUrl,
                  isRemoved: _removeAvatar,
                  isBusy: isUpdating || _isPickingAvatar,
                  disableAnimations: disableAnimations,
                  avatarError: _avatarError,
                  onTap: _showAvatarActionSheet,
                ),
                if (_generalError != null) ...[
                  const Gap(16),
                  _InlineErrorBanner(
                    message: _generalError!,
                    onDismiss: isUpdating
                        ? null
                        : () => setState(() => _generalError = null),
                  ),
                ],
                const Gap(24),
                const Text(
                  'Identitas Publik',
                  style: TextStyle(
                    color: _onSurfaceVariant,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.2,
                  ),
                ),
                const Gap(10),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: _surfaceContainerLowest,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: _surfaceContainerHighest),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _FieldLabelRow(
                        label: 'Nama Lengkap',
                        counterText: '$nameLength / $_maxNameLength',
                        counterColor: nameLength > _maxNameLength
                            ? _error
                            : _secondary,
                      ),
                      const Gap(8),
                      TextField(
                        controller: _nameController,
                        focusNode: _nameFocusNode,
                        enabled: !isUpdating,
                        textInputAction: TextInputAction.next,
                        textCapitalization: TextCapitalization.words,
                        onSubmitted: (_) => _usernameFocusNode.requestFocus(),
                        style: const TextStyle(color: _onSurface, fontSize: 15),
                        decoration: _fieldDecoration(
                          hintText: 'Masukkan nama lengkap',
                          errorText: _nameError,
                        ),
                      ),
                      const Gap(18),
                      const Text(
                        'Username',
                        style: TextStyle(
                          color: _onSurface,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const Gap(8),
                      TextField(
                        controller: _usernameController,
                        focusNode: _usernameFocusNode,
                        enabled: !isUpdating,
                        textInputAction: TextInputAction.next,
                        autocorrect: false,
                        enableSuggestions: false,
                        onSubmitted: (_) => _bioFocusNode.requestFocus(),
                        style: const TextStyle(color: _onSurface, fontSize: 15),
                        decoration: _fieldDecoration(
                          hintText: 'username',
                          prefixText: '@',
                          suffixIcon: _buildUsernameSuffixIcon(disableAnimations),
                          forceErrorBorder: _usernameError != null,
                        ),
                      ),
                      const Gap(6),
                      _buildUsernameStatusFeedback(disableAnimations),
                      const Gap(18),
                      _FieldLabelRow(
                        label: 'Bio',
                        counterText: '$bioLength / $_maxBioLength',
                        counterColor: bioCounterColor,
                      ),
                      const Gap(8),
                      TextField(
                        controller: _bioController,
                        focusNode: _bioFocusNode,
                        enabled: !isUpdating,
                        minLines: 3,
                        maxLines: 5,
                        textCapitalization: TextCapitalization.sentences,
                        keyboardType: TextInputType.multiline,
                        style: const TextStyle(
                          color: _onSurface,
                          fontSize: 15,
                          height: 1.45,
                        ),
                        decoration: _fieldDecoration(
                          hintText: 'Ceritakan sedikit tentang dirimu...',
                          errorText: _bioError,
                        ),
                      ),
                    ],
                  ),
                ),
                const Gap(24),
                const Text(
                  'Informasi Akun',
                  style: TextStyle(
                    color: _onSurfaceVariant,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.2,
                  ),
                ),
                const Gap(10),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 14,
                  ),
                  decoration: BoxDecoration(
                    color: _surfaceContainer,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: _surfaceContainerHighest),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.lock_outline,
                        size: 18,
                        color: _secondary,
                      ),
                      const Gap(12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Email',
                              style: TextStyle(
                                color: _secondary,
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            const Gap(2),
                            Text(
                              widget.user.email.isNotEmpty
                                  ? widget.user.email
                                  : '-',
                              style: const TextStyle(
                                color: _secondary,
                                fontSize: 14,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            const Gap(2),
                            const Text(
                              'Email tidak dapat diubah di halaman ini',
                              style: TextStyle(
                                color: _secondary,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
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

enum _AvatarAction { camera, gallery, revert, remove }

class _AvatarHeroSection extends StatelessWidget {
  final String displayName;
  final File? selectedAvatar;
  final String? initialAvatarUrl;
  final bool isRemoved;
  final bool isBusy;
  final bool disableAnimations;
  final String? avatarError;
  final VoidCallback onTap;

  const _AvatarHeroSection({
    required this.displayName,
    required this.selectedAvatar,
    required this.initialAvatarUrl,
    required this.isRemoved,
    required this.isBusy,
    required this.disableAnimations,
    required this.avatarError,
    required this.onTap,
  });

  String _initialLetter() {
    final trimmed = displayName.trim();
    if (trimmed.isEmpty) return 'Z';
    return trimmed[0].toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final initialsFallback = Container(
      key: const ValueKey('avatar-initials'),
      width: 104,
      height: 104,
      color: _EditProfileViewState._primaryFixed,
      alignment: Alignment.center,
      child: Text(
        _initialLetter(),
        style: const TextStyle(
          color: _EditProfileViewState._primary,
          fontSize: 34,
          fontWeight: FontWeight.w700,
        ),
      ),
    );

    final Widget avatarContent;
    if (selectedAvatar != null) {
      avatarContent = Image.file(
        selectedAvatar!,
        key: ValueKey('file:${selectedAvatar!.path}'),
        width: 104,
        height: 104,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => initialsFallback,
      );
    } else if (initialAvatarUrl != null) {
      avatarContent = Image.network(
        initialAvatarUrl!,
        key: ValueKey('net:$initialAvatarUrl'),
        width: 104,
        height: 104,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => initialsFallback,
      );
    } else {
      avatarContent = initialsFallback;
    }

    final String? statusText;
    final Color statusColor;
    final Color statusBg;
    if (selectedAvatar != null) {
      statusText = 'Foto baru';
      statusColor = _EditProfileViewState._primary;
      statusBg = _EditProfileViewState._primaryFixed;
    } else if (isRemoved) {
      statusText = 'Foto akan dihapus';
      statusColor = _EditProfileViewState._error;
      statusBg = _EditProfileViewState._errorContainer;
    } else {
      statusText = null;
      statusColor = _EditProfileViewState._secondary;
      statusBg = _EditProfileViewState._surfaceContainerLow;
    }

    return Column(
      children: [
        Semantics(
          button: true,
          label: 'Ubah foto profil',
          child: InkWell(
            onTap: isBusy ? null : onTap,
            customBorder: const CircleBorder(),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                ClipOval(
                  child: SizedBox(
                    width: 104,
                    height: 104,
                    child: AnimatedSwitcher(
                      duration: disableAnimations
                          ? Duration.zero
                          : const Duration(milliseconds: 200),
                      child: avatarContent,
                    ),
                  ),
                ),
                Positioned(
                  bottom: 0,
                  right: 0,
                  child: Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: _EditProfileViewState._primary,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: _EditProfileViewState._surface,
                        width: 2.5,
                      ),
                    ),
                    child: const Icon(
                      Icons.camera_alt_outlined,
                      size: 16,
                      color: _EditProfileViewState._onPrimary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (statusText != null) ...[
          const Gap(10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: statusBg,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              statusText,
              style: TextStyle(
                color: statusColor,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
        const Gap(4),
        TextButton(
          onPressed: isBusy ? null : onTap,
          style: TextButton.styleFrom(
            foregroundColor: _EditProfileViewState._primary,
            minimumSize: const Size(48, 48),
            padding: const EdgeInsets.symmetric(horizontal: 14),
          ),
          child: const Text(
            'Ubah Foto Profil',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        if (avatarError != null) ...[
          const Gap(4),
          Semantics(
            liveRegion: true,
            child: Text(
              avatarError!,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: _EditProfileViewState._error,
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _FieldLabelRow extends StatelessWidget {
  final String label;
  final String counterText;
  final Color counterColor;

  const _FieldLabelRow({
    required this.label,
    required this.counterText,
    required this.counterColor,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: const TextStyle(
            color: _EditProfileViewState._onSurface,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
        Text(
          counterText,
          style: TextStyle(
            color: counterColor,
            fontSize: 12,
            fontWeight: FontWeight.w500,
            fontFeatures: const [FontFeature.tabularFigures()],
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
          color: _EditProfileViewState._errorContainer,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            const Icon(
              Icons.error_outline_rounded,
              color: _EditProfileViewState._error,
              size: 20,
            ),
            const Gap(10),
            Expanded(
              child: Text(
                message,
                style: const TextStyle(
                  color: _EditProfileViewState._error,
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
                color: _EditProfileViewState._error,
              ),
              tooltip: 'Tutup pesan',
            ),
          ],
        ),
      ),
    );
  }
}
