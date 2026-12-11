import 'package:flutter_test/flutter_test.dart';
import 'package:ziesocial/core/constants.dart';

void main() {
  const defaultUrl = 'https://giver-suds-identity.ngrok-free.dev/ziesocial';
  const definedUrl = String.fromEnvironment('API_BASE_URL');

  group('ApiConstants.normalizeBaseUrl', () {
    test('returns normal URL without trailing slash unchanged', () {
      expect(
        ApiConstants.normalizeBaseUrl('https://api.example.com/ziesocial'),
        'https://api.example.com/ziesocial',
      );
    });

    test('trims spaces and removes single or multiple trailing slashes', () {
      expect(
        ApiConstants.normalizeBaseUrl('http://10.0.2.2/ziesocial/'),
        'http://10.0.2.2/ziesocial',
      );
      expect(
        ApiConstants.normalizeBaseUrl('  http://10.0.2.2/ziesocial///  '),
        'http://10.0.2.2/ziesocial',
      );
    });

    test('falls back to default URL for empty or slash-only inputs', () {
      expect(ApiConstants.normalizeBaseUrl(''), defaultUrl);
      expect(ApiConstants.normalizeBaseUrl('   '), defaultUrl);
      expect(ApiConstants.normalizeBaseUrl('///'), defaultUrl);
    });
  });

  group('ApiConstants.getMediaUrl', () {
    test('returns null for null, empty, whitespace, or slash-only paths', () {
      expect(ApiConstants.getMediaUrl(null), isNull);
      expect(ApiConstants.getMediaUrl(''), isNull);
      expect(ApiConstants.getMediaUrl('   '), isNull);
      expect(ApiConstants.getMediaUrl('///'), isNull);
    });

    test('returns full http/https URLs unchanged', () {
      expect(
        ApiConstants.getMediaUrl('http://cdn.example.com/a.jpg'),
        'http://cdn.example.com/a.jpg',
      );
      expect(
        ApiConstants.getMediaUrl('  https://cdn.example.com/b.jpg  '),
        'https://cdn.example.com/b.jpg',
      );
    });

    test('joins relative paths cleanly without double slashes', () {
      expect(
        ApiConstants.getMediaUrl('uploads/posts/a.jpg'),
        '${ApiConstants.baseUrl}/uploads/posts/a.jpg',
      );
      expect(
        ApiConstants.getMediaUrl('/uploads/posts/a.jpg'),
        '${ApiConstants.baseUrl}/uploads/posts/a.jpg',
      );
      expect(
        ApiConstants.getMediaUrl('///uploads/posts/a.jpg'),
        '${ApiConstants.baseUrl}/uploads/posts/a.jpg',
      );
    });
  });

  group('ApiConstants.baseUrl & --dart-define', () {
    test('resolves compile-time API_BASE_URL cleanly', () {
      final expected = definedUrl.isEmpty
          ? defaultUrl
          : ApiConstants.normalizeBaseUrl(definedUrl);

      expect(ApiConstants.baseUrl, expected);
      expect(ApiConstants.baseUrl.endsWith('/'), isFalse);
      expect(ApiConstants.apiBaseUrl, '${ApiConstants.baseUrl}/api');
    });
  });
}
