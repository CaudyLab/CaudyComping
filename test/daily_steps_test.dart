import 'package:caudy_comping/models/daily_steps.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('DailySteps', () {
    test('calcule la progression et l objectif atteint', () {
      final record = DailySteps(
        day: '2026-12-08',
        steps: 4500,
        goal: 6000,
        updatedAt: DateTime(2026, 12, 8, 12),
      );

      expect(record.progress, closeTo(0.75, 0.001));
      expect(record.goalReached, isFalse);
      expect(record.toMap()['day'], '2026-12-08');
    });

    test('objectif atteint quand le seuil est depasse', () {
      final record = DailySteps(
        day: '2026-12-08',
        steps: 7000,
        goal: 6000,
        updatedAt: DateTime(2026, 12, 8, 18),
      );

      expect(record.goalReached, isTrue);
      expect(record.progress, 1.0);
    });

    test('lecture depuis la base', () {
      final record = DailySteps.fromMap({
        'day': '2026-12-08',
        'steps': 1234,
        'goal': 5000,
        'updatedAt': DateTime(2026, 12, 8).millisecondsSinceEpoch,
      });

      expect(record.steps, 1234);
      expect(record.goal, 5000);
    });
  });
}
