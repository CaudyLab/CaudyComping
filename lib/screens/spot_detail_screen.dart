import 'dart:io';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../models/spot.dart';
import '../providers/app_state.dart';
import '../services/photo_service.dart';
import '../utils/geo.dart';

class SpotDetailScreen extends StatefulWidget {
  const SpotDetailScreen({super.key, required this.spot});

  final Spot spot;

  @override
  State<SpotDetailScreen> createState() => _SpotDetailScreenState();
}

class _SpotDetailScreenState extends State<SpotDetailScreen> {
  late Spot _spot;

  @override
  void initState() {
    super.initState();
    _spot = widget.spot;
  }

  Future<void> _toggleFavorite() async {
    await context.read<SpotsProvider>().toggleFavorite(_spot);
    if (!mounted) return;
    setState(() => _spot = _spot.copyWith(isFavorite: !_spot.isFavorite));
  }

  Future<void> _addPhotos() async {
    final files = await context
        .read<PhotoService>()
        .pickPhotos(fromCamera: false);
    if (files.isEmpty || !mounted) return;
    await context.read<SpotsProvider>().addPhotos(_spot, files);
    if (!mounted) return;
    final updated = context
            .read<SpotsProvider>()
            .spots
            .where((spot) => spot.id == _spot.id)
            .cast<Spot>()
            .toList();
    if (updated.isNotEmpty) setState(() => _spot = updated.first);
  }

  Future<void> _delete() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Supprimer ce spot ?'),
        content: Text('« ${_spot.name} » et ses photos seront supprimés.'),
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
    if (confirm != true || !mounted) return;
    await context.read<SpotsProvider>().deleteSpot(_spot);
    if (!mounted) return;
    Navigator.pop(context);
  }

  void _showOnMap() {
    context
        .read<MapFocus>()
        .focus(LatLng(_spot.latitude, _spot.longitude));
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final dateFormat = DateFormat('dd/MM/yyyy à HH:mm');

    return Scaffold(
      appBar: AppBar(
        title: Text(_spot.name),
        actions: [
          IconButton(
            onPressed: _toggleFavorite,
            tooltip: 'Favori',
            icon: Icon(
              _spot.isFavorite ? Icons.star : Icons.star_border,
              color: _spot.isFavorite ? Colors.amber : null,
            ),
          ),
          IconButton(
            onPressed: _delete,
            tooltip: 'Supprimer',
            icon: const Icon(Icons.delete_outline),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 260,
                child: _spot.photos.isEmpty
                    ? Container(
                        color: Color(_spot.category.colorValue).withValues(alpha: 0.15),
                        alignment: Alignment.center,
                        child: Text(
                          _spot.category.emoji,
                          style: const TextStyle(fontSize: 80),
                        ),
                      )
                    : PageView.builder(
                        itemCount: _spot.photos.length,
                        itemBuilder: (context, index) => _PhotoView(
                          fileName: _spot.photos[index].fileName,
                        ),
                      ),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Chip(
                          avatar: Text(_spot.category.emoji),
                          label: Text(_spot.category.label),
                          backgroundColor: Color(
                            _spot.category.colorValue,
                          ).withValues(alpha: 0.15),
                        ),
                        const Spacer(),
                        Text(
                          Geo.formatCoordinates(
                            _spot.latitude,
                            _spot.longitude,
                          ),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _InfoRow(
                              icon: Icons.calendar_today_outlined,
                              label: 'Visité le',
                              value: _spot.visitedAt == null
                                  ? '—'
                                  : dateFormat.format(_spot.visitedAt!),
                            ),
                            const SizedBox(height: 10),
                            _InfoRow(
                              icon: Icons.bookmark_border,
                              label: 'Ajouté le',
                              value: dateFormat.format(_spot.createdAt),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (_spot.note.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      Text(
                        'Note',
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      const SizedBox(height: 6),
                      Text(_spot.note),
                    ],
                    const SizedBox(height: 20),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Photos (${_spot.photos.length})',
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        TextButton.icon(
                          onPressed: _addPhotos,
                          icon: const Icon(Icons.add_photo_alternate_outlined),
                          label: const Text('Ajouter'),
                        ),
                      ],
                    ),
                    if (_spot.photos.isNotEmpty)
                      GridView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 3,
                          crossAxisSpacing: 8,
                          mainAxisSpacing: 8,
                        ),
                        itemCount: _spot.photos.length,
                        itemBuilder: (context, index) => ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: _PhotoView(
                            fileName: _spot.photos[index].fileName,
                          ),
                        ),
                      ),
                    const SizedBox(height: 24),
                    FilledButton.icon(
                      onPressed: _showOnMap,
                      icon: const Icon(Icons.map_outlined),
                      label: const Text('Voir sur la carte'),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(52),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.icon, required this.label, required this.value});

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 20, color: Theme.of(context).colorScheme.primary),
        const SizedBox(width: 10),
        Text('$label : ', style: Theme.of(context).textTheme.bodySmall),
        Expanded(child: Text(value)),
      ],
    );
  }
}

class _PhotoView extends StatelessWidget {
  const _PhotoView({required this.fileName});

  final String fileName;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<File>(
      future: context.read<PhotoService>().fileFor(fileName),
      builder: (context, snapshot) {
        if (snapshot.hasData) {
          return Image.file(
            snapshot.data!,
            fit: BoxFit.cover,
            width: double.infinity,
            height: double.infinity,
          );
        }
        return Container(color: Colors.grey.shade300);
      },
    );
  }
}
