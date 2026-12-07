
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../providers/auth_provider.dart';
import '../screens/dashboard_screen.dart';
import '../screens/login_screen.dart';
import '../services/photo_service.dart';

/// Bouton de profil dans les barres d'application : nom local, photo de fond, déconnexion.
class ProfileAction extends StatelessWidget {
  const ProfileAction({super.key});

  static const String _backgroundKey = 'dashboard_background';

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

  void _openSheet(BuildContext context) {
    final auth = context.read<AuthProvider>();
    final profile = auth.profile;
    final hasCustomBg = DashboardScreen.backgroundNotifier.value != null;

    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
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
