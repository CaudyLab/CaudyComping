import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/auth_provider.dart';
import '../screens/login_screen.dart';

/// Bouton de profil dans les barres d'application : nom local et déconnexion.
class ProfileAction extends StatelessWidget {
  const ProfileAction({super.key});

  void _openSheet(BuildContext context) {
    final auth = context.read<AuthProvider>();
    final profile = auth.profile;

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
                const SizedBox(height: 20),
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
