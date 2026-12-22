import 'package:flutter_test/flutter_test.dart';
import 'package:web2dock/features/updates/data/update_service.dart';

void main() {
  group('UpdateService.isNewerVersion', () {
    test('detects newer patch, minor, and major releases', () {
      expect(UpdateService.isNewerVersion('2.0.1', '2.0.0'), isTrue);
      expect(UpdateService.isNewerVersion('v2.1.0', '2.0.0'), isTrue);
      expect(UpdateService.isNewerVersion('3.0.0', '2.9.9'), isTrue);
      expect(UpdateService.isNewerVersion('v2.1.0-beta', '2.0.0'), isTrue);
    });

    test('returns false for equal or older versions', () {
      expect(UpdateService.isNewerVersion('2.0.0', '2.0.0'), isFalse);
      expect(UpdateService.isNewerVersion('v2.0.0+6', '2.0.0'), isFalse);
      expect(UpdateService.isNewerVersion('1.9.9', '2.0.0'), isFalse);
      expect(UpdateService.isNewerVersion('2.0.0', '2.0.1'), isFalse);
    });
  });
}
