import 'dart:io';

import 'package:flutter/material.dart';
import 'package:gap/gap.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:video_player/video_player.dart';
import 'package:ziesocial/core/app_colors.dart';
import 'package:ziesocial/viewmodel/create_reel_viewmodel.dart';
import 'package:ziesocial/viewmodel/reel_viewmodel.dart';

class CreateReelView extends StatefulWidget {
  const CreateReelView({super.key});

  @override
  State<CreateReelView> createState() => _CreateReelViewState();
}

class _CreateReelViewState extends State<CreateReelView> {
  final ImagePicker _picker = ImagePicker();
  final TextEditingController _captionController = TextEditingController();

  File? _videoFile;
  int? _durationSeconds;
  VideoPlayerController? _previewController;
  String? _validationError;

  @override
  void dispose() {
    _captionController.dispose();
    _previewController?.dispose();
    super.dispose();
  }

  Future<void> _pickVideo(ImageSource source) async {
    final picked = await _picker.pickVideo(
      source: source,
      maxDuration: const Duration(seconds: CreateReelViewModel.maxDurationSeconds),
    );
    if (picked == null || !mounted) return;

    final file = File(picked.path);
    final fileSize = file.lengthSync();
    final basicError = CreateReelViewModel.validateVideo(
      filePath: picked.path,
      fileSizeBytes: fileSize,
    );
    if (basicError != null) {
      setState(() {
        _validationError = basicError;
      });
      return;
    }

    final controller = VideoPlayerController.file(file);
    try {
      await controller.initialize();
      final durationSec = controller.value.duration.inSeconds;
      final durationError = CreateReelViewModel.validateVideo(
        filePath: picked.path,
        fileSizeBytes: fileSize,
        durationSeconds: durationSec,
      );
      if (durationError != null) {
        await controller.dispose();
        if (!mounted) return;
        setState(() {
          _validationError = durationError;
        });
        return;
      }

      await controller.setLooping(true);
      await controller.play();

      final oldController = _previewController;
      setState(() {
        _videoFile = file;
        _durationSeconds = durationSec > 0 ? durationSec : 1;
        _previewController = controller;
        _validationError = null;
      });
      await oldController?.dispose();
    } catch (_) {
      await controller.dispose();
      if (!mounted) return;
      setState(() {
        _validationError = 'Video tidak dapat diputar. Pilih file MP4/MOV lain.';
      });
    }
  }

  Future<void> _uploadReel() async {
    if (_videoFile == null) return;

    await _previewController?.pause();
    if (!mounted) return;
    final createVM = context.read<CreateReelViewModel>();
    final reelVM = context.read<ReelViewModel>();

    final created = await createVM.uploadReel(
      videoPath: _videoFile!.path,
      caption: _captionController.text,
      durationSeconds: _durationSeconds,
    );

    if (!mounted) return;
    if (created != null) {
      reelVM.prependReel(created);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Reel berhasil diunggah!')),
      );
      Navigator.pop(context, true);
    } else if (createVM.errorMessage != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(createVM.errorMessage!)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final createVM = context.watch<CreateReelViewModel>();

    return Scaffold(
      backgroundColor: const Color(0xFF0E0E10),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0E0E10),
        foregroundColor: Colors.white,
        elevation: 0,
        title: const Text(
          'Buat Reel',
          style: TextStyle(fontWeight: FontWeight.w600, fontSize: 18),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: TextButton(
              onPressed: _videoFile != null && !createVM.isUploading
                  ? _uploadReel
                  : null,
              child: createVM.isUploading
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppColors.primaryContainer,
                      ),
                    )
                  : Text(
                      'Bagikan',
                      style: TextStyle(
                        color: _videoFile != null
                            ? AppColors.primaryContainer
                            : Colors.white38,
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                      ),
                    ),
            ),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_validationError != null) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0x33EF4444),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.redAccent),
                ),
                child: Text(
                  _validationError!,
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                ),
              ),
              const Gap(14),
            ],
            AspectRatio(
              aspectRatio: 9 / 14,
              child: Container(
                decoration: BoxDecoration(
                  color: const Color(0xFF1A1A1F),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Colors.white12),
                ),
                clipBehavior: Clip.antiAlias,
                child: _previewController != null &&
                        _previewController!.value.isInitialized
                    ? GestureDetector(
                        onTap: () {
                          if (_previewController!.value.isPlaying) {
                            _previewController!.pause();
                          } else {
                            _previewController!.play();
                          }
                          setState(() {});
                        },
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            FittedBox(
                              fit: BoxFit.cover,
                              child: SizedBox(
                                width: _previewController!.value.size.width,
                                height: _previewController!.value.size.height,
                                child: VideoPlayer(_previewController!),
                              ),
                            ),
                            if (!_previewController!.value.isPlaying)
                              const Center(
                                child: CircleAvatar(
                                  radius: 28,
                                  backgroundColor: Colors.black54,
                                  child: Icon(
                                    Icons.play_arrow_rounded,
                                    color: Colors.white,
                                    size: 36,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      )
                    : Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: const [
                          Icon(
                            Icons.movie_creation_outlined,
                            color: Colors.white38,
                            size: 52,
                          ),
                          Gap(10),
                          Text(
                            'Pilih video MP4/MOV (maks 60 dtk, 50MB)',
                            style: TextStyle(color: Colors.white60, fontSize: 13),
                          ),
                        ],
                      ),
              ),
            ),
            const Gap(14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: createVM.isUploading
                        ? null
                        : () => _pickVideo(ImageSource.gallery),
                    icon: const Icon(Icons.photo_library_outlined),
                    label: const Text('Galeri'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: const BorderSide(color: Colors.white24),
                      minimumSize: const Size.fromHeight(46),
                    ),
                  ),
                ),
                const Gap(12),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: createVM.isUploading
                        ? null
                        : () => _pickVideo(ImageSource.camera),
                    icon: const Icon(Icons.videocam_outlined),
                    label: const Text('Kamera'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: const BorderSide(color: Colors.white24),
                      minimumSize: const Size.fromHeight(46),
                    ),
                  ),
                ),
              ],
            ),
            const Gap(16),
            TextField(
              controller: _captionController,
              maxLines: 3,
              style: const TextStyle(color: Colors.white, fontSize: 14),
              decoration: InputDecoration(
                hintText: 'Tulis caption untuk Reel ini...',
                hintStyle: const TextStyle(color: Colors.white54),
                filled: true,
                fillColor: const Color(0xFF1A1A1F),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: Colors.white12),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: Colors.white12),
                ),
              ),
            ),
            if (createVM.isUploading) ...[
              const Gap(16),
              const LinearProgressIndicator(color: AppColors.primaryContainer),
              const Gap(8),
              const Text(
                'Mengunggah video Reel...',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white70, fontSize: 13),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
