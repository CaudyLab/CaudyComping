import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../models/offline_region.dart';
import '../providers/offline_maps_provider.dart';
import '../services/location_service.dart';
import '../services/offline_maps.dart';
import '../utils/map_tiles.dart';

/// Téléchargement d'une zone de carte pour un usage sans connexion.
///
/// L'utilisateur choisit la zone visible ou un rayon autour de sa position,
/// puis les fonds (plan, satellite) et la plage de zooms. Les tuiles sont
/// enregistrées dans le cache disque partagé par tous les écrans de carte.
class OfflineMapsScreen extends StatefulWidget {
  const OfflineMapsScreen({super.key});

  @override
  State<OfflineMapsScreen> createState() => _OfflineMapsScreenState();
}

class _OfflineMapsScreenState extends State<OfflineMapsScreen> {
  final MapController _mapController = MapController();
  final TextEditingController _nameController = TextEditingController();
  final Uuid _uuid = const Uuid();
  static const OfflineMapService _service = OfflineMapService();

  LatLng _center = const LatLng(46.6, 2.4);
  MapStyle _previewStyle = MapStyle.plan;
  LatLngBounds? _selection;
  RangeValues _zoomRange = const RangeValues(12, 16);
  bool _includePlan = true;
  bool _includeSatellite = true;
  double _radiusKm = 2;

  bool _downloading = false;
  bool _cancelRequested = false;
  OfflineDownloadProgress? _progress;
  String? _error;
  String? _status;

  Set<MapStyle> get _styles => {
        if (_includePlan) MapStyle.plan,
        if (_includeSatellite) MapStyle.satellite,
      };

  TileEstimate get _estimate {
    final selection = _selection;
    if (selection == null || _styles.isEmpty) {
      return const TileEstimate(tileCount: 0, estimatedBytes: 0);
    }
    return _service.estimate(
      bounds: selection,
      minZoom: _zoomRange.start.round(),
      maxZoom: _zoomRange.end.round(),
      styles: _styles,
    );
  }

  bool get _withinLimit =>
      _estimate.tileCount > 0 &&
      _estimate.tileCount <= OfflineMapService.maxTiles;

  @override
  void initState() {
    super.initState();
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
  }

  void _onMapReady() {
    if (_selection != null) return;
    try {
      final bounds = _mapController.camera.visibleBounds;
      setState(() => _selection = bounds);
    } catch (_) {
      // La carte n'est pas encore prête : l'utilisateur choisira la zone.
    }
  }

  void _useVisibleZone() {
    try {
      final bounds = _mapController.camera.visibleBounds;
      setState(() {
        _selection = bounds;
        _error = null;
        _status = null;
      });
    } catch (_) {
      setState(() => _error = 'Impossible de lire la zone visible.');
    }
  }

  Future<void> _useRadius() async {
    LatLng center;
    try {
      center = _mapController.camera.center;
    } catch (_) {
      center = _center;
    }
    final position = await context.read<LocationService>().currentPosition();
    if (position != null) {
      center = LatLng(position.latitude, position.longitude);
    }
    if (!mounted) return;
    final bounds = _boundsAround(center, _radiusKm);
    setState(() {
      _selection = bounds;
      _center = center;
      _error = null;
      _status = null;
    });
    try {
      _mapController.fitCamera(
        CameraFit.bounds(bounds: bounds, padding: const EdgeInsets.all(24)),
      );
    } catch (_) {
      // Carte non prête : la sélection reste valable.
    }
  }

  LatLngBounds _boundsAround(LatLng center, double radiusKm) {
    final latDelta = radiusKm / 111.0;
    final cosine = math.cos(center.latitude * math.pi / 180).abs();
    final lonDelta = radiusKm / (111.0 * (cosine < 0.2 ? 0.2 : cosine));
    return LatLngBounds(
      LatLng(center.latitude - latDelta, center.longitude - lonDelta),
      LatLng(center.latitude + latDelta, center.longitude + lonDelta),
    );
  }

  Future<void> _download() async {
    final selection = _selection;
    if (selection == null || _styles.isEmpty) return;
    final estimate = _estimate;
    if (estimate.tileCount > OfflineMapService.maxTiles) {
      setState(() {
        _error = 'Zone trop grande : ${estimate.tileCount} tuiles. '
            'Réduisez la zone ou la plage de zooms.';
      });
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Télécharger cette zone ?'),
        content: Text(
          '${estimate.tileCount} tuiles • ${_formatBytes(estimate.estimatedBytes)} '
          'environ.\n\n'
          'Les tuiles sont mises en cache pour un usage hors-ligne. '
          'Le téléchargement respecte les serveurs publics : il peut prendre '
          'plusieurs minutes.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Télécharger'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() {
      _downloading = true;
      _cancelRequested = false;
      _progress = null;
      _error = null;
      _status = null;
    });

    final provider = context.read<OfflineMapsProvider>();
    var lastUpdate = 0;
    try {
      final result = await _service.download(
        bounds: selection,
        minZoom: _zoomRange.start.round(),
        maxZoom: _zoomRange.end.round(),
        styles: _styles,
        isCancelled: () => _cancelRequested,
        onProgress: (progress) {
          if (!mounted) return;
          final now = DateTime.now().millisecondsSinceEpoch;
          if (progress.completed < progress.total && now - lastUpdate < 250) {
            return;
          }
          lastUpdate = now;
          setState(() => _progress = progress);
        },
      );
      if (!mounted) return;

      if (result.cancelled) {
        setState(() {
          _downloading = false;
          _status = 'Téléchargement interrompu. Les tuiles déjà reçues '
              'restent disponibles dans le cache.';
          _progress = null;
        });
        return;
      }

      final now = DateTime.now();
      final region = OfflineRegion(
        id: _uuid.v4(),
        name: _nameController.text.trim().isEmpty
            ? 'Zone du ${_formatDate(now)}'
            : _nameController.text.trim(),
        south: selection.south,
        west: selection.west,
        north: selection.north,
        east: selection.east,
        minZoom: _zoomRange.start.round(),
        maxZoom: _zoomRange.end.round(),
        includesPlan: _includePlan,
        includesSatellite: _includeSatellite,
        tileCount: result.completed,
        bytes: result.bytes,
        createdAt: now,
      );
      await provider.add(region);
      if (!mounted) return;
      setState(() {
        _downloading = false;
        _progress = null;
        _status = 'Carte enregistrée : ${_formatBytes(result.bytes)}.';
        _nameController.clear();
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _downloading = false;
        _progress = null;
        _error = 'Téléchargement impossible : $e';
      });
    }
  }

  Future<void> _deleteRegion(OfflineRegion region) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Supprimer cette carte ?'),
        content: Text(
          '« ${region.name} » et ses tuiles seront supprimées de l\'appareil.',
        ),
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
    if (confirmed != true || !mounted) return;
    final provider = context.read<OfflineMapsProvider>();
    try {
      await provider.remove(region);
      if (!mounted) return;
      setState(() => _status = 'Carte « ${region.name} » supprimée.');
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'Suppression impossible : $e');
    }
  }

  void _showRegion(OfflineRegion region) {
    setState(() {
      _selection = region.bounds;
      _zoomRange = RangeValues(
        region.minZoom.toDouble(),
        region.maxZoom.toDouble(),
      );
      _includePlan = region.includesPlan;
      _includeSatellite = region.includesSatellite;
      _center = region.bounds.center;
    });
    try {
      _mapController.fitCamera(
        CameraFit.bounds(
          bounds: region.bounds,
          padding: const EdgeInsets.all(24),
        ),
      );
    } catch (_) {
      // Carte non prête : la zone reste sélectionnée.
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final regions = context.watch<OfflineMapsProvider>();
    final estimate = _estimate;
    final totalBytes =
        regions.regions.fold<int>(0, (total, region) => total + region.bytes);

    return Scaffold(
      appBar: AppBar(title: const Text('Cartes hors-ligne')),
      body: SafeArea(
        child: Column(
          children: [
            SizedBox(
              height: 230,
              child: Stack(
                children: [
                  FlutterMap(
                    mapController: _mapController,
                    options: MapOptions(
                      initialCenter: _center,
                      initialZoom: 12,
                      minZoom: 3,
                      maxZoom: 19,
                      onMapReady: _onMapReady,
                    ),
                    children: [
                      BaseTileLayer(style: _previewStyle),
                      if (_selection != null)
                        PolygonLayer(
                          polygons: [
                            Polygon(
                              points: [
                                _selection!.northWest,
                                _selection!.northEast,
                                _selection!.southEast,
                                _selection!.southWest,
                              ],
                              color: theme.colorScheme.primary.withValues(
                                alpha: 0.14,
                              ),
                              borderColor: theme.colorScheme.primary,
                              borderStrokeWidth: 2,
                            ),
                          ],
                        ),
                      MapAttribution(style: _previewStyle),
                    ],
                  ),
                  Positioned(
                    top: 8,
                    right: 8,
                    child: MapStyleButton(
                      style: _previewStyle,
                      onChanged: (style) =>
                          setState(() => _previewStyle = style),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                children: [
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text('Zone à télécharger',
                              style: theme.textTheme.titleSmall),
                          const SizedBox(height: 6),
                          Text(
                            _selection == null
                                ? 'Déplacez la carte, puis choisissez la zone '
                                    'visible ou un rayon autour de vous.'
                                : _boundsLabel(_selection!),
                            style: theme.textTheme.bodySmall,
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: _useVisibleZone,
                                  icon: const Icon(Icons.crop_free, size: 18),
                                  label: const Text('Zone visible'),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: _useRadius,
                                  icon: const Icon(
                                    Icons.my_location,
                                    size: 18,
                                  ),
                                  label: const Text('Autour de moi'),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              Text('Rayon', style: theme.textTheme.bodySmall),
                              const SizedBox(width: 8),
                              DropdownButton<double>(
                                value: _radiusKm,
                                isDense: true,
                                items: const [
                                  DropdownMenuItem(value: 1, child: Text('1 km')),
                                  DropdownMenuItem(value: 2, child: Text('2 km')),
                                  DropdownMenuItem(value: 5, child: Text('5 km')),
                                  DropdownMenuItem(
                                    value: 10,
                                    child: Text('10 km'),
                                  ),
                                ],
                                onChanged: (value) {
                                  if (value == null) return;
                                  setState(() => _radiusKm = value);
                                },
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text('Niveau de détail', style: theme.textTheme.titleSmall),
                  RangeSlider(
                    values: _zoomRange,
                    min: 10,
                    max: 18,
                    divisions: 8,
                    labels: RangeLabels(
                      'z${_zoomRange.start.round()}',
                      'z${_zoomRange.end.round()}',
                    ),
                    onChanged: (values) => setState(() => _zoomRange = values),
                  ),
                  Text(
                    'Plus la plage est large, plus le téléchargement est gros. '
                    'z12–z16 suffit pour se repérer et marcher.',
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: 12),
                  Text('Fonds de carte', style: theme.textTheme.titleSmall),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    value: _includePlan,
                    onChanged: (value) => setState(
                      () => _includePlan = value ?? false,
                    ),
                    title: const Text('Plan (OpenStreetMap)'),
                    subtitle: const Text('Rues, chemins, sentiers'),
                  ),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    value: _includeSatellite,
                    onChanged: (value) => setState(
                      () => _includeSatellite = value ?? false,
                    ),
                    title: const Text('Satellite (Esri)'),
                    subtitle: const Text('Photo aérienne du terrain'),
                  ),
                  const SizedBox(height: 8),
                  Card(
                    color: _withinLimit || _selection == null
                        ? null
                        : theme.colorScheme.errorContainer,
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Icon(
                                Icons.calculate_outlined,
                                size: 20,
                                color: theme.colorScheme.primary,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  '${estimate.tileCount} tuiles',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                              Text(
                                '≈ ${_formatBytes(estimate.estimatedBytes)}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            _selection == null
                                ? 'Choisissez une zone pour voir l\'estimation.'
                                : !_withinLimit
                                    ? 'Trop de tuiles (maximum '
                                        '${OfflineMapService.maxTiles}). '
                                        'Réduisez la zone ou les zooms.'
                                    : 'Estimation indicative ; la taille réelle '
                                        'dépend des images reçues.',
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _nameController,
                    textInputAction: TextInputAction.done,
                    decoration: const InputDecoration(
                      labelText: 'Nom de la zone (facultatif)',
                      prefixIcon: Icon(Icons.edit_outlined),
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: _downloading || !_withinLimit
                        ? null
                        : _download,
                    icon: _downloading
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.download),
                    label: Text(
                      _downloading
                          ? 'Téléchargement...'
                          : 'Télécharger la zone',
                    ),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                    ),
                  ),
                  if (_downloading) ...[
                    const SizedBox(height: 10),
                    LinearProgressIndicator(
                      value: _progress?.fraction,
                      minHeight: 6,
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${_progress?.completed ?? 0} / '
                            '${_progress?.total ?? estimate.tileCount} tuiles '
                            '• ${_formatBytes(_progress?.bytes ?? 0)}',
                            style: theme.textTheme.bodySmall,
                          ),
                        ),
                        TextButton(
                          onPressed: () => _cancelRequested = true,
                          child: const Text('Annuler'),
                        ),
                      ],
                    ),
                  ],
                  if (_status != null) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.green.shade50,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        _status!,
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                  ],
                  if (_error != null) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.orange.shade100,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        _error!,
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                  ],
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Cartes enregistrées',
                          style: theme.textTheme.titleSmall,
                        ),
                      ),
                      if (regions.regions.isNotEmpty)
                        Text(
                          _formatBytes(totalBytes),
                          style: theme.textTheme.bodySmall,
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  if (regions.loading)
                    const Padding(
                      padding: EdgeInsets.all(16),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (regions.regions.isEmpty)
                    Text(
                      'Aucune carte téléchargée pour le moment.',
                      style: theme.textTheme.bodySmall,
                    )
                  else
                    for (final region in regions.regions)
                      Card(
                        child: ListTile(
                          onTap: () => _showRegion(region),
                          leading: const CircleAvatar(
                            child: Icon(Icons.offline_pin),
                          ),
                          title: Text(region.name),
                          subtitle: Text(
                            '${region.stylesLabel} • ${region.zoomsLabel}\n'
                            '${_formatBytes(region.bytes)} • '
                            '${region.tileCount} tuiles',
                          ),
                          isThreeLine: true,
                          trailing: IconButton(
                            tooltip: 'Supprimer la carte',
                            onPressed: () => _deleteRegion(region),
                            icon: const Icon(Icons.delete_outline),
                          ),
                        ),
                      ),
                  const SizedBox(height: 12),
                  Text(
                    'Les cartes restent sur votre téléphone. Les tuiles déjà '
                    'consultées en ligne sont aussi conservées automatiquement.',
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

  String _boundsLabel(LatLngBounds bounds) {
    return 'Sud ${bounds.south.toStringAsFixed(3)} · '
        'Ouest ${bounds.west.toStringAsFixed(3)}\n'
        'Nord ${bounds.north.toStringAsFixed(3)} · '
        'Est ${bounds.east.toStringAsFixed(3)}';
  }

  static String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes o';
    final kilo = bytes / 1024;
    if (kilo < 1024) return '${kilo.toStringAsFixed(kilo < 10 ? 1 : 0)} ko';
    final mega = kilo / 1024;
    return '${mega.toStringAsFixed(mega < 10 ? 1 : 0)} Mo';
  }

  static String _formatDate(DateTime date) {
    final day = date.day.toString().padLeft(2, '0');
    final month = date.month.toString().padLeft(2, '0');
    return '$day/$month';
  }
}
