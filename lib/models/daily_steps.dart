/// Nombre de pas enregistré pour une journée.
class DailySteps {
  const DailySteps({
    required this.day,
    required this.steps,
    required this.goal,
    required this.updatedAt,
  });

  /// Jour au format yyyy-MM-dd (heure locale).
  final String day;
  final int steps;
  final int goal;
  final DateTime updatedAt;

  double get progress => goal <= 0 ? 0 : (steps / goal).clamp(0.0, 1.0);
  bool get goalReached => goal > 0 && steps >= goal;

  Map<String, Object?> toMap() => {
        'day': day,
        'steps': steps,
        'goal': goal,
        'updatedAt': updatedAt.millisecondsSinceEpoch,
      };

  factory DailySteps.fromMap(Map<String, Object?> map) => DailySteps(
        day: map['day'] as String,
        steps: (map['steps'] as num?)?.toInt() ?? 0,
        goal: (map['goal'] as num?)?.toInt() ?? 0,
        updatedAt: DateTime.fromMillisecondsSinceEpoch(
          (map['updatedAt'] as num?)?.toInt() ?? 0,
        ),
      );
}
