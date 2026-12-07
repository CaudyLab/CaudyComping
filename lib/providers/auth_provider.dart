import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

import '../data/database.dart';

/// Profil local : aucune inscription en ligne, tout reste sur l'appareil.
class LocalProfile {
  final String name;
  final String email;
  final DateTime createdAt;

  const LocalProfile({
    required this.name,
    required this.email,
    required this.createdAt,
  });

  String get initials {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((part) => part.isNotEmpty)
        .toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return (parts.first[0] + parts.last[0]).toUpperCase();
  }
}

/// Gère le profil et le déverrouillage local de l'application.
///
/// Le mot de passe n'est jamais stocké en clair : seul un condensat SHA-256
/// salé est conservé dans la base SQLite de l'appareil.
class AuthProvider extends ChangeNotifier {
  AuthProvider(this._db);

  final AppDatabase _db;

  LocalProfile? _profile;
  bool _loading = true;
  String? _error;

  LocalProfile? get profile => _profile;
  bool get loading => _loading;
  String? get error => _error;
  bool get hasProfile => _profile != null;

  Future<void> load() async {
    _loading = true;
    notifyListeners();
    try {
      final row = await _db.getProfileRow();
      _profile = row == null
          ? null
          : LocalProfile(
              name: row['name'] as String,
              email: row['email'] as String,
              createdAt: DateTime.fromMillisecondsSinceEpoch(
                row['createdAt'] as int,
              ),
            );
      _error = null;
    } catch (_) {
      _error = 'Impossible de lire le profil local.';
    }
    _loading = false;
    notifyListeners();
  }

  /// Crée le profil local. Retourne false en cas d'erreur.
  Future<bool> createProfile({
    required String name,
    required String email,
    required String password,
  }) async {
    _error = null;
    final salt = _newSalt();
    try {
      await _db.saveProfileRow({
        'id': 1,
        'name': name.trim(),
        'email': email.trim().toLowerCase(),
        'salt': salt,
        'passwordHash': _hash(password, salt),
        'createdAt': DateTime.now().millisecondsSinceEpoch,
      });
      await load();
      return _profile != null;
    } catch (e) {
      _error = 'Création du profil impossible : $e';
      notifyListeners();
      return false;
    }
  }

  Future<bool> signIn({
    required String email,
    required String password,
  }) async {
    _error = null;
    try {
      final row = await _db.getProfileRow();
      if (row == null) {
        _error = 'Aucun profil sur cet appareil.';
        notifyListeners();
        return false;
      }
      final emailOk =
          (row['email'] as String) == email.trim().toLowerCase();
      final passwordOk =
          (row['passwordHash'] as String) == _hash(password, row['salt'] as String);
      if (!emailOk || !passwordOk) {
        _error = 'Email ou mot de passe incorrect.';
        notifyListeners();
        return false;
      }
      _profile = LocalProfile(
        name: row['name'] as String,
        email: row['email'] as String,
        createdAt:
            DateTime.fromMillisecondsSinceEpoch(row['createdAt'] as int),
      );
      notifyListeners();
      return true;
    } catch (e) {
      _error = 'Connexion impossible : $e';
      notifyListeners();
      return false;
    }
  }

  /// Supprime le profil local (mot de passe oublié). Les données de l'app
  /// (spots, itinéraires, recettes, accessoires) sont conservées.
  Future<void> resetProfile() async {
    await _db.deleteProfileRow();
    _profile = null;
    _error = null;
    notifyListeners();
  }

  void clearError() {
    if (_error == null) return;
    _error = null;
    notifyListeners();
  }

  static String _newSalt() {
    final random = Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    return base64Encode(bytes);
  }

  static String _hash(String password, String salt) =>
      sha256.convert(utf8.encode('$salt:$password')).toString();
}
