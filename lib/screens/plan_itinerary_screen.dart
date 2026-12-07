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
import '../utils/route_optimizer.dart';
import 'itinerary_detail_screen.dart';

/// Création d'un itinéraire en plaçant des étapes sur la carte.
///
/// Le tracé suit le réseau (piéton, vélo, routier, transport, 4x4) selon le
/// mode choisi. Le 4x4 emprunte les routes et pistes carrossables ; seul le
/// mode libre relie directement les étapes.
/// Une boucle revient au départ et son ordre peut être optimisé.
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
  List<RouteInstruction> _instructions = const [];
  bool _routed = false;
  bool _loop = false;
  bool _optimized = false;
  bool _computing = false;
  bool _saving = false;
  String? _error;
  String? _notice;
  double _routeDistance = 0;
  Duration _routeDuration = Duration.zero;
  int _requestId = 0;
  int? _movingWaypointIndex;
  bool _fullScreenMap = false;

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
    final me = LatLng(position.latitude, position.longitude);
    setState(() {
      _center = me;
      // Premier point = position GPS par défaut (modifiable).
      if (_waypoints.isEmpty) {
        _waypoints.add(me);
      }
    });
    _mapController.move(_center, 13);
    if (_waypoints.length >= 2) _refreshRoute();
  }

  Future<void> _useMyPositionAsStart() async {
    final position = await context.read<LocationService>().currentPosition();
    if (!mounted) return;
    if (position == null) {
      setState(() => _error = 'Position GPS indisponible.');
      return;
    }
    final me = LatLng(position.latitude, position.longitude);
    setState(() {
      if (_waypoints.isEmpty) {
        _waypoints.add(me);
      } else {
        _waypoints[0] = me;
      }
      _optimized = false;
      _notice = 'Point de départ mis à jour sur votre position.';
      _error = null;
    });
    _mapController.move(me, _mapController.camera.zoom);
    _refreshRoute();
  }

  /// Étapes envoyées au moteur : on referme la boucle sur le départ.
  List<LatLng> get _requestWaypoints {
    if (_loop && _waypoints.length >= 2) {
      return [..._waypoints, _waypoints.first];
    }
    return List<LatLng>.of(_waypoints);
  }

  double _geometryDistance(List<LatLng> points) {
    var total = 0.0;
    for (var i = 1; i < points.length; i++) {
      total += Geo.distanceMeters(
        points[i - 1].latitude,
        points[i - 1].longitude,
        points[i].latitude,
        points[i].longitude,
      );
    }
    return total;
  }

  double get _distanceMeters {
    if (_routed && _routeDistance > 0) return _routeDistance;
    return _geometryDistance(_route);
  }

  Duration get _estimatedDuration {
    final distance = _distanceMeters;
    if (distance <= 0) return Duration.zero;
    final metersPerSecond = _type.estimatedSpeedKmh * 1000 / 3600;
    return Duration(seconds: (distance / metersPerSecond).round());
  }

  Duration get _displayDuration {
    // Le moteur routier roule à vitesse « voiture » : sur une piste, on garde
    // l'estimation 4x4 plus réaliste.
    if (_type.isOffRoad) return _estimatedDuration;
    if (_routed && _routeDuration > Duration.zero) return _routeDuration;
    return _estimatedDuration;
  }

  Future<void> _refreshRoute() async {
    final requestId = ++_requestId;
    final waypoints = _requestWaypoints;
    if (waypoints.length < 2 || !_routing.usesRouting(_type)) {
      setState(() {
        _route = waypoints;
        _routed = false;
        _computing = false;
        _error = null;
        _instructions = const [];
        _routeDuration = Duration.zero;
        _routeDistance = 0;
      });
      return;
    }

    setState(() {
      _computing = true;
      _error = null;
    });
    final result = await _routing.route(type: _type, waypoints: waypoints);
    if (!mounted || requestId != _requestId) return;
    setState(() {
      _route = result.points;
      _routed = result.routed;
      _computing = false;
      _instructions = result.instructions;
      _routeDuration = result.duration;
      _routeDistance = result.distanceMeters;
      if (!result.routed) {
        _error =
            'Routage indisponible : les étapes sont reliées en ligne '
            'directe. Vérifiez votre connexion.';
      }
    });
  }

  void _addWaypoint(LatLng point) {
    setState(() {
      if (_movingWaypointIndex != null) {
        final idx = _movingWaypointIndex!;
        if (idx >= 0 && idx < _waypoints.length) {
          _waypoints[idx] = point;
          _notice = idx == 0
              ? 'Point de départ déplacé.'
              : 'Étape  déplacée.';
        }
        _movingWaypointIndex = null;
      } else {
        _waypoints.add(point);
        _notice = null;
      }
      _optimized = false;
      _error = null;
    });
    _refreshRoute();
  }

  void _undo() {
    if (_waypoints.isEmpty) return;
    setState(() {
      _waypoints.removeLast();
      _optimized = false;
      _notice = null;
    });
    _refreshRoute();
  }

  void _clear() {
    if (_waypoints.isEmpty) return;
    setState(() {
      _waypoints.clear();
      _optimized = false;
      _notice = null;
    });
    _refreshRoute();
  }

  Future<void> _changeType(ItineraryType type) async {
    if (type == _type) return;
    setState(() => _type = type);
    await _refreshRoute();
  }

  Future<void> _setLoop(bool value) async {
    setState(() {
      _loop = value;
      _optimized = false;
      _notice = null;
    });
    await _refreshRoute();
  }

  Future<void> _optimizeOrder() async {
    if (_waypoints.length < 3) {
      setState(() {
        _error =
            'Ajoutez au moins trois étapes pour optimiser l\'ordre du trajet.';
      });
      return;
    }
    final before = RouteOptimizer.tourLength(_waypoints, loop: _loop);
    final optimized = RouteOptimizer.optimise(_waypoints, loop: _loop);
    final after = RouteOptimizer.tourLength(optimized, loop: _loop);
    setState(() {
      _waypoints
        ..clear()
        ..addAll(optimized);
      _optimized = true;
      _error = null;
      _notice = after + 0.5 < before
          ? 'Ordre optimisé : ${Geo.formatDistance(before)} → '
                '${Geo.formatDistance(after)}.'
          : 'L\'ordre actuel est déjà le plus court.';
    });
    await _refreshRoute();
  }

  Future<void> _save() async {
    if (_route.length < 2) {
      setState(() {
        _error = _loop && _waypoints.length < 2
            ? 'Une boucle nécessite au moins deux étapes.'
            : 'Ajoutez au moins deux étapes sur la carte.';
      });
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final noteParts = <String>[
        if (_routed)
          _type.isOffRoad
              ? 'Tracé 4x4 sur routes et pistes carrossables.'
              : 'Itinéraire ${_type.label.toLowerCase()} calculé sur le réseau.',
        if (_loop) 'Boucle : retour au point de départ.',
        if (_optimized) 'Ordre des étapes optimisé.',
        if (_type.isTransit) 'Horaires bus/train non inclus.',
      ];
      final itinerary = await context.read<ItinerariesProvider>().createPlanned(
        name: _nameController.text,
        type: _type,
        points: _route,
        note: noteParts.join(' '),
        instructions: _routed ? _instructions : const [],
        isLoop: _loop,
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

  void _showInstructions() {
    if (_instructions.isEmpty) return;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) => SafeArea(
        child: FractionallySizedBox(
          heightFactor: 0.7,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                child: Text(
                  'Feuille de route',
                  style: Theme.of(sheetContext).textTheme.titleMedium,
                ),
              ),
              Expanded(
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  itemCount: _instructions.length,
                  separatorBuilder: (_, _) => const Divider(height: 10),
                  itemBuilder: (context, index) {
                    final step = _instructions[index];
                    final details = <String>[
                      if (step.distanceMeters > 0)
                        Geo.formatDistance(step.distanceMeters),
                      if (step.duration > Duration.zero)
                        Geo.formatDuration(step.duration),
                    ];
                    return ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: CircleAvatar(
                        radius: 14,
                        backgroundColor: Theme.of(context)
                            .colorScheme
                            .primaryContainer,
                        child: Text(
                          '${index + 1}',
                          style: const TextStyle(fontSize: 11),
                        ),
                      ),
                      title: Text(step.instruction),
                      subtitle: details.isEmpty
                          ? null
                          : Text(details.join(' • ')),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final waypointMarkers = <Marker>[
      for (var i = 0; i < _waypoints.length; i++)
        Marker(
          point: _waypoints[i],
          width: 34,
          height: 34,
          child: GestureDetector(
            onLongPress: () {
              setState(() {
                _movingWaypointIndex = i;
                _notice = i == 0
                    ? 'Touchez la carte pour déplacer le point de départ.'
                    : 'Touchez la carte pour déplacer l\'étape ${i + 1}.';
              });
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              decoration: BoxDecoration(
                color: _movingWaypointIndex == i
                    ? Colors.orange
                    : Color(_type.colorValue),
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
                  child: Column(
                    children: [
                      MapStyleButton(
                        style: _style,
                        onChanged: (style) => setState(() => _style = style),
                      ),
                      const SizedBox(height: 8),
                      FloatingActionButton.small(
                        heroTag: null,
                        tooltip: _fullScreenMap
                            ? 'Quitter le plein ?cran'
                            : 'Carte plein ?cran',
                        onPressed: () =>
                            setState(() => _fullScreenMap = !_fullScreenMap),
                        child: Icon(
                          _fullScreenMap
                              ? Icons.fullscreen_exit
                              : Icons.fullscreen,
                        ),
                      ),
                    ],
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
                            'Appui: ajouter · Long: déplacer',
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
          if (!_fullScreenMap)
          Material(
            elevation: 12,
            color: theme.colorScheme.surface,
            child: SafeArea(
              top: false,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 430),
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
                            value: Geo.formatDuration(_displayDuration),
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
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              _type.routingLabel,
                              style: theme.textTheme.bodySmall,
                            ),
                          ),
                          if (_instructions.isNotEmpty)
                            TextButton.icon(
                              onPressed: _showInstructions,
                              icon: const Icon(Icons.list_alt, size: 18),
                              label: Text(
                                'Feuille de route (${_instructions.length})',
                              ),
                            ),
                        ],
                      ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        value: _loop,
                        onChanged: _setLoop,
                        secondary: const Icon(Icons.loop),
                        title: const Text('Boucle'),
                        subtitle: const Text('Revenir au point de départ'),
                      ),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: _computing ? null : _useMyPositionAsStart,
                          icon: const Icon(Icons.my_location, size: 18),
                          label: const Text('Départ = ma position GPS'),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: _waypoints.length < 3
                                  ? null
                                  : _optimizeOrder,
                              icon: const Icon(Icons.auto_awesome, size: 18),
                              label: const Text('Optimiser l\'ordre'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: _waypoints.isEmpty ? null : _undo,
                              icon: const Icon(Icons.undo, size: 18),
                              label: const Text('Annuler'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          IconButton.outlined(
                            onPressed: _waypoints.isEmpty ? null : _clear,
                            tooltip: 'Effacer les étapes',
                            icon: const Icon(Icons.layers_clear, size: 18),
                          ),
                        ],
                      ),
                      if (_type.isTransit) ...[
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: Colors.blue.shade50,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.info_outline,
                                color: Color(0xFF00838F),
                                size: 18,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Le tracé suit les routes. Les horaires de '
                                  'bus et de train ne sont pas inclus.',
                                  style: theme.textTheme.bodySmall,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      if (_notice != null) ...[
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: Colors.green.shade50,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.check_circle_outline,
                                color: Colors.green,
                                size: 18,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  _notice!,
                                  style: theme.textTheme.bodySmall,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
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
