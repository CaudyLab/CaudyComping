import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:pedometer/pedometer.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/database.dart';
import '../models/daily_steps.dart';

/// Suit le nombre de pas du jour, l'objectif et l'historique.
class StepsProvider extends ChangeNotifier {
  StepsProvider(this._db);

  final AppDatabase _db;

  static const String prefGoal = 'steps_goal';
  static const String prefBaselineDay = 'steps_baseline_day';
  static const String prefBaselineCount = 'steps_baseline_count';
  static const String prefNotifiedDay = 'steps_goal_notified_day';
  static const int defaultGoal = 6000;

  int _todaySteps = 0;
  int _goal = defaultGoal;
  bool _loading = true;
  bool _available = true;
  bool _permissionDenied = false;
  bool _isWalking = false;
  bool _goalJustReached = false;
  String _status = 'unknown'; // walking | stopped | unknown
  List<DailySteps> _history = const [];
  StreamSubscription<StepCount>? _stepSub;
  StreamSubscription<PedestrianStatus>? _statusSub;

  int get todaySteps => _todaySteps;
  int get goal => _goal;
  bool get loading => _loading;
  bool get available => _available;
  bool get permissionDenied => _permissionDenied;
  bool get isWalking => _isWalking;
  bool get goalJustReached => _goalJustReached;
  String get status => _status;
  List<DailySteps> get history => _history;

  double get progress => _goal <= 0 ? 0 : (_todaySteps / _goal).clamp(0.0, 1.0);
  bool get goalReached => _goal > 0 && _todaySteps >= _goal;
  int get remaining => _goal > _todaySteps ? _goal - _todaySteps : 0;

  String get todayKey {
    final now = DateTime.now();
    return '${now.year.toString().padLeft(4, '0')}-'
        '${now.month.toString().padLeft(2, '0')}-'
        '${now.day.toString().padLeft(2, '0')}';
  }

  Future<void> load() async {
    _loading = true;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    _goal = prefs.getInt(prefGoal) ?? defaultGoal;
    final saved = await _db.getDailySteps(todayKey);
    if (saved != null) {
      _todaySteps = saved.steps;
      if (saved.goal > 0) _goal = saved.goal;
    } else {
      _todaySteps = 0;
    }
    _history = await _db.getRecentDailySteps(limit: 14);
    _loading = false;
    notifyListeners();
    await _startListening();
  }

  Future<void> setGoal(int value) async {
    _goal = value.clamp(100, 200000);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(prefGoal, _goal);
    await _persistToday();
    notifyListeners();
  }

  void clearGoalJustReached() {
    if (!_goalJustReached) return;
    _goalJustReached = false;
    notifyListeners();
  }

  Future<void> requestAccess() async {
    if (kIsWeb || !(Platform.isAndroid || Platform.isIOS)) return;
    if (Platform.isAndroid) {
      final status = await Permission.activityRecognition.request();
      if (!status.isGranted) {
        if (status.isPermanentlyDenied) {
          await openAppSettings();
        }
        _permissionDenied = !status.isGranted;
        _available = status.isGranted;
        notifyListeners();
        return;
      }
    }
    _permissionDenied = false;
    _available = true;
    notifyListeners();
    await _stepSub?.cancel();
    await _statusSub?.cancel();
    await _startListening();
  }

  Future<void> _startListening() async {
    if (kIsWeb || !(Platform.isAndroid || Platform.isIOS)) {
      _available = false;
      notifyListeners();
      return;
    }

    final granted = await _ensurePermission();
    if (!granted) {
      _permissionDenied = true;
      _available = false;
      notifyListeners();
      return;
    }

    try {
      _statusSub = Pedometer.pedestrianStatusStream.listen(
        _onStatus,
        onError: _onStatusError,
      );
      _stepSub = Pedometer.stepCountStream.listen(
        _onStepCount,
        onError: _onStepError,
      );
    } catch (_) {
      _available = false;
      notifyListeners();
    }
  }

  Future<bool> _ensurePermission() async {
    if (Platform.isAndroid) {
      var status = await Permission.activityRecognition.status;
      if (status.isGranted) return true;
      status = await Permission.activityRecognition.request();
      return status.isGranted;
    }
    if (Platform.isIOS) {
      // Sur iOS, le premier accès au podomètre déclenche la demande système.
      return true;
    }
    return false;
  }

  void _onStatus(PedestrianStatus event) {
    _status = event.status;
    _isWalking = event.status == 'walking';
    notifyListeners();
  }

  void _onStatusError(Object error) {
    _status = 'unknown';
    _isWalking = false;
    notifyListeners();
  }

  Future<void> _onStepCount(StepCount event) async {
    final prefs = await SharedPreferences.getInstance();
    final today = todayKey;
    final baselineDay = prefs.getString(prefBaselineDay);
    var baseline = prefs.getInt(prefBaselineCount);

    if (baselineDay != today || baseline == null) {
      // Nouveau jour : on repart de la valeur courante du capteur.
      baseline = event.steps;
      await prefs.setString(prefBaselineDay, today);
      await prefs.setInt(prefBaselineCount, baseline);
    } else if (event.steps < baseline) {
      // Le compteur a été réinitialisé (redémarrage du téléphone).
      baseline = 0;
      await prefs.setString(prefBaselineDay, today);
      await prefs.setInt(prefBaselineCount, baseline);
    }

    final computed = event.steps - baseline;
    _todaySteps = computed < 0 ? 0 : computed;

    final wasReached = await _wasNotifiedToday(prefs, today);
    if (!wasReached && goalReached) {
      _goalJustReached = true;
      await prefs.setString(prefNotifiedDay, today);
    }

    await _persistToday();
    _history = await _db.getRecentDailySteps(limit: 14);
    _available = true;
    _permissionDenied = false;
    notifyListeners();
  }

  Future<bool> _wasNotifiedToday(SharedPreferences prefs, String today) async {
    return prefs.getString(prefNotifiedDay) == today;
  }

  void _onStepError(Object error) {
    _available = false;
    notifyListeners();
  }

  Future<void> _persistToday() async {
    await _db.upsertDailySteps(
      DailySteps(
        day: todayKey,
        steps: _todaySteps,
        goal: _goal,
        updatedAt: DateTime.now(),
      ),
    );
  }

  /// Recalcule le jour courant (au retour de l'app après minuit).
  Future<void> refreshDay() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = await _db.getDailySteps(todayKey);
    _todaySteps = saved?.steps ?? 0;
    _goal = prefs.getInt(prefGoal) ?? _goal;
    _history = await _db.getRecentDailySteps(limit: 14);
    notifyListeners();
  }

  @override
  void dispose() {
    _stepSub?.cancel();
    _statusSub?.cancel();
    super.dispose();
  }
}
