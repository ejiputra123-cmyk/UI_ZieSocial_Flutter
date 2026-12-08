import 'package:flutter_test/flutter_test.dart';
import 'package:ziesocial/core/constants.dart';
import 'package:ziesocial/model/chat_model.dart';

void main() {
  group('ChatMessageModel.fromJson', () {
    test('parses text-only message without image', () {
      final msg = ChatMessageModel.fromJson({
        'id': 1,
        'sender_id': 10,
        'receiver_id': 20,
        'text': 'Halo apa kabar?',
        'image': null,
        'is_read': 0,
        'create_date': '2026-12-08 11:05:00',
      });

      expect(msg.id, 1);
      expect(msg.senderId, 10);
      expect(msg.receiverId, 20);
      expect(msg.text, 'Halo apa kabar?');
      expect(msg.imageUrl, isNull);
      expect(msg.hasImage, isFalse);
      expect(msg.isRead, isFalse);
      expect(msg.formattedTime, '11:05');
    });

    test('parses image-only message and resolves relative image URL', () {
      final msg = ChatMessageModel.fromJson({
        'id': '2',
        'sender_id': '10',
        'receiver_id': '20',
        'text': '',
        'image': 'uploads/messages/msg_123.jpg',
        'is_read': true,
        'create_date': '2026-12-08 11:10:00',
      });

      expect(msg.id, 2);
      expect(msg.text, isEmpty);
      expect(msg.hasImage, isTrue);
      expect(
        msg.imageUrl,
        '${ApiConstants.baseUrl}/uploads/messages/msg_123.jpg',
      );
      expect(msg.isRead, isTrue);
    });

    test('parses image + caption message with absolute URL preserved', () {
      const absoluteUrl = 'https://example.com/photo.webp';
      final msg = ChatMessageModel.fromJson({
        'id': 3,
        'sender_id': 20,
        'receiver_id': 10,
        'text': 'Sunset hari ini!',
        'image': absoluteUrl,
        'is_read': 1,
        'create_date': '2026-12-08 17:45:00',
      });

      expect(msg.hasImage, isTrue);
      expect(msg.imageUrl, absoluteUrl);
      expect(msg.text, 'Sunset hari ini!');
      expect(msg.isRead, isTrue);
      expect(msg.formattedTime, '17:45');
    });

    test('treats empty whitespace image string as no image', () {
      final msg = ChatMessageModel.fromJson({
        'id': 4,
        'sender_id': 10,
        'receiver_id': 20,
        'text': 'Cek',
        'image': '   ',
        'is_read': false,
        'create_date': '2026-12-08 12:00:00',
      });

      expect(msg.hasImage, isFalse);
      expect(msg.imageUrl, isNull);
    });
  });
}
