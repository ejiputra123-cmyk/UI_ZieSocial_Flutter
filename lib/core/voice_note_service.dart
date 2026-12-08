import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

/// Format total detik menjadi `m:ss` (mis. `0:05`, `1:12`).
String formatAudioDuration(int totalSeconds) {
  final safeSeconds = totalSeconds < 0 ? 0 : totalSeconds;
  final minutes = safeSeconds ~/ 60;
  final seconds = safeSeconds % 60;
  return '$minutes:${seconds.toString().padLeft(2, '0')}';
}

String formatAudioDurationFromDuration(Duration duration) {
  return formatAudioDuration(duration.inSeconds);
}

/// Memetakan nilai amplitudo dBFS (`-55.0..0.0`) menjadi skala visual `0.08..1.0`.
double normalizeAmplitudeDb(double dbfs) {
  const double minDb = -55.0;
  const double maxDb = 0.0;
  final clamped = dbfs.clamp(minDb, maxDb);
  final normalized = (clamped - minDb) / (maxDb - minDb);
  return 0.08 + (normalized * 0.92);
}

/// Mengoordinasikan pemutaran voice note agar hanya satu pesan suara yang aktif pada satu waktu.
class VoiceNotePlaybackCoordinator {
  VoiceNotePlaybackCoordinator._();

  static final VoiceNotePlaybackCoordinator instance =
      VoiceNotePlaybackCoordinator._();

  String? _activeKey;
  VoidCallback? _onStopActive;

  String? get activeKey => _activeKey;

  void requestPlayback(String key, VoidCallback onPauseOrStop) {
    if (_activeKey != null && _activeKey != key) {
      _onStopActive?.call();
    }
    _activeKey = key;
    _onStopActive = onPauseOrStop;
  }

  void release(String key) {
    if (_activeKey == key) {
      _activeKey = null;
      _onStopActive = null;
    }
  }

  void stopAll() {
    _onStopActive?.call();
    _activeKey = null;
    _onStopActive = null;
  }
}

/// Layanan perekaman audio AAC/M4A yang menyimpan sementara ke direktori temporary OS.
class VoiceNoteRecorderService {
  final AudioRecorder _recorder = AudioRecorder();
  String? _currentFilePath;

  Future<bool> hasPermission() async {
    return _recorder.hasPermission();
  }

  Future<String> startRecording() async {
    final tempDir = await getTemporaryDirectory();
    final filePath = p.join(
      tempDir.path,
      'vn_${DateTime.now().millisecondsSinceEpoch}.m4a',
    );
    _currentFilePath = filePath;

    await _recorder.start(
      const RecordConfig(
        encoder: AudioEncoder.aacLc,
        bitRate: 80000,
        sampleRate: 44100,
      ),
      path: filePath,
    );

    return filePath;
  }

  Stream<double> get amplitudeStream => _recorder
      .onAmplitudeChanged(const Duration(milliseconds: 120))
      .map((amp) => normalizeAmplitudeDb(amp.current));

  Future<String?> stopRecording() async {
    final path = await _recorder.stop();
    final resolved = path ?? _currentFilePath;
    _currentFilePath = null;
    return resolved;
  }

  Future<void> cancelRecording() async {
    final pathToDelete = _currentFilePath;
    _currentFilePath = null;
    try {
      await _recorder.cancel();
    } catch (_) {}
    await deleteTempFile(pathToDelete);
  }

  Future<void> deleteTempFile(String? filePath) async {
    if (filePath == null || filePath.trim().isEmpty) return;
    try {
      final file = File(filePath);
      if (await file.exists()) {
        await file.delete();
      }
    } catch (_) {}
  }

  Future<void> dispose() async {
    await cancelRecording();
    await _recorder.dispose();
  }
}
