import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/accessory.dart';
import '../providers/accessories_provider.dart';
import '../utils/links.dart';
import '../widgets/profile_action.dart';
import 'add_accessory_screen.dart';

/// Liste de matériel de camping : achats à prévoir et liens boutiques.
class AccessoriesScreen extends StatelessWidget {
  const AccessoriesScreen({super.key});

  Future<void> _openEditor(BuildContext context, [Accessory? accessory]) async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute<void>(
        builder: (_) => AddAccessoryScreen(accessory: accessory),
      ),
    );
  }

  Future<void> _openLink(BuildContext context, Accessory accessory) async {
    final opened = await openExternalLink(accessory.url);
    if (!opened && context.mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('Impossible d\'ouvrir ce lien.')),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AccessoriesProvider>();
    final toBuy = provider.toBuy;
    final purchased = provider.purchased;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Accessoires camping'),
        actions: const [ProfileAction()],
      ),
      body: provider.loading
          ? const Center(child: CircularProgressIndicator())
          : provider.error != null
              ? Center(child: Text(provider.error!))
              : provider.items.isEmpty
                  ? _EmptyAccessories(
                      onAdd: () => _openEditor(context),
                    )
                  : RefreshIndicator(
                      onRefresh: provider.load,
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
                        children: [
                          _BudgetCard(
                            count: toBuy.length,
                            budget: provider.toBuyBudget,
                          ),
                          const SizedBox(height: 20),
                          _SectionHeader(
                            title: 'À acheter',
                            count: toBuy.length,
                            icon: Icons.shopping_cart_outlined,
                          ),
                          const SizedBox(height: 8),
                          if (toBuy.isEmpty)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              child: Text(
                                'Tout est prêt pour le prochain départ.',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            )
                          else
                            ...toBuy.map(
                              (accessory) => Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: _AccessoryCard(
                                  accessory: accessory,
                                  onTap: () =>
                                      _openEditor(context, accessory),
                                  onToggle: () =>
                                      provider.togglePurchased(accessory),
                                  onOpenLink: accessory.url.isEmpty
                                      ? null
                                      : () => _openLink(context, accessory),
                                ),
                              ),
                            ),
                          if (purchased.isNotEmpty) ...[
                            const SizedBox(height: 20),
                            _SectionHeader(
                              title: 'Déjà achetés',
                              count: purchased.length,
                              icon: Icons.check_circle_outline,
                            ),
                            const SizedBox(height: 8),
                            ...purchased.map(
                              (accessory) => Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: _AccessoryCard(
                                  accessory: accessory,
                                  onTap: () =>
                                      _openEditor(context, accessory),
                                  onToggle: () =>
                                      provider.togglePurchased(accessory),
                                  onOpenLink: accessory.url.isEmpty
                                      ? null
                                      : () => _openLink(context, accessory),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'add_accessory',
        onPressed: () => _openEditor(context),
        icon: const Icon(Icons.add_shopping_cart),
        label: const Text('Accessoire'),
      ),
    );
  }
}

class _BudgetCard extends StatelessWidget {
  const _BudgetCard({required this.count, required this.budget});

  final int count;
  final double budget;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final budgetLabel = Accessory.formatPrice(budget);
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            theme.colorScheme.primary,
            theme.colorScheme.primary.withValues(alpha: 0.82),
          ],
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'À acheter',
                  style: TextStyle(
                    color: theme.colorScheme.onPrimary.withValues(alpha: 0.8),
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.8,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '$count article${count > 1 ? 's' : ''}',
                  style: TextStyle(
                    color: theme.colorScheme.onPrimary,
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                budgetLabel.isEmpty ? '—' : budgetLabel,
                style: TextStyle(
                  color: theme.colorScheme.onPrimary,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(
                'budget estimé',
                style: TextStyle(
                  color: theme.colorScheme.onPrimary.withValues(alpha: 0.8),
                  fontSize: 11,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.title,
    required this.count,
    required this.icon,
  });

  final String title;
  final int count;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Icon(icon, size: 18, color: theme.colorScheme.primary),
        const SizedBox(width: 6),
        Text(
          title,
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(
            color: theme.colorScheme.primary.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(100),
          ),
          child: Text(
            '$count',
            style: theme.textTheme.labelSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}

class _AccessoryCard extends StatelessWidget {
  const _AccessoryCard({
    required this.accessory,
    required this.onTap,
    required this.onToggle,
    required this.onOpenLink,
  });

  final Accessory accessory;
  final VoidCallback onTap;
  final VoidCallback onToggle;
  final VoidCallback? onOpenLink;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final host = Uri.tryParse(normalizeHttpUrl(accessory.url))?.host ?? '';
    final details = <String>[
      if (accessory.priceLabel.isNotEmpty) accessory.priceLabel,
      if (accessory.note.isNotEmpty) accessory.note,
      if (host.isNotEmpty) host,
    ].join(' • ');

    return Card(
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        onTap: onTap,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        leading: CircleAvatar(
          backgroundColor:
              Color(accessory.category.colorValue).withValues(alpha: 0.16),
          child: Text(accessory.category.emoji),
        ),
        title: Text(
          accessory.name,
          style: TextStyle(
            fontWeight: FontWeight.w600,
            decoration:
                accessory.isPurchased ? TextDecoration.lineThrough : null,
            color: accessory.isPurchased ? theme.disabledColor : null,
          ),
        ),
        subtitle: details.isEmpty
            ? Text(accessory.category.label)
            : Text(
                details,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (onOpenLink != null)
              IconButton(
                onPressed: onOpenLink,
                tooltip: 'Ouvrir le lien d\'achat',
                icon: const Icon(Icons.open_in_new, size: 19),
              ),
            Checkbox(
              value: accessory.isPurchased,
              onChanged: (_) => onToggle(),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyAccessories extends StatelessWidget {
  const _EmptyAccessories({required this.onAdd});

  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.backpack_outlined,
              size: 64,
              color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.6),
            ),
            const SizedBox(height: 16),
            const Text(
              'Aucun accessoire pour le moment',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            const Text(
              'Notez le matériel à acheter, son prix et le lien de la boutique. '
              'Cochez au fur et à mesure.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: onAdd,
              icon: const Icon(Icons.add),
              label: const Text('Ajouter un accessoire'),
            ),
          ],
        ),
      ),
    );
  }
}
