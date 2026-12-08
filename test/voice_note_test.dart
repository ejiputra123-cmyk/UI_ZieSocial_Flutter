import 'package:flutter_test/flutter_test.dart';
import 'package:ziesocial/core/constants.dart';
import 'package:ziesocial/core/voice_note_service.dart';
import 'package:ziesocial/model/chat_model.dart';

void main() {
  group('ChatMessageModel voice note parsing', () {
    test('parses text-only message without audio', () {
      final msg = ChatMessageModel.fromJson({
        'id': 1,
        'sender_id': 10,
        'receiver_id': 20,
        'text': 'Halo dunia',
        'audio': null,
        'audio_duration': null,
        'is_read': 0,
        'create_date': '2026-12-08 14:00:00',
      });

      expect(msg.hasAudio, isFalse);
      expect(msg.audioUrl, isNull);
      expect(msg.audioDuration, isNull);
    });

    test('parses voice note message with integer duration and relative path', () {
      final msg = ChatMessageModel.fromJson({
        'id': 2,
        'sender_id': 10,
        'receiver_id': 20,
        'text': '',
        'audio': 'uploads/voice_notes/vn_001.m4a',
        'audio_duration': 14,
        'is_read': true,
        'create_date': '2026-12-08 14:05:00',
      });

      expect(msg.hasAudio, isTrue);
      expect(
        msg.audioUrl,
        '${ApiConstants.baseUrl}/uploads/voice_notes/vn_001.m4a',
      );
      expect(msg.audioDuration, 14);
      expect(msg.text, isEmpty);
    });

    test('parses voice note with string duration and absolute URL', () {
      const absoluteAudio = 'https://cdn.example.com/audio/sample.m4a';
      final msg = ChatMessageModel.fromJson({
        'id': 3,
        'sender_id': 20,
        'receiver_id': 10,
        'text': 'Catatan tambahan',
        'audio': absoluteAudio,
        'audio_duration': '75',
        'is_read': 1,
        'create_date': '2026-12-08 14:10:00',
      });

      expect(msg.hasAudio, isTrue);
      expect(msg.audioUrl, absoluteAudio);
      expect(msg.audioDuration, 75);
      expect(msg.text, 'Catatan tambahan');
    });

    test('treats blank whitespace audio string as no audio', () {
      final msg = ChatMessageModel.fromJson({
        'id': 4,
        'sender_id': 10,
        'receiver_id': 20,
        'text': 'Tes',
        'audio': '   ',
        'audio_duration': 0,
        'is_read': false,
        'create_date': '2026-12-08 14:15:00',
      });

      expect(msg.hasAudio, isFalse);
      expect(msg.audioUrl, isNull);
    });
  });

  group('Audio formatting & amplitude helpers', () {
    test('formatAudioDuration formats seconds into m:ss safely', () {
      expect(formatAudioDuration(0), '0:00');
      expect(formatAudioDuration(5), '0:05');
      expect(formatAudioDuration(65), '1:05');
      expect(formatAudioDuration(-3), '0:00');
    });

    test('normalizeAmplitudeDb clamps dBFS into 0.08..1.0', () {
      expect(normalizeAmplitudeDb(-80), closeTo(0.08, 0.0001));
      expect(normalizeAmplitudeDb(-55), closeTo(0.08, 0.0001));
      expect(normalizeAmplitudeDb(-27.5), closeTo(0.54, 0.0001));
      expect(normalizeAmplitudeDb(0), closeTo(1.0, 0.0001));
      expect(normalizeAmplitudeDb(10), closeTo(1.0, 0.0001));
    });
  });

  group('VoiceNotePlaybackCoordinator', () {
    tearDown(() => VoiceNotePlaybackCoordinator.instance.stopAll());

    test('stops previous active playback when a different key starts', () {
      var stoppedA = false;
      var stoppedB = false;

      VoiceNotePlaybackCoordinator.instance.requestPlayback('vn_1', () {
        stoppedA = true;
      });
      expect(VoiceNotePlaybackCoordinator.instance.activeKey, 'vn_1');
      expect(stoppedA, isFalse);

      VoiceNotePlaybackCoordinator.instance.requestPlayback('vn_2', () {
        stoppedB = true;
      });
      expect(stoppedA, isTrue);
      expect(stoppedB, isFalse);
      expect(VoiceNotePlaybackCoordinator.instance.activeKey, 'vn_2');

      VoiceNotePlaybackCoordinator.instance.release('vn_2');
      expect(VoiceNotePlaybackCoordinator.instance.activeKey, isNull);
    });
  });
}
