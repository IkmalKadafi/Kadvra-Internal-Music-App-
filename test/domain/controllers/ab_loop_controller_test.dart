import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:kadvra/domain/controllers/ab_loop_controller.dart';

void main() {
  group('AbLoopController', () {
    test('seeks back to point A when playback reaches point B', () async {
      final positionController = StreamController<Duration>.broadcast();
      final seeks = <Duration>[];

      final loop = AbLoopController(
        positionStream: positionController.stream,
        onSeek: (target) async => seeks.add(target),
      );

      loop.setA(const Duration(seconds: 30));
      expect(loop.isActive, isFalse);

      loop.setB(const Duration(seconds: 45));
      expect(loop.isActive, isTrue);

      positionController.add(const Duration(seconds: 40));
      await Future<void>.delayed(Duration.zero);
      expect(seeks, isEmpty);

      positionController.add(const Duration(seconds: 45));
      await Future<void>.delayed(Duration.zero);
      expect(seeks, [const Duration(seconds: 30)]);

      // Duplicate tick still at/past B before seek settles does not spam seeks.
      positionController.add(const Duration(seconds: 46));
      await Future<void>.delayed(Duration.zero);
      expect(seeks, [const Duration(seconds: 30)]);

      // Once position returns inside range, next crossing triggers seek again.
      positionController.add(const Duration(seconds: 31));
      await Future<void>.delayed(Duration.zero);
      positionController.add(const Duration(milliseconds: 45100));
      await Future<void>.delayed(Duration.zero);
      expect(seeks, [const Duration(seconds: 30), const Duration(seconds: 30)]);

      loop.clearLoop();
      expect(loop.pointA, isNull);
      expect(loop.pointB, isNull);
      expect(loop.isActive, isFalse);

      await loop.dispose();
      await positionController.close();
    });

    test('rejects point B that is not strictly after point A', () async {
      final positionController = StreamController<Duration>.broadcast();
      final loop = AbLoopController(
        positionStream: positionController.stream,
        onSeek: (_) async {},
      );

      loop.setA(const Duration(seconds: 40));
      expect(loop.setB(const Duration(seconds: 40)), isFalse);
      expect(loop.setB(const Duration(seconds: 30)), isFalse);
      expect(loop.isActive, isFalse);

      await loop.dispose();
      await positionController.close();
    });
  });
}
