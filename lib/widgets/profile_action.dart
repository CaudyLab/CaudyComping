import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../providers/auth_provider.dart';
import '../providers/steps_provider.dart';
import '../screens/dashboard_screen.dart';
import '../screens/login_screen.dart';
import '../services/photo_service.dart';

/// Bouton de profil dans les barres d'application : profil, paramètres, déconnexion.
class ProfileAction extends StatelessWidget {
  const ProfileAction({super.key});

  static const String _backgroundKey = 'dashboard_background';
  static const String _weatherLatKey = 'weather_lat';
  static const String _weatherLonKey = 'weather_lon';
  static const String _weatherLabelKey = 'weather_label';

  Future<void> _pickBackground(BuildContext context) async {
    final photoService = context.read<PhotoService>();
    final files = await photoService.pickPhotos(fromCamera: false);
    if (files.isEmpty) return;
    final file = await photoService.fileFor(files.first);
    if (!await file.exists()) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_backgroundKey, file.path);
    DashboardScreen.backgroundNotifier.value = file.path;
    if (context.mounted) {
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Photo de fond mise à jour')),
      );
    }
  }

  Future<void> _resetBackground(BuildContext context) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_backgroundKey);
    DashboardScreen.backgroundNotifier.value = null;
    if (context.mounted) {
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Photo de fond réinitialisée')),
      );
    }
  }

  Future<void> _editStepsGoal(BuildContext context) async {
    final steps = context.read<StepsProvider>();
    final controller = TextEditingController(text: steps.goal.toString());
    final value = await showDialog<int>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Objectif de pas par jour'),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'Nombre de pas',
            hintText: 'Ex : 6000',
            suffixText: 'pas',
          ),
          onSubmitted: (v) => Navigator.pop(dialogContext, int.tryParse(v)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(dialogContext, int.tryParse(controller.text)),
            child: const Text('Enregistrer'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (value == null || value <= 0) return;
    await steps.setGoal(value);
    if (context.mounted) {
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Objectif fixé à $value pas par jour.')),
      );
    }
  }

  Future<void> _useGpsForWeather(BuildContext context) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_weatherLatKey);
    await prefs.remove(_weatherLonKey);
    await prefs.remove(_weatherLabelKey);
    DashboardScreen.weatherLocationNotifier.value++;
    if (context.mounted) {
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Météo : position GPS utilisée')),
      );
    }
  }

  Future<void> _pickWeatherLocation(BuildContext context) async {
    final controller = TextEditingController();
    final selected = await showDialog<_WeatherPlace>(
      context: context,
      builder: (dialogContext) {
        List<_WeatherPlace> results = const [];
        bool loading = false;
        String? error;
        return StatefulBuilder(
          builder: (context, setDialogState) {
            Future<void> search() async {
              final q = controller.text.trim();
              if (q.isEmpty) return;
              setDialogState(() {
                loading = true;
                error = null;
              });
              try {
                final uri = Uri.parse(
                  'https://geocoding-api.open-meteo.com/v1/search?name=${Uri.encodeQueryComponent(q)}&count=6&language=fr&format=json',
                );
                final client = HttpClient();
                final req = await client.getUrl(uri);
                final resp = await req.close().timeout(const Duration(seconds: 10));
                final body = await resp.transform(utf8.decoder).join();
                client.close();
                final data = jsonDecode(body) as Map<String, dynamic>;
                final list = (data['results'] as List?) ?? const [];
                results = list
                    .whereType<Map>()
                    .map((m) => _WeatherPlace(
                          name: (m['name'] ?? '').toString(),
                          admin1: (m['admin1'] ?? '').toString(),
                          country: (m['country'] ?? '').toString(),
                          latitude: (m['latitude'] as num).toDouble(),
                          longitude: (m['longitude'] as num).toDouble(),
                        ))
                    .where((p) => p.name.isNotEmpty)
                    .toList();
              } catch (_) {
                error = 'Recherche indisponible. Vérifiez la connexion.';
              }
              setDialogState(() {
                loading = false;
              });
            }

            return AlertDialog(
              title: const Text('Lieu météo'),
              content: SizedBox(
                width: 420,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: controller,
                      decoration: InputDecoration(
                        labelText: 'Ville ou lieu',
                        hintText: 'Ex: Paris, Marrakech...',
                        suffixIcon: IconButton(
                          icon: const Icon(Icons.search),
                          onPressed: search,
                        ),
                      ),
                      textInputAction: TextInputAction.search,
                      onSubmitted: (_) => search(),
                    ),
                    const SizedBox(height: 12),
                    if (loading) const LinearProgressIndicator(),
                    if (error != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(error!, style: const TextStyle(color: Colors.red)),
                      ),
                    if (!loading && results.isNotEmpty)
                      Flexible(
                        child: ListView.builder(
                          shrinkWrap: true,
                          itemCount: results.length,
                          itemBuilder: (context, i) {
                            final p = results[i];
                            return ListTile(
                              dense: true,
                              leading: const Icon(Icons.place_outlined),
                              title: Text(p.label),
                              subtitle: Text(
                                '${p.latitude.toStringAsFixed(3)}, ${p.longitude.toStringAsFixed(3)}',
                              ),
                              onTap: () => Navigator.pop(dialogContext, p),
                            );
                          },
                        ),
                      ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('Annuler'),
                ),
                FilledButton.icon(
                  onPressed: search,
                  icon: const Icon(Icons.search),
                  label: const Text('Rechercher'),
                ),
              ],
            );
          },
        );
      },
    );

    controller.dispose();
    if (selected == null) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_weatherLatKey, selected.latitude);
    await prefs.setDouble(_weatherLonKey, selected.longitude);
    await prefs.setString(_weatherLabelKey, selected.label);
    DashboardScreen.weatherLocationNotifier.value++;
    if (context.mounted) {
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Météo : ${selected.label}')),
      );
    }
  }

  void _openSheet(BuildContext context) {
    final auth = context.read<AuthProvider>();
    final profile = auth.profile;
    final hasCustomBg = DashboardScreen.backgroundNotifier.value != null;

    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (profile == null) ...[
                    const CircleAvatar(
                      radius: 30,
                      child: Icon(Icons.person_outline, size: 30),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Mode invité',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Créez un profil local pour protéger l\'accès à vos spots, '
                      'itinéraires et recettes.',
                      textAlign: TextAlign.center,
                      style: Theme.of(sheetContext).textTheme.bodySmall,
                    ),
                  ] else ...[
                    CircleAvatar(
                      radius: 30,
                      backgroundColor:
                          Theme.of(sheetContext).colorScheme.primaryContainer,
                      child: Text(
                        profile.initials,
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: Theme.of(sheetContext)
                              .colorScheme
                              .onPrimaryContainer,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      profile.name,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      profile.email,
                      style: Theme.of(sheetContext).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 8),
                    Chip(
                      avatar: const Icon(Icons.shield_outlined, size: 16),
                      label: const Text('Profil local, hors-ligne'),
                      visualDensity: VisualDensity.compact,
                    ),
                  ],
                  const SizedBox(height: 16),
                  const Divider(),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Paramètres',
                      style: Theme.of(sheetContext).textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.wallpaper),
                    title: const Text('Changer la photo de fond'),
                    subtitle: const Text('Image fixe de l\'écran d\'accueil'),
                    onTap: () => _pickBackground(context),
                  ),
                  if (hasCustomBg)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.restart_alt),
                      title: const Text('Réinitialiser la photo de fond'),
                      onTap: () => _resetBackground(context),
                    ),
                  const Divider(),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.cloud_outlined),
                    title: const Text('Lieu météo'),
                    subtitle: const Text('Choisir une ville pour le widget météo'),
                    onTap: () => _pickWeatherLocation(context),
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.my_location),
                    title: const Text('Météo : utiliser ma position GPS'),
                    subtitle: const Text('Mise à jour automatique selon ma position'),
                    onTap: () => _useGpsForWeather(context),
                  ),
                  const Divider(),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.directions_walk),
                    title: const Text('Objectif de pas par jour'),
                    subtitle: Text(
                      'Objectif actuel : ${context.read<StepsProvider>().goal} pas',
                    ),
                    onTap: () => _editStepsGoal(context),
                  ),
                  const SizedBox(height: 12),
                  if (profile == null)
                    FilledButton.icon(
                      onPressed: () {
                        Navigator.pop(sheetContext);
                        Navigator.pushAndRemoveUntil<void>(
                          context,
                          MaterialPageRoute<void>(
                            builder: (_) => const LoginScreen(),
                          ),
                          (route) => false,
                        );
                      },
                      icon: const Icon(Icons.login),
                      label: const Text('Se connecter / créer un profil'),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                      ),
                    )
                  else
                    OutlinedButton.icon(
                      onPressed: () {
                        Navigator.pop(sheetContext);
                        Navigator.pushAndRemoveUntil<void>(
                          context,
                          MaterialPageRoute<void>(
                            builder: (_) => const LoginScreen(),
                          ),
                          (route) => false,
                        );
                      },
                      icon: const Icon(Icons.logout),
                      label: const Text('Se déconnecter'),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final profile = context.watch<AuthProvider>().profile;
    return IconButton(
      tooltip: 'Profil',
      onPressed: () => _openSheet(context),
      icon: CircleAvatar(
        radius: 14,
        backgroundColor: Theme.of(context).colorScheme.primaryContainer,
        child: profile == null
            ? Icon(
                Icons.person_outline,
                size: 17,
                color: Theme.of(context).colorScheme.onPrimaryContainer,
              )
            : Text(
                profile.initials,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  color: Theme.of(context).colorScheme.onPrimaryContainer,
                ),
              ),
      ),
    );
  }
}

class _WeatherPlace {
  const _WeatherPlace({
    required this.name,
    required this.admin1,
    required this.country,
    required this.latitude,
    required this.longitude,
  });

  final String name;
  final String admin1;
  final String country;
  final double latitude;
  final double longitude;

  String get label {
    final parts = [name, admin1, country]
        .where((p) => p.trim().isNotEmpty)
        .toList();
    return parts.join(', ');
  }
}
