import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../providers/app_state.dart';
import '../services/location_service.dart';
import '../utils/geo.dart';
import '../utils/map_tiles.dart';
import 'add_spot_screen.dart';
import 'import_spots_screen.dart';
import 'offline_maps_screen.dart';
import 'plan_itinerary_screen.dart';
import 'spot_detail_screen.dart';

class MapScreen extends StatefulWidget {
  const MapScreen({super.key, this.initialCenter, this.initialZoom});

  final LatLng? initialCenter;
  final double? initialZoom;

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  final MapController _mapController = MapController();

  LatLng _center = const LatLng(46.6, 2.4);
  final double _zoom = 6;
  bool _showSpots = true;
  bool _showItineraries = true;
  bool _showVisited = true;
  MapStyle _style = MapStyle.plan;

  /// Mode navigation : la carte suit en temps réel la position GPS.
  bool _followMe = false;
  StreamSubscription<Position>? _followSubscription;
  LatLng? _followTarget;
  final double _followZoom = 14;

  /// Position GPS actuelle, toujours affichée sur la carte.
  LatLng? _myPosition;
  StreamSubscription<Position>? _positionSubscription;

  @override
  void initState() {
    super.initState();
    context.read<MapFocus>().addListener(_onFocus);
    if (widget.initialCenter != null) {
      _center = widget.initialCenter!;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _mapController.move(_center, widget.initialZoom ?? 13);
      });
    } else {
      _locateMe(silent: true);
    }
    _positionSubscription = context
        .read<LocationService>()
        .positionStream()
        .listen((position) {
          if (!mounted) return;
          setState(() {
            _myPosition = LatLng(position.latitude, position.longitude);
          });
        });
  }

  @override
  void dispose() {
    context.read<MapFocus>().removeListener(_onFocus);
    _followSubscription?.cancel();
    _positionSubscription?.cancel();
    _mapController.dispose();
    super.dispose();
  }

  void _onFocus() {
    final target = context.read<MapFocus>().target;
    if (target == null || _followMe || !mounted) return;
    _mapController.move(target, 14);
  }

  Future<void> _locateMe({bool silent = false}) async {
    final position = await context.read<LocationService>().currentPosition();
    if (!mounted) return;
    if (position == null) {
      if (!silent) _snack('Position GPS indisponible pour le moment.');
      return;
    }
    final target = LatLng(position.latitude, position.longitude);
    setState(() {
      _myPosition = target;
    });
    _mapController.move(target, _zoom < 12 ? 13 : _zoom);
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  /// Active ou désactive le mode navigation : la carte suit la position GPS
  /// en temps réel (comme un mode navigation dans un GPS).
  Future<void> _toggleFollowMe() async {
    if (_followMe) {
      _followSubscription?.cancel();
      _followSubscription = null;
      if (mounted) setState(() => _followMe = false);
      return;
    }
    final position = await context.read<LocationService>().currentPosition();
    if (!mounted) return;
    if (position == null) {
      _snack('Position GPS indisponible pour le moment.');
      return;
    }
    setState(() {
      _followMe = true;
      _followTarget = LatLng(position.latitude, position.longitude);
      _center = _followTarget!;
    });
    _mapController.move(_followTarget!, _followZoom);
    _followSubscription?.cancel();
    _followSubscription = context
        .read<LocationService>()
        .positionStream()
        .listen((position) {
          if (!mounted) return;
          setState(() {
            _followTarget = LatLng(position.latitude, position.longitude);
            _center = _followTarget!;
          });
          _mapController.move(_followTarget!, _followZoom);
        });
  }

  /// Ouvre l'import de points avec la zone visible comme point de départ.
  void _importSpots() {
    Navigator.push<void>(
      context,
      MaterialPageRoute<void>(
        builder: (_) => ImportSpotsScreen(
          initialBounds: _mapController.camera.visibleBounds,
        ),
      ),
    );
  }

  void _onMapTap(LatLng point) {
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: ListTile(
          leading: const CircleAvatar(child: Icon(Icons.add_location_alt)),
          title: const Text('Ajouter un spot ici'),
          subtitle: Text(
            Geo.formatCoordinates(point.latitude, point.longitude),
          ),
          trailing: const Icon(Icons.chevron_right),
          onTap: () {
            Navigator.pop(sheetContext);
            Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (_) => AddSpotScreen(initialLocation: point),
              ),
            );
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final spots = context.watch<SpotsProvider>().spots;
    final itineraries = context.watch<ItinerariesProvider>().items;
    final tracking = context.watch<TrackingProvider>();

    final markers = <Marker>[];
    if (_showSpots || _showVisited) {
      for (final spot in spots) {
        if (spot.visitedAt == null && !_showSpots) continue;
        markers.add(
          Marker(
            point: LatLng(spot.latitude, spot.longitude),
            width: 48,
            height: 52,
            child: GestureDetector(
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => SpotDetailScreen(spot: spot),
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: Color(spot.category.colorValue),
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 2.5),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x33000000),
                          blurRadius: 6,
                          offset: Offset(0, 2),
                        ),
                      ],
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      spot.category.emoji,
                      style: const TextStyle(fontSize: 19),
                    ),
                  ),
                  if (spot.isFavorite)
                    const Icon(Icons.star, size: 13, color: Colors.amber),
                ],
              ),
            ),
          ),
        );
      }
    }

    if (_myPosition != null) {
      markers.add(
        Marker(
          point: _myPosition!,
          width: 28,
          height: 28,
          child: const CircleAvatar(
            backgroundColor: Colors.redAccent,
            child: Icon(Icons.gps_fixed, color: Colors.white, size: 16),
          ),
        ),
      );
    }

    final polylines = <Polyline>[];
    if (_showItineraries) {
      for (final itinerary in itineraries) {
        if (itinerary.points.length < 2) continue;
        polylines.add(
          Polyline(
            points: itinerary.points.map((point) => point.latLng).toList(),
            color: Color(itinerary.type.colorValue).withValues(alpha: 0.85),
            strokeWidth: 4,
          ),
        );
      }
    }
    if (tracking.isTracking && tracking.points.length > 1) {
      polylines.add(
        Polyline(
          points: tracking.points.map((point) => point.latLng).toList(),
          color: Colors.redAccent,
          strokeWidth: 5,
        ),
      );
    }

    return Stack(
      children: [
        FlutterMap(
          mapController: _mapController,
          options: MapOptions(
            initialCenter: _center,
            initialZoom: _zoom,
            minZoom: 2,
            maxZoom: 19,
            keepAlive: true,
            onTap: (_, point) => _onMapTap(point),
            interactionOptions: _followMe
                ? const InteractionOptions(flags: InteractiveFlag.none)
                : const InteractionOptions(),
          ),
          children: [
            BaseTileLayer(style: _style),
            if (polylines.isNotEmpty) PolylineLayer(polylines: polylines),
            if (markers.isNotEmpty) MarkerLayer(markers: markers),
            MapAttribution(style: _style),
          ],
        ),
        Positioned(
          top: 12,
          left: 12,
          right: 12,
          child: Wrap(
            spacing: 8,
            children: [
              FilterChip(
                label: const Text('Spots'),
                selected: _showSpots,
                showCheckmark: false,
                onSelected: (value) => setState(() => _showSpots = value),
              ),
              FilterChip(
                label: const Text('Visités'),
                selected: _showVisited,
                showCheckmark: false,
                onSelected: (value) => setState(() => _showVisited = value),
              ),
              FilterChip(
                label: const Text('Itinéraires'),
                selected: _showItineraries,
                showCheckmark: false,
                onSelected: (value) => setState(() => _showItineraries = value),
              ),
              FilterChip(
                avatar: Icon(
                  Icons.satellite_alt_outlined,
                  size: 18,
                  color: _style == MapStyle.satellite
                      ? Theme.of(context).colorScheme.primary
                      : null,
                ),
                label: const Text('Satellite'),
                selected: _style == MapStyle.satellite,
                showCheckmark: false,
                onSelected: (value) => setState(
                  () => _style = value ? MapStyle.satellite : MapStyle.plan,
                ),
              ),
            ],
          ),
        ),
        Positioned(
          right: 14,
          bottom: 28,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              FloatingActionButton.small(
                heroTag: 'plan_itinerary',
                tooltip: 'Planifier un trajet',
                onPressed: () => Navigator.push<void>(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => const PlanItineraryScreen(),
                  ),
                ),
                child: const Icon(Icons.alt_route),
              ),
              const SizedBox(height: 10),
              FloatingActionButton.small(
                heroTag: 'offline_maps',
                tooltip: 'Cartes hors-ligne',
                onPressed: () => Navigator.push<void>(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => const OfflineMapsScreen(),
                  ),
                ),
                child: const Icon(Icons.cloud_download_outlined),
              ),
              const SizedBox(height: 10),
              FloatingActionButton.small(
                heroTag: 'import_spots',
                tooltip: 'Importer des points (OSM, GPX...)',
                onPressed: _importSpots,
                child: const Icon(Icons.download_for_offline_outlined),
              ),
              const SizedBox(height: 10),
              FloatingActionButton(
                heroTag: 'follow_me',
                tooltip: _followMe
                    ? 'Arrêter le suivi GPS'
                    : 'Suivre ma position (mode navigation)',
                onPressed: _toggleFollowMe,
                child: Icon(_followMe ? Icons.navigation : Icons.my_location),
              ),
            ],
          ),
        ),
        Positioned(
          left: 14,
          bottom: 28,
          child: Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Text(
                '${spots.length} spot${spots.length > 1 ? 's' : ''} • '
                '${itineraries.length} itinéraire${itineraries.length > 1 ? 's' : ''}',
                style: Theme.of(context).textTheme.labelLarge,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
