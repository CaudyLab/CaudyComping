import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../models/itinerary.dart';
import '../providers/app_state.dart';
import '../utils/geo.dart';
import 'itinerary_detail_screen.dart';
import 'tracking_screen.dart';

class ItinerariesScreen extends StatelessWidget {
  const ItinerariesScreen({super.key});

  void _startTracking(BuildContext context) {
    Navigator.push<void>(
      context,
      MaterialPageRoute<void>(builder: (_) => const TrackingScreen()),
    );
  }

  Future<void> _delete(
    BuildContext context,
    Itinerary itinerary,
  ) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Supprimer l\'itinéraire ?'),
        content: Text('« ${itinerary.name} » sera supprimé définitivement.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );
    if (confirm == true && context.mounted) {
      await context.read<ItinerariesProvider>().delete(itinerary);
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<ItinerariesProvider>();
    final items = provider.items;

    return Scaffold(
      appBar: AppBar(title: const Text('Itinéraires')),
      body: provider.loading
          ? const Center(child: CircularProgressIndicator())
          : provider.error != null
              ? Center(child: Text(provider.error!))
              : items.isEmpty
                  ? _EmptyState(onStart: () => _startTracking(context))
                  : RefreshIndicator(
                      onRefresh: provider.load,
                      child: ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 90),
                        itemCount: items.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (context, index) {
                          final itinerary = items[index];
                          return Card(
                            child: ListTile(
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                              leading: CircleAvatar(
                                backgroundColor: Color(
                                  itinerary.type.colorValue,
                                ).withValues(alpha: 0.18),
                                child: Text(itinerary.type.emoji),
                              ),
                              title: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      itinerary.name,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                  if (itinerary.type.isOffRoad)
                                    const Chip(
                                      label: Text('OFF-ROAD'),
                                      visualDensity: VisualDensity.compact,
                                    ),
                                ],
                              ),
                              subtitle: Text(
                                '${DateFormat('dd/MM/yyyy à HH:mm').format(itinerary.startedAt)}\n'
                                '${Geo.formatDistance(itinerary.distanceMeters)} • '
                                '${Geo.formatDuration(itinerary.duration)} • '
                                '${itinerary.points.length} points',
                              ),
                              trailing: IconButton(
                                onPressed: () => _delete(context, itinerary),
                                icon: const Icon(Icons.delete_outline),
                              ),
                              onTap: () => Navigator.push<void>(
                                context,
                                MaterialPageRoute<void>(
                                  builder: (_) => ItineraryDetailScreen(
                                    itinerary: itinerary,
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
      floatingActionButton: FloatingActionButton(
        heroTag: 'start_tracking',
        onPressed: () => _startTracking(context),
        child: const Icon(Icons.play_arrow),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.onStart});

  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.route_outlined,
              size: 64,
              color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.6),
            ),
            const SizedBox(height: 16),
            const Text(
              'Aucun itinéraire enregistré',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            const Text(
              'Lancez le suivi GPS pour enregistrer votre randonnée ou votre circuit off-road.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: onStart,
              icon: const Icon(Icons.gps_fixed),
              label: const Text('Démarrer un suivi'),
            ),
          ],
        ),
      ),
    );
  }
}
