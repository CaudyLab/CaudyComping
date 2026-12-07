import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../models/itinerary.dart';
import '../providers/app_state.dart';
import '../services/location_service.dart';
import '../utils/geo.dart';
import '../utils/map_tiles.dart';

class ItineraryDetailScreen extends StatefulWidget {
  const ItineraryDetailScreen({super.key, required this.itinerary});

  final Itinerary itinerary;

  @override
  State<ItineraryDetailScreen> createState() => _ItineraryDetailScreenState();
}

class _ItineraryDetailScreenState extends State<ItineraryDetailScreen> {
  final MapController _mapController = MapController();
  late Itinerary _itinerary;
  MapStyle _style = MapStyle.plan;

  /// Mode navigation : le suivi GPS suit le tracé en temps réel.
  bool _navigating = false;
  StreamSubscription<Position>? _followSubscription;
  LatLng? _livePosition;
  final double _followZoom = 15;

  @override
  void initState() {
    super.initState();
    _itinerary = widget.itinerary;
  }

  @override
  void dispose() {
    _followSubscription?.cancel();
    _mapController.dispose();
    super.dispose();
  }

  Future<void> _startNavigation() async {
    final position = await context.read<LocationService>().currentPosition();
    if (!mounted) return;
    if (position == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Position GPS indisponible pour le moment.'),
        ),
      );
      return;
    }
    setState(() {
      _navigating = true;
      _livePosition = LatLng(position.latitude, position.longitude);
    });
    _mapController.move(_livePosition!, _followZoom);
    _followSubscription?.cancel();
    _followSubscription = context
        .read<LocationService>()
        .positionStream()
        .listen((position) {
          if (!mounted) return;
          setState(
            () => _livePosition = LatLng(position.latitude, position.longitude),
          );
          _mapController.move(_livePosition!, _followZoom);
        });
  }

  void _stopNavigation() {
    _followSubscription?.cancel();
    _followSubscription = null;
    if (mounted) setState(() => _navigating = false);
  }

  void _showOnMap() {
    final center = _itinerary.center;
    if (center == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Aucun point GPS pour cet itinéraire.')),
      );
      return;
    }
    context.read<MapFocus>().focus(center);
    Navigator.pop(context);
  }

  Future<void> _editNote() async {
    final controller = TextEditingController(text: _itinerary.note);
    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Note de l\'itinéraire'),
        content: TextField(
          controller: controller,
          maxLines: 4,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: 'Conditions, rencontres, conseils...',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(dialogContext, controller.text.trim()),
            child: const Text('Enregistrer'),
          ),
        ],
      ),
    );
    if (result == null || !mounted) return;
    final itinerariesProvider = context.read<ItinerariesProvider>();
    await itinerariesProvider.updateNote(_itinerary, result);
    final updated = await itinerariesProvider.getById(_itinerary.id);
    if (updated != null && mounted) setState(() => _itinerary = updated);
  }

  Future<void> _delete() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Supprimer l\'itinéraire ?'),
        content: Text('« ${_itinerary.name} » sera supprimé définitivement.'),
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
    await context.read<ItinerariesProvider>().delete(_itinerary);
    if (!mounted) return;
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final dateFormat = DateFormat('dd/MM/yyyy à HH:mm');
    final center = _itinerary.center ?? const LatLng(46.6, 2.4);
    final points = _itinerary.points.map((point) => point.latLng).toList();
    final markers = <Marker>[];
    if (points.isNotEmpty) {
      markers.add(
        Marker(
          point: points.first,
          width: 32,
          height: 32,
          child: const CircleAvatar(
            backgroundColor: Colors.green,
            child: Icon(Icons.play_arrow, color: Colors.white, size: 18),
          ),
        ),
      );
      if (points.length > 1 && !_itinerary.isLoop) {
        markers.add(
          Marker(
            point: points.last,
            width: 32,
            height: 32,
            child: const CircleAvatar(
              backgroundColor: Colors.red,
              child: Icon(Icons.flag, color: Colors.white, size: 17),
            ),
          ),
        );
      }
    }
    if (_navigating && _livePosition != null) {
      markers.add(
        Marker(
          point: _livePosition!,
          width: 28,
          height: 28,
          child: const CircleAvatar(
            backgroundColor: Colors.redAccent,
            child: Icon(Icons.gps_fixed, color: Colors.white, size: 16),
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(_itinerary.name),
        actions: [
          IconButton(
            onPressed: _navigating ? _stopNavigation : _startNavigation,
            tooltip: _navigating
                ? 'Arrêter le mode navigation'
                : 'Mode navigation (suivi GPS)',
            icon: Icon(
              _navigating ? Icons.navigation : Icons.navigation_outlined,
            ),
          ),
          IconButton(
            onPressed: _editNote,
            tooltip: 'Modifier la note',
            icon: const Icon(Icons.edit_outlined),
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
                height: 320,
                child: Stack(
                  children: [
                    FlutterMap(
                      mapController: _mapController,
                      options: MapOptions(
                        initialCenter: center,
                        initialZoom: 13,
                        interactionOptions: _navigating
                            ? const InteractionOptions(
                                flags: InteractiveFlag.none,
                              )
                            : const InteractionOptions(),
                      ),
                      children: [
                        BaseTileLayer(style: _style),
                        if (points.length > 1)
                          PolylineLayer(
                            polylines: [
                              Polyline(
                                points: points,
                                color: Color(_itinerary.type.colorValue),
                                strokeWidth: 4,
                              ),
                            ],
                          ),
                        if (markers.isNotEmpty) MarkerLayer(markers: markers),
                        MapAttribution(style: _style),
                      ],
                    ),
                    Positioned(
                      top: 8,
                      right: 8,
                      child: MapStyleButton(
                        style: _style,
                        onChanged: (style) => setState(() => _style = style),
                      ),
                    ),
                    if (_navigating)
                      Positioned(
                        top: 8,
                        left: 8,
                        right: 8,
                        child: Center(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.green.shade900.withValues(
                                alpha: 0.85,
                              ),
                              borderRadius: BorderRadius.circular(100),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.navigation,
                                  size: 14,
                                  color: Colors.white,
                                ),
                                const SizedBox(width: 6),
                                const Text(
                                  'Mode navigation : suivi GPS actif',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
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
                          avatar: Text(_itinerary.type.emoji),
                          label: Text(_itinerary.type.label),
                        ),
                        if (_itinerary.type.isOffRoad) ...[
                          const SizedBox(width: 8),
                          const Chip(label: Text('OFF-ROAD')),
                        ],
                        if (_itinerary.isLoop) ...[
                          const SizedBox(width: 8),
                          const Chip(
                            avatar: Icon(Icons.loop, size: 16),
                            label: Text('Boucle'),
                          ),
                        ],
                        if (_itinerary.type.isTransit) ...[
                          const SizedBox(width: 8),
                          const Chip(label: Text('HORAIRES NON INCLUS')),
                        ],
                      ],
                    ),
                    const SizedBox(height: 12),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        child: Row(
                          children: [
                            _Stat(
                              icon: Icons.straighten,
                              value: Geo.formatDistance(
                                _itinerary.distanceMeters,
                              ),
                              label: 'Distance',
                            ),
                            _Stat(
                              icon: Icons.timer_outlined,
                              value: Geo.formatDuration(_itinerary.duration),
                              label: 'Durée',
                            ),
                            _Stat(
                              icon: Icons.gps_fixed,
                              value: '${_itinerary.points.length}',
                              label: 'Points',
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    _InfoRow(
                      icon: Icons.calendar_today_outlined,
                      label: 'Début',
                      value: dateFormat.format(_itinerary.startedAt),
                    ),
                    const SizedBox(height: 8),
                    _InfoRow(
                      icon: Icons.flag_outlined,
                      label: 'Fin',
                      value: _itinerary.endedAt == null
                          ? 'En cours'
                          : dateFormat.format(_itinerary.endedAt!),
                    ),
                    if (_itinerary.type.isTransit) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.blue.shade50,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          'Le tracé suit les routes. Les horaires de bus et de '
                          'train ne sont pas fournis : vérifiez-les auprès du '
                          'transporteur.',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                    ],
                    if (_itinerary.note.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      Text(
                        'Note',
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      const SizedBox(height: 6),
                      Text(_itinerary.note),
                    ],
                    if (_itinerary.instructions.isNotEmpty) ...[
                      const SizedBox(height: 20),
                      Text(
                        'Feuille de route',
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      const SizedBox(height: 8),
                      for (var i = 0; i < _itinerary.instructions.length; i++)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              CircleAvatar(
                                radius: 12,
                                backgroundColor: Theme.of(context)
                                    .colorScheme
                                    .primaryContainer,
                                child: Text(
                                  '${i + 1}',
                                  style: const TextStyle(fontSize: 10),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      _itinerary.instructions[i].instruction,
                                    ),
                                    if (_itinerary
                                            .instructions[i]
                                            .distanceMeters >
                                        0)
                                      Text(
                                        Geo.formatDistance(
                                          _itinerary
                                              .instructions[i]
                                              .distanceMeters,
                                        ),
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall,
                                      ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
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

class _Stat extends StatelessWidget {
  const _Stat({required this.icon, required this.value, required this.label});

  final IconData icon;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          Icon(icon, color: Theme.of(context).colorScheme.primary, size: 22),
          const SizedBox(height: 6),
          Text(
            value,
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 2),
          Text(label, style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
  });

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
