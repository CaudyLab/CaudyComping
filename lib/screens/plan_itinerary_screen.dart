import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../models/itinerary.dart';
import '../providers/app_state.dart';
import '../services/location_service.dart';
import '../services/routing_service.dart';
import '../utils/geo.dart';
import '../utils/map_tiles.dart';
import 'itinerary_detail_screen.dart';

/// Création d'un itinéraire en plaçant des étapes sur la carte.
///
/// Le tracé suit le réseau (piéton, vélo, routier) selon le mode choisi, ou
/// relie directement les étapes pour l'off-road et le mode libre.
class PlanItineraryScreen extends StatefulWidget {
  const PlanItineraryScreen({
    super.key,
    this.initialType = ItineraryType.randonnee,
  });

  final ItineraryType initialType;

  @override
  State<PlanItineraryScreen> createState() => _PlanItineraryScreenState();
}

class _PlanItineraryScreenState extends State<PlanItineraryScreen> {
  final MapController _mapController = MapController();
  final TextEditingController _nameController = TextEditingController();
  final RoutingService _routing = const RoutingService();

  late ItineraryType _type;
  MapStyle _style = MapStyle.plan;
  LatLng _center = const LatLng(46.6, 2.4);

  final List<LatLng> _waypoints = <LatLng>[];
  List<LatLng> _route = <LatLng>[];
  bool _routed = false;
  bool _computing = false;
  bool _saving = false;
  String? _error;
  int _requestId = 0;

  @override
  void initState() {
    super.initState();
    _type = widget.initialType;
    _locate();
  }

  @override
  void dispose() {
    _mapController.dispose();
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _locate() async {
    final position = await context.read<LocationService>().currentPosition();
    if (!mounted || position == null) return;
    setState(() {
      _center = LatLng(position.latitude, position.longitude);
    });
    _mapController.move(_center, 13);
  }

  double get _distanceMeters {
    var total = 0.0;
    for (var i = 1; i < _route.length; i++) {
      total += Geo.distanceMeters(
        _route[i - 1].latitude,
        _route[i - 1].longitude,
        _route[i].latitude,
        _route[i].longitude,
      );
    }
    return total;
  }

  Duration get _estimatedDuration {
    if (_distanceMeters <= 0) return Duration.zero;
    final metersPerSecond = _type.estimatedSpeedKmh * 1000 / 3600;
    return Duration(seconds: (_distanceMeters / metersPerSecond).round());
  }

  Future<void> _refreshRoute() async {
    final requestId = ++_requestId;
    if (_waypoints.length < 2 || !_routing.usesRouting(_type)) {
      setState(() {
        _route = List<LatLng>.of(_waypoints);
        _routed = false;
        _computing = false;
        _error = null;
      });
      return;
    }

    setState(() {
      _computing = true;
      _error = null;
    });
    final result = await _routing.route(
      type: _type,
      waypoints: List<LatLng>.of(_waypoints),
    );
    if (!mounted || requestId != _requestId) return;
    setState(() {
      _route = result.points;
      _routed = result.routed;
      _computing = false;
      if (!result.routed) {
        _error =
            'Routage indisponible : les étapes sont reliées en ligne '
            'directe. Vérifiez votre connexion.';
      }
    });
  }

  void _addWaypoint(LatLng point) {
    setState(() => _waypoints.add(point));
    _refreshRoute();
  }

  void _undo() {
    if (_waypoints.isEmpty) return;
    setState(() => _waypoints.removeLast());
    _refreshRoute();
  }

  void _clear() {
    if (_waypoints.isEmpty) return;
    setState(() => _waypoints.clear());
    _refreshRoute();
  }

  Future<void> _changeType(ItineraryType type) async {
    if (type == _type) return;
    setState(() => _type = type);
    await _refreshRoute();
  }

  Future<void> _save() async {
    if (_route.length < 2) {
      setState(() {
        _error = 'Ajoutez au moins deux étapes sur la carte.';
      });
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final itinerary = await context.read<ItinerariesProvider>().createPlanned(
        name: _nameController.text,
        type: _type,
        points: _route,
        note: _routed
            ? 'Itinéraire ${_type.label.toLowerCase()} calculé sur le '
                  'réseau.'
            : '',
      );
      if (!mounted) return;
      Navigator.pushReplacement<void, void>(
        context,
        MaterialPageRoute<void>(
          builder: (_) => ItineraryDetailScreen(itinerary: itinerary),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'Impossible d\'enregistrer le trajet : $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final waypointMarkers = <Marker>[
      for (var i = 0; i < _waypoints.length; i++)
        Marker(
          point: _waypoints[i],
          width: 30,
          height: 30,
          child: Container(
            decoration: BoxDecoration(
              color: Color(_type.colorValue),
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 2),
              boxShadow: const [
                BoxShadow(color: Color(0x55000000), blurRadius: 4),
              ],
            ),
            alignment: Alignment.center,
            child: i == 0
                ? const Icon(Icons.play_arrow, color: Colors.white, size: 16)
                : Text(
                    '${i + 1}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                    ),
                  ),
          ),
        ),
    ];

    return Scaffold(
      appBar: AppBar(title: const Text('Planifier un trajet')),
      body: Column(
        children: [
          Expanded(
            child: Stack(
              children: [
                FlutterMap(
                  mapController: _mapController,
                  options: MapOptions(
                    initialCenter: _center,
                    initialZoom: 12,
                    minZoom: 3,
                    maxZoom: 19,
                    onTap: (_, point) => _addWaypoint(point),
                  ),
                  children: [
                    BaseTileLayer(style: _style),
                    if (_route.length > 1)
                      PolylineLayer(
                        polylines: [
                          Polyline(
                            points: _route,
                            color: Colors.white.withValues(alpha: 0.85),
                            strokeWidth: 8,
                          ),
                          Polyline(
                            points: _route,
                            color: Color(_type.colorValue),
                            strokeWidth: 4.5,
                          ),
                        ],
                      ),
                    if (waypointMarkers.isNotEmpty)
                      MarkerLayer(markers: waypointMarkers),
                    MapAttribution(style: _style),
                  ],
                ),
                Positioned(
                  top: 12,
                  right: 12,
                  child: MapStyleButton(
                    style: _style,
                    onChanged: (style) => setState(() => _style = style),
                  ),
                ),
                Positioned(
                  top: 12,
                  left: 12,
                  child: Card(
                    margin: EdgeInsets.zero,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.touch_app_outlined,
                            size: 16,
                            color: theme.colorScheme.primary,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Touchez la carte',
                            style: theme.textTheme.labelMedium,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Material(
            elevation: 12,
            color: theme.colorScheme.surface,
            child: SafeArea(
              top: false,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 340),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Mode de transport',
                              style: theme.textTheme.titleSmall,
                            ),
                          ),
                          if (_computing)
                            const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            for (final type in ItineraryType.values) ...[
                              ChoiceChip(
                                label: Text('${type.emoji} ${type.label}'),
                                selected: _type == type,
                                onSelected: (_) => _changeType(type),
                              ),
                              const SizedBox(width: 8),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _nameController,
                        textInputAction: TextInputAction.done,
                        decoration: const InputDecoration(
                          labelText: 'Nom du trajet (facultatif)',
                          prefixIcon: Icon(Icons.edit_outlined),
                          isDense: true,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          _Metric(
                            icon: Icons.straighten,
                            value: Geo.formatDistance(_distanceMeters),
                            label: 'Distance',
                          ),
                          _Metric(
                            icon: Icons.schedule,
                            value: Geo.formatDuration(_estimatedDuration),
                            label: 'Durée est.',
                          ),
                          _Metric(
                            icon: Icons.place_outlined,
                            value: '${_waypoints.length}',
                            label: 'Étapes',
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        _type.routingLabel,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall,
                      ),
                      if (_error != null) ...[
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: Colors.orange.shade100,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.warning_amber_outlined,
                                color: Colors.orange,
                                size: 18,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  _error!,
                                  style: theme.textTheme.bodySmall,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: _waypoints.isEmpty ? null : _undo,
                              icon: const Icon(Icons.undo, size: 18),
                              label: const Text('Annuler'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: _waypoints.isEmpty ? null : _clear,
                              icon: const Icon(Icons.layers_clear, size: 18),
                              label: const Text('Effacer'),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      FilledButton.icon(
                        onPressed: _saving || _computing ? null : _save,
                        icon: _saving
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.save_outlined),
                        label: Text(
                          _saving
                              ? 'Enregistrement...'
                              : 'Enregistrer le trajet',
                        ),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(48),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric({required this.icon, required this.value, required this.label});

  final IconData icon;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          Icon(icon, size: 18, color: Theme.of(context).colorScheme.primary),
          const SizedBox(height: 4),
          Text(
            value,
            textAlign: TextAlign.center,
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
          ),
          Text(label, style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
    );
  }
}
