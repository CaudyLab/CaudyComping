import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../models/recipe.dart';
import '../models/spot.dart';
import '../providers/accessories_provider.dart';
import '../providers/app_state.dart';
import '../providers/auth_provider.dart';
import '../providers/recipes_provider.dart';
import '../widgets/local_photo.dart';
import '../widgets/weather_widget.dart';
import '../widgets/profile_action.dart';
import 'recipe_detail_screen.dart';
import 'spot_detail_screen.dart';
import 'tracking_screen.dart';

/// Page principale : construit autour de la photo d'ouverture de l'app.
class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key, required this.onNavigate});

  /// Change d'onglet dans la barre de navigation (0 = accueil).
  final ValueChanged<int> onNavigate;

  static const List<String> _weekdays = [
    'lundi',
    'mardi',
    'mercredi',
    'jeudi',
    'vendredi',
    'samedi',
    'dimanche',
  ];
  static const List<String> _months = [
    'janvier',
    'février',
    'mars',
    'avril',
    'mai',
    'juin',
    'juillet',
    'août',
    'septembre',
    'octobre',
    'novembre',
    'décembre',
  ];

  String _dateLabel() {
    final now = DateTime.now();
    return '${_weekdays[now.weekday - 1]} ${now.day} ${_months[now.month - 1]}';
  }

  String _greeting(String? name) {
    final hour = DateTime.now().hour;
    final moment = hour < 6
        ? 'Bonne nuit'
        : hour < 12
        ? 'Bonjour'
        : hour < 18
        ? 'Bon après-midi'
        : 'Bonsoir';
    if (name == null || name.trim().isEmpty) return moment;
    return '$moment, ${name.trim().split(RegExp(r'\s+')).first}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final spots = context.watch<SpotsProvider>().spots;
    final itineraries = context.watch<ItinerariesProvider>().items;
    final recipes = context.watch<RecipesProvider>().items;
    final accessories = context.watch<AccessoriesProvider>();
    final profile = context.watch<AuthProvider>().profile;

    return Scaffold(
      body: ListView(
        padding: EdgeInsets.zero,
        children: [
          _HeroHeader(
            greeting: _greeting(profile?.name),
            dateLabel: _dateLabel(),
          ),
          const SizedBox(height: 12),
          const WeatherWidget(),
          const SizedBox(height: 20),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _StatTile(
                        value: '${spots.length}',
                        label: 'Spots',
                        icon: Icons.place_outlined,
                        color: theme.colorScheme.primary,
                        onTap: () => onNavigate(2),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _StatTile(
                        value: '${itineraries.length}',
                        label: 'Trajets',
                        icon: Icons.route_outlined,
                        color: const Color(0xFF0288D1),
                        onTap: () => onNavigate(3),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _StatTile(
                        value: '${recipes.length}',
                        label: 'Recettes',
                        icon: Icons.restaurant_menu,
                        color: const Color(0xFFD84315),
                        onTap: () => onNavigate(4),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _StatTile(
                        value: '${accessories.toBuy.length}',
                        label: 'Achats',
                        icon: Icons.shopping_bag_outlined,
                        color: const Color(0xFFF9A825),
                        onTap: () => onNavigate(5),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 22),
                const _SectionTitle(
                  icon: Icons.explore_outlined,
                  label: 'Explorer',
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _ExploreTile(
                        label: 'Carte',
                        icon: Icons.map_outlined,
                        color: const Color(0xFF2E7D32),
                        onTap: () => onNavigate(1),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _ExploreTile(
                        label: 'Itinéraires',
                        icon: Icons.route_outlined,
                        color: const Color(0xFF0288D1),
                        onTap: () => onNavigate(3),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _ExploreTile(
                        label: 'Recette camping',
                        icon: Icons.restaurant_menu,
                        color: const Color(0xFFD84315),
                        onTap: () => onNavigate(4),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _ExploreTile(
                        label: 'Accessoires',
                        icon: Icons.backpack_outlined,
                        color: const Color(0xFFF9A825),
                        onTap: () => onNavigate(5),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                _ExploreTile(
                  label: 'Démarrer un suivi GPS',
                  icon: Icons.gps_fixed,
                  color: const Color(0xFFC62828),
                  trailing: 'Nouvel itinéraire',
                  onTap: () => Navigator.push<void>(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => const TrackingScreen(),
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                _SectionTitle(
                  icon: Icons.shopping_cart_outlined,
                  label: 'Avant le départ',
                  action: TextButton(
                    onPressed: () => onNavigate(5),
                    child: const Text('Tout voir'),
                  ),
                ),
                const SizedBox(height: 6),
                _TripReadyCard(
                  count: accessories.toBuy.length,
                  budget: accessories.toBuyBudget,
                  onTap: () => onNavigate(5),
                ),
                if (recipes.isNotEmpty) ...[
                  const SizedBox(height: 24),
                  Row(
                    children: [
                      const Expanded(
                        child: _SectionTitle(
                          icon: Icons.restaurant_menu,
                          label: 'Dernière recette',
                        ),
                      ),
                      TextButton(
                        onPressed: () => onNavigate(4),
                        child: const Text('Toutes'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  _LastRecipeCard(
                    recipe: recipes.first,
                    onTap: () => Navigator.push<void>(
                      context,
                      MaterialPageRoute<void>(
                        builder: (_) =>
                            RecipeDetailScreen(recipe: recipes.first),
                      ),
                    ),
                  ),
                ],
                if (spots.isNotEmpty) ...[
                  const SizedBox(height: 24),
                  Row(
                    children: [
                      const Expanded(
                        child: _SectionTitle(
                          icon: Icons.place_outlined,
                          label: 'Derniers spots',
                        ),
                      ),
                      TextButton(
                        onPressed: () => onNavigate(2),
                        child: const Text('Tous'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  ...spots
                      .take(3)
                      .map(
                        (spot) => Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: _SpotRow(
                            spot: spot,
                            onTap: () => Navigator.push<void>(
                              context,
                              MaterialPageRoute<void>(
                                builder: (_) => SpotDetailScreen(spot: spot),
                              ),
                            ),
                          ),
                        ),
                      ),
                ],
                const SizedBox(height: 8),
                Center(
                  child: Text(
                    'Tout reste sur votre téléphone',
                    style: theme.textTheme.labelSmall,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _HeroHeader extends StatelessWidget {
  const _HeroHeader({required this.greeting, required this.dateLabel});

  final String greeting;
  final String dateLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      height: 330,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Image.asset(
            'assets/images/splash.jpg',
            fit: BoxFit.cover,
            alignment: const Alignment(0, -0.15),
          ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: [0, 0.55, 0.82, 1],
                colors: [
                  Color(0x33000000),
                  Color(0x00000000),
                  Color(0xB3F7F3EC),
                  Color(0xFFF7F3EC),
                ],
              ),
            ),
          ),
          Positioned(
            top: MediaQuery.paddingOf(context).top + 6,
            right: 10,
            child: const ProfileAction(),
          ),
          Positioned(
            left: 20,
            right: 20,
            bottom: 10,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xE6FFFFFF),
                    borderRadius: BorderRadius.circular(100),
                  ),
                  child: Text(
                    dateLabel.toUpperCase(),
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  greeting,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.4,
                    color: const Color(0xFF14251D),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Prêt pour la prochaine aventure ?',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: const Color(0xFF41544A),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.icon, required this.label, this.action});

  final IconData icon;
  final String label;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 19, color: Theme.of(context).colorScheme.primary),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            label,
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
        ),
        ?action,
      ],
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.value,
    required this.label,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  final String value;
  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
          child: Column(
            children: [
              Icon(icon, size: 19, color: color),
              const SizedBox(height: 4),
              Text(
                value,
                style: const TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                  height: 1.1,
                ),
              ),
              Text(
                label,
                style: Theme.of(context).textTheme.labelSmall,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ExploreTile extends StatelessWidget {
  const _ExploreTile({
    required this.label,
    required this.icon,
    required this.color,
    required this.onTap,
    this.trailing,
  });

  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: color, size: 21),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      label,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                    if (trailing != null)
                      Text(
                        trailing!,
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right,
                size: 18,
                color: Theme.of(context).colorScheme.outline,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TripReadyCard extends StatelessWidget {
  const _TripReadyCard({
    required this.count,
    required this.budget,
    required this.onTap,
  });

  final int count;
  final double budget;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final budgetLabel = budget <= 0
        ? 'Aucun budget renseigné'
        : 'Budget estimé : ${NumberFormat('#,##0.00', 'fr_FR').format(budget)} €'
              .replaceAll('.', ',');
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: const Color(0xFFF9A825).withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                  Icons.shopping_bag_outlined,
                  color: Color(0xFF9A6B00),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      count == 0
                          ? 'Matériel au complet'
                          : '$count accessoire${count > 1 ? 's' : ''} à acheter',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      count == 0 ? 'Vous êtes prêt à partir.' : budgetLabel,
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right,
                size: 18,
                color: theme.colorScheme.outline,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LastRecipeCard extends StatelessWidget {
  const _LastRecipeCard({required this.recipe, required this.onTap});

  final Recipe recipe;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // La photo de la recette occupe 90 % de la fenêtre de l'écran.
    final photoHeight = MediaQuery.sizeOf(context).height * 0.9;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (recipe.photos.isNotEmpty)
              SizedBox(
                height: photoHeight,
                child: LocalPhoto(
                  fileName: recipe.photos.first.fileName,
                  assetPath: recipe.coverAssetPath,
                  fit: BoxFit.cover,
                ),
              )
            else
              Container(
                height: photoHeight,
                color: theme.colorScheme.primaryContainer,
                alignment: Alignment.center,
                child: Icon(
                  Icons.restaurant_menu,
                  size: 64,
                  color: theme.colorScheme.onPrimaryContainer,
                ),
              ),
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    recipe.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                      height: 1.2,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${recipe.servingsLabel} • ${recipe.durationLabel}',
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '${recipe.checkedProducts}/${recipe.products.length} '
                    'produits prêts',
                    style: theme.textTheme.labelSmall,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SpotRow extends StatelessWidget {
  const _SpotRow({required this.spot, required this.onTap});

  final Spot spot;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              CircleAvatar(
                backgroundColor: Color(spot.category.colorValue)
                    .withValues(alpha: 0.16),
                child: Text(spot.category.emoji),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      spot.name,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${spot.category.label} • '
                      '${DateFormat('dd/MM/yyyy').format(spot.createdAt)}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right,
                size: 18,
                color: Theme.of(context).colorScheme.outline,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
