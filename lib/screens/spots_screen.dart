import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../models/spot.dart';
import '../providers/app_state.dart';
import '../utils/geo.dart';
import 'add_spot_screen.dart';
import 'import_spots_screen.dart';
import 'spot_detail_screen.dart';

class SpotsScreen extends StatefulWidget {
  const SpotsScreen({super.key});

  @override
  State<SpotsScreen> createState() => _SpotsScreenState();
}

class _SpotsScreenState extends State<SpotsScreen> {
  final TextEditingController _searchController = TextEditingController();
  SpotCategory? _categoryFilter;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _addSpot() async {
    Navigator.push<void>(
      context,
      MaterialPageRoute<void>(builder: (_) => const AddSpotScreen()),
    );
  }

  Future<void> _importSpots() async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute<void>(builder: (_) => const ImportSpotsScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<SpotsProvider>();
    final query = _searchController.text.toLowerCase().trim();
    final spots = provider.spots.where((spot) {
      final matchesQuery = query.isEmpty ||
          spot.name.toLowerCase().contains(query) ||
          spot.note.toLowerCase().contains(query);
      final matchesCategory =
          _categoryFilter == null || spot.category == _categoryFilter;
      return matchesQuery && matchesCategory;
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Spots sauvegardés'),
        actions: [
          IconButton(
            tooltip: 'Importer des points',
            onPressed: _importSpots,
            icon: const Icon(Icons.download_for_offline_outlined),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: TextField(
              controller: _searchController,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                hintText: 'Rechercher un spot...',
                prefixIcon: Icon(Icons.search),
                isDense: true,
              ),
            ),
          ),
          SizedBox(
            height: 46,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: SpotCategory.values.length + 1,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                if (index == 0) {
                  return FilterChip(
                    label: const Text('Tous'),
                    selected: _categoryFilter == null,
                    showCheckmark: false,
                    onSelected: (_) =>
                        setState(() => _categoryFilter = null),
                  );
                }
                final category = SpotCategory.values[index - 1];
                return FilterChip(
                  label: Text('${category.emoji} ${category.label}'),
                  selected: _categoryFilter == category,
                  showCheckmark: false,
                  onSelected: (_) =>
                      setState(() => _categoryFilter = category),
                );
              },
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: provider.loading
                ? const Center(child: CircularProgressIndicator())
                : provider.error != null
                    ? Center(child: Text(provider.error!))
                    : spots.isEmpty
                        ? _EmptyState(onAdd: _addSpot, onImport: _importSpots)
                        : RefreshIndicator(
                            onRefresh: provider.load,
                            child: ListView.separated(
                              padding: const EdgeInsets.fromLTRB(16, 8, 16, 90),
                              itemCount: spots.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: 10),
                              itemBuilder: (context, index) {
                                final spot = spots[index];
                                return Card(
                                  child: ListTile(
                                    contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 8,
                                    ),
                                    leading: CircleAvatar(
                                      backgroundColor: Color(
                                        spot.category.colorValue,
                                      ).withValues(alpha: 0.18),
                                      child: Text(spot.category.emoji),
                                    ),
                                    title: Text(
                                      spot.name,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    subtitle: Text(
                                      '${spot.category.label} • '
                                      '${Geo.formatCoordinates(spot.latitude, spot.longitude)}\n'
                                      '${spot.photos.length} photo(s) • '
                                      '${DateFormat('dd/MM/yyyy').format(spot.createdAt)}',
                                    ),
                                    trailing: IconButton(
                                      onPressed: () =>
                                          provider.toggleFavorite(spot),
                                      icon: Icon(
                                        spot.isFavorite
                                            ? Icons.star
                                            : Icons.star_border,
                                        color: spot.isFavorite
                                            ? Colors.amber
                                            : null,
                                      ),
                                    ),
                                    onTap: () => Navigator.push<void>(
                                      context,
                                      MaterialPageRoute<void>(
                                        builder: (_) =>
                                            SpotDetailScreen(spot: spot),
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        heroTag: 'add_spot',
        onPressed: _addSpot,
        child: const Icon(Icons.add_location_alt),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.onAdd, required this.onImport});

  final VoidCallback onAdd;
  final VoidCallback onImport;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.place_outlined,
              size: 64,
              color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.6),
            ),
            const SizedBox(height: 16),
            const Text(
              'Aucun spot pour le moment',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            const Text(
              'Enregistrez vos bons plans : camping, point d\'eau, vue, bivouac...',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: onAdd,
              icon: const Icon(Icons.add),
              label: const Text('Ajouter un spot'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: onImport,
              icon: const Icon(Icons.download_for_offline_outlined),
              label: const Text('Importer des points'),
            ),
          ],
        ),
      ),
    );
  }
}
