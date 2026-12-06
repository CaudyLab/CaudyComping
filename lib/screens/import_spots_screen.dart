import 'dart:math' as math;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../models/imported_spot.dart';
import '../models/spot.dart';
import '../providers/app_state.dart';
import '../services/location_service.dart';
import '../services/spot_import_service.dart';
import '../utils/geo.dart';
import '../utils/map_tiles.dart';

enum _ImportMode { online, file }

/// Importe des points d'intérêt dans les spots enregistrés.
///
/// Deux sources : OpenStreetMap (par région, zone affichée ou rayon autour de
/// la position) et un fichier exporté par une autre application
/// (Trace 4x4, appli de camping, Google My Maps...).
class ImportSpotsScreen extends StatefulWidget {
  const ImportSpotsScreen({super.key, this.initialBounds});

  /// Zone déjà affichée sur la carte, utilisée comme point de départ.
  final LatLngBounds? initialBounds;

  @override
  State<ImportSpotsScreen> createState() => _ImportSpotsScreenState();
}

class _ImportSpotsScreenState extends State<ImportSpotsScreen> {
  final MapController _mapController = MapController();
  final TextEditingController _regionController = TextEditingController();
  static const SpotImportService _service = SpotImportService();

  _ImportMode _mode = _ImportMode.online;
  MapStyle _previewStyle = MapStyle.plan;
  late LatLng _center;
  SpotCategory _fileCategory = SpotCategory.camping;

  final Set<SpotCategory> _categories = {
    SpotCategory.camping,
    SpotCategory.bivouac,
    SpotCategory.pointEau,
  };

  double _radiusKm = 10;
  String? _regionName;
  String? _fileName;

  List<ImportedSpot> _candidates = const [];
  Set<int> _selected = <int>{};

  bool _mapReady = false;
  bool _searching = false;
  bool _readingFile = false;
  bool _importing = false;
  String? _error;
  String? _notice;

  @override
  void initState() {
    super.initState();
    _center = widget.initialBounds?.center ?? const LatLng(46.6, 2.4);
    if (widget.initialBounds == null) _locate();
  }

  @override
  void dispose() {
    _mapController.dispose();
    _regionController.dispose();
    super.dispose();
  }

  Future<void> _locate() async {
    final position = await context.read<LocationService>().currentPosition();
    if (!mounted || position == null) return;
    final point = LatLng(position.latitude, position.longitude);
    setState(() => _center = point);
    if (_mapReady) _moveTo(point, 12);
  }

  void _moveTo(LatLng point, double zoom) {
    try {
      _mapController.move(point, zoom);
    } catch (_) {
      // Carte pas encore prête : la position servira au prochain affichage.
    }
  }

  void _fitBounds(LatLngBounds bounds) {
    try {
      _mapController.fitCamera(
        CameraFit.bounds(
          bounds: bounds,
          padding: const EdgeInsets.all(24),
          maxZoom: 14,
        ),
      );
    } catch (_) {
      // Carte pas encore prête.
    }
  }

  LatLngBounds? _visibleBounds() {
    try {
      return _mapController.camera.visibleBounds;
    } catch (_) {
      return null;
    }
  }

  void _setError(String message) {
    setState(() {
      _error = message;
      _searching = false;
      _readingFile = false;
      _importing = false;
    });
  }

  // --------------------------------------------------------------- En ligne

  Future<void> _searchRegion() async {
    final query = _regionController.text.trim();
    if (query.isEmpty) {
      _setError('Saisissez une ville, un parc ou une région à rechercher.');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _searching = true;
      _error = null;
      _notice = null;
    });
    try {
      final result = await _service.findRegion(query);
      if (!mounted) return;
      if (result == null) {
        _setError('Région introuvable. Essayez un autre nom.');
        return;
      }
      setState(() {
        _regionName = result.displayName;
        _candidates = const [];
        _selected.clear();
      });
      _fitBounds(result.bounds);
      await _search(
        bounds: result.bounds,
        successMessage: result.displayName,
      );
    } on SpotImportException catch (error) {
      _setError(error.message);
    } catch (error) {
      _setError('Recherche impossible : $error');
    }
  }

  Future<void> _searchVisibleZone() async {
    final bounds = _visibleBounds();
    if (bounds == null) {
      _setError('Impossible de lire la zone affichée sur la carte.');
      return;
    }
    await _search(bounds: bounds, successMessage: 'zone affichée');
  }

  Future<void> _searchAroundMe() async {
    final position = await context.read<LocationService>().currentPosition();
    if (!mounted) return;
    if (position == null) {
      _setError('Position GPS indisponible pour le moment.');
      return;
    }
    final center = LatLng(position.latitude, position.longitude);
    final bounds = _boundsAround(center, _radiusKm);
    setState(() {
      _center = center;
      _regionName = null;
    });
    _fitBounds(bounds);
    await _search(
      bounds: bounds,
      successMessage: 'rayon de ${_radiusKm.toStringAsFixed(0)} km',
    );
  }

  Future<void> _search({
    required LatLngBounds bounds,
    String? successMessage,
  }) async {
    if (_categories.isEmpty) {
      _setError('Choisissez au moins une catégorie à importer.');
      return;
    }
    if (_approxSpanKm(bounds) > 400) {
      _setError(
        'Zone trop grande pour une seule recherche. Zoomez sur une région '
        'ou choisissez un rayon plus petit.',
      );
      return;
    }
    setState(() {
      _searching = true;
      _error = null;
      _notice = null;
      _candidates = const [];
      _selected.clear();
    });
    try {
      final result = await _service.fetchOpenStreetMap(
        bounds: bounds,
        categories: _categories,
      );
      if (!mounted) return;
      setState(() {
        _searching = false;
        _candidates = result;
        _selected = {
          for (var i = 0; i < result.length; i++) i,
        };
        _notice = result.isEmpty
            ? 'Aucun point trouvé pour cette zone et ces catégories.'
            : '${result.length} point(s) trouvé(s)'
                '${successMessage == null ? '' : ' — $successMessage'}.';
      });
      if (result.isNotEmpty) _fitBounds(_boundsOf(result));
    } on SpotImportException catch (error) {
      _setError(error.message);
    } catch (error) {
      _setError('Recherche impossible : $error');
    }
  }

  LatLngBounds _boundsAround(LatLng center, double radiusKm) {
    final latitudeDelta = radiusKm / 111.0;
    final cosine = math.cos(center.latitude * math.pi / 180).abs();
    final longitudeDelta =
        radiusKm / (111.0 * (cosine < 0.2 ? 0.2 : cosine));
    return LatLngBounds(
      LatLng(center.latitude - latitudeDelta, center.longitude - longitudeDelta),
      LatLng(center.latitude + latitudeDelta, center.longitude + longitudeDelta),
    );
  }

  double _approxSpanKm(LatLngBounds bounds) {
    final width = Geo.distanceMeters(
          bounds.south,
          bounds.west,
          bounds.south,
          bounds.east,
        ) /
        1000;
    final height = Geo.distanceMeters(
          bounds.south,
          bounds.west,
          bounds.north,
          bounds.west,
        ) /
        1000;
    return math.max(width, height);
  }

  LatLngBounds _boundsOf(List<ImportedSpot> points) {
    var south = 90.0;
    var north = -90.0;
    var west = 180.0;
    var east = -180.0;
    for (final point in points) {
      if (point.latitude < south) south = point.latitude;
      if (point.latitude > north) north = point.latitude;
      if (point.longitude < west) west = point.longitude;
      if (point.longitude > east) east = point.longitude;
    }
    if (south > north || west > east) {
      return LatLngBounds(_center, _center);
    }
    return LatLngBounds(LatLng(south, west), LatLng(north, east));
  }

  // ---------------------------------------------------------------- Fichier

  Future<void> _pickFile() async {
    setState(() {
      _readingFile = true;
      _error = null;
      _notice = null;
    });
    try {
      final file = await FilePicker.pickFile(
        dialogTitle: 'Importer des points (GPX, KML, GeoJSON ou CSV)',
      );
      if (file == null) {
        setState(() => _readingFile = false);
        return;
      }
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      final text = SpotImportService.decodeBytes(bytes);
      final parsed = _service.parseText(
        text,
        fileName: file.name,
        defaultCategory: _fileCategory,
      );
      if (!mounted) return;
      setState(() {
        _readingFile = false;
        _fileName = file.name;
        _candidates = parsed;
        _selected = {
          for (var i = 0; i < parsed.length; i++) i,
        };
        _notice =
            '${parsed.length} point(s) lu(s) dans ${file.name}.';
      });
      _fitBounds(_boundsOf(parsed));
    } on SpotImportException catch (error) {
      _setError(error.message);
    } catch (error) {
      _setError('Import impossible : $error');
    }
  }

  // ---------------------------------------------------------------- Commun

  bool _isExisting(ImportedSpot candidate, List<Spot> spots) {
    return spots.any(candidate.looksLikeSamePlace);
  }

  void _toggleCandidate(int index, bool? value) {
    setState(() {
      if (value ?? false) {
        _selected.add(index);
      } else {
        _selected.remove(index);
      }
    });
  }

  void _selectAll(bool select, List<bool> existingFlags) {
    setState(() {
      _selected = select
          ? {
              for (var i = 0; i < _candidates.length; i++)
                if (i >= existingFlags.length || !existingFlags[i]) i,
            }
          : <int>{};
    });
  }

  Future<void> _importSelected() async {
    final selected = _selected.toList()..sort();
    if (selected.isEmpty) return;
    final points = [
      for (final index in selected)
        if (index < _candidates.length) _candidates[index],
    ];
    setState(() {
      _importing = true;
      _error = null;
      _notice = null;
    });
    try {
      final summary =
          await context.read<SpotsProvider>().importSpots(points);
      if (!mounted) return;
      final importedIndexes = selected.toSet();
      setState(() {
        _importing = false;
        _candidates = [
          for (var i = 0; i < _candidates.length; i++)
            if (!importedIndexes.contains(i)) _candidates[i],
        ];
        _selected.clear();
        _notice = summary.duplicates > 0
            ? '${summary.added} spot(s) importé(s), '
                '${summary.duplicates} doublon(s) ignoré(s).'
            : '${summary.added} spot(s) importé(s).';
      });
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(_notice!)));
    } catch (error) {
      _setError('Enregistrement impossible : $error');
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final spots = context.watch<SpotsProvider>().spots;
    final selectedCount = _selected.length;
    final existingFlags = [
      for (final candidate in _candidates) _isExisting(candidate, spots),
    ];
    final markers = <Marker>[
      for (var i = 0; i < _candidates.length && i < 400; i++)
        _markerFor(i, _candidates[i], existingFlags[i]),
    ];

    return Scaffold(
      appBar: AppBar(title: const Text('Importer des spots')),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: SegmentedButton<_ImportMode>(
                segments: const [
                  ButtonSegment(
                    value: _ImportMode.online,
                    icon: Icon(Icons.public),
                    label: Text('En ligne'),
                  ),
                  ButtonSegment(
                    value: _ImportMode.file,
                    icon: Icon(Icons.upload_file),
                    label: Text('Fichier'),
                  ),
                ],
                selected: {_mode},
                onSelectionChanged: (selection) {
                  setState(() {
                    _mode = selection.first;
                    _error = null;
                    _notice = null;
                  });
                },
              ),
            ),
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: SizedBox(
                  height: 210,
                  child: Stack(
                    children: [
                      FlutterMap(
                        mapController: _mapController,
                        options: MapOptions(
                          initialCenter: _center,
                          initialZoom: 11,
                          initialCameraFit: widget.initialBounds == null
                              ? null
                              : CameraFit.bounds(
                                  bounds: widget.initialBounds!,
                                  padding: const EdgeInsets.all(16),
                                  maxZoom: 12,
                                ),
                          minZoom: 3,
                          maxZoom: 19,
                          onMapReady: () => _mapReady = true,
                        ),
                        children: [
                          BaseTileLayer(style: _previewStyle),
                          if (markers.isNotEmpty)
                            MarkerLayer(markers: markers),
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
                      if (_candidates.isNotEmpty)
                        Positioned(
                          left: 8,
                          bottom: 8,
                          child: Card(
                            margin: EdgeInsets.zero,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                              child: Text(
                                '${_candidates.length} point(s) sur la carte',
                                style: theme.textTheme.labelSmall,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                children: [
                  if (_mode == _ImportMode.online) ..._onlineControls(theme),
                  if (_mode == _ImportMode.file) ..._fileControls(theme),
                  if (_error != null) ..._messageCard(
                    theme,
                    _error!,
                    icon: Icons.warning_amber_outlined,
                    color: Colors.orange.shade100,
                    iconColor: Colors.orange.shade800,
                  ),
                  if (_notice != null) ..._messageCard(
                    theme,
                    _notice!,
                    icon: Icons.check_circle_outline,
                    color: Colors.green.shade50,
                    iconColor: Colors.green.shade700,
                  ),
                  if (_candidates.isNotEmpty)
                    ..._resultsSection(theme, existingFlags),
                ],
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton.icon(
            onPressed: _importing || selectedCount == 0
                ? null
                : _importSelected,
            icon: _importing
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.download_done),
            label: Text(
              _importing
                  ? 'Enregistrement...'
                  : selectedCount == 0
                      ? 'Importer les spots'
                      : 'Importer $selectedCount spot(s)',
            ),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(50),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _onlineControls(ThemeData theme) {
    return [
      TextField(
        controller: _regionController,
        textInputAction: TextInputAction.search,
        onSubmitted: (_) => _searchRegion(),
        decoration: InputDecoration(
          labelText: 'Rechercher une région (ville, parc, massif...)',
          prefixIcon: const Icon(Icons.travel_explore),
          suffixIcon: IconButton(
            tooltip: 'Chercher la région',
            onPressed: _searching ? null : _searchRegion,
            icon: const Icon(Icons.search),
          ),
          isDense: true,
        ),
      ),
      if (_regionName != null) ...[
        const SizedBox(height: 4),
        Text(
          _regionName!,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodySmall,
        ),
      ],
      const SizedBox(height: 10),
      FilledButton.icon(
        onPressed:
            _searching || _categories.isEmpty ? null : _searchVisibleZone,
        icon: _searching
            ? const SizedBox.square(
                dimension: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
            : const Icon(Icons.crop_free),
        label: Text(
          _searching
              ? 'Recherche sur OpenStreetMap...'
              : 'Chercher dans la zone affichée',
        ),
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(46),
        ),
      ),
      const SizedBox(height: 8),
      Row(
        children: [
          Expanded(
            child: OutlinedButton.icon(
              onPressed: _searching ? null : _searchAroundMe,
              icon: const Icon(Icons.my_location, size: 18),
              label: const Text('Autour de moi'),
            ),
          ),
          const SizedBox(width: 8),
          Text('Rayon', style: theme.textTheme.bodySmall),
          const SizedBox(width: 6),
          DropdownButton<double>(
            value: _radiusKm,
            isDense: true,
            items: const [
              DropdownMenuItem(value: 5, child: Text('5 km')),
              DropdownMenuItem(value: 10, child: Text('10 km')),
              DropdownMenuItem(value: 25, child: Text('25 km')),
              DropdownMenuItem(value: 50, child: Text('50 km')),
            ],
            onChanged: (value) {
              if (value == null) return;
              setState(() => _radiusKm = value);
            },
          ),
        ],
      ),
      const SizedBox(height: 12),
      Text('Catégories à chercher', style: theme.textTheme.titleSmall),
      const SizedBox(height: 6),
      Wrap(
        spacing: 8,
        runSpacing: 4,
        children: [
          for (final category in SpotImportService.onlineCategories)
            FilterChip(
              label: Text('${category.emoji} ${category.label}'),
              selected: _categories.contains(category),
              onSelected: (selected) {
                setState(() {
                  if (selected) {
                    _categories.add(category);
                  } else {
                    _categories.remove(category);
                  }
                });
              },
            ),
        ],
      ),
      const SizedBox(height: 10),
      Text(
        'Données © OpenStreetMap (ODbL). Recherche limitée à la zone '
        'affichée ou au rayon choisi ; les serveurs publics peuvent limiter '
        'les requêtes répétées.',
        style: theme.textTheme.labelSmall,
      ),
    ];
  }

  List<Widget> _fileControls(ThemeData theme) {
    return [
      Text(
        'Importez les points d\'intérêt exportés par une autre application '
        '(Trace 4x4, appli de camping, Google My Maps, GPS...).',
        style: theme.textTheme.bodyMedium,
      ),
      const SizedBox(height: 6),
      Text(
        'Formats acceptés : GPX, KML, GeoJSON, CSV. Les waypoints (points) '
        'sont repris ; un fichier contenant seulement une trace ne crée pas '
        'de spots.',
        style: theme.textTheme.bodySmall,
      ),
      const SizedBox(height: 10),
      DropdownButtonFormField<SpotCategory>(
        initialValue: _fileCategory,
        decoration: const InputDecoration(
          labelText: 'Catégorie par défaut',
          helperText: 'Utilisée si le fichier n\'indique pas le type de lieu.',
          isDense: true,
        ),
        items: [
          for (final category in SpotCategory.values)
            DropdownMenuItem(
              value: category,
              child: Text('${category.emoji} ${category.label}'),
            ),
        ],
        onChanged: (value) {
          if (value == null) return;
          setState(() => _fileCategory = value);
        },
      ),
      const SizedBox(height: 10),
      OutlinedButton.icon(
        onPressed: _readingFile ? null : _pickFile,
        icon: _readingFile
            ? const SizedBox.square(
                dimension: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.upload_file),
        label: Text(
          _readingFile ? 'Lecture du fichier...' : 'Choisir un fichier',
        ),
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.fromHeight(46),
        ),
      ),
      if (_fileName != null) ...[
        const SizedBox(height: 6),
        Text(
          'Fichier : $_fileName',
          style: theme.textTheme.bodySmall,
        ),
      ],
    ];
  }

  List<Widget> _messageCard(
    ThemeData theme,
    String message, {
    required IconData icon,
    required Color color,
    required Color iconColor,
  }) {
    return [
      const SizedBox(height: 10),
      Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 18, color: iconColor),
            const SizedBox(width: 8),
            Expanded(
              child: Text(message, style: theme.textTheme.bodySmall),
            ),
          ],
        ),
      ),
    ];
  }

  List<Widget> _resultsSection(ThemeData theme, List<bool> existingFlags) {
    final existingCount = existingFlags.where((exists) => exists).length;
    return [
      const SizedBox(height: 16),
      Row(
        children: [
          Expanded(
            child: Text(
              '${_candidates.length} point(s) à importer',
              style: theme.textTheme.titleSmall,
            ),
          ),
          if (_selected.isNotEmpty)
            Text(
              '${_selected.length} sélectionné(s)',
              style: theme.textTheme.bodySmall,
            ),
        ],
      ),
      if (existingCount > 0) ...[
        const SizedBox(height: 2),
        Text(
          '$existingCount point(s) déjà présent(s) dans vos spots.',
          style: theme.textTheme.bodySmall,
        ),
      ],
      const SizedBox(height: 6),
      Row(
        children: [
          TextButton.icon(
            onPressed: () => _selectAll(true, existingFlags),
            icon: const Icon(Icons.select_all, size: 18),
            label: const Text('Tout sélectionner'),
          ),
          TextButton.icon(
            onPressed: () => _selectAll(false, existingFlags),
            icon: const Icon(Icons.deselect, size: 18),
            label: const Text('Aucun'),
          ),
        ],
      ),
      Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: SizedBox(
          height: math.min(360, _candidates.length * 68.0 + 8),
          child: ListView.separated(
            itemCount: _candidates.length,
            separatorBuilder: (_, _) => const Divider(height: 1),
            itemBuilder: (context, index) {
              final candidate = _candidates[index];
              final exists =
                  index < existingFlags.length && existingFlags[index];
              final details = [
                candidate.category.label,
                if (candidate.source.isNotEmpty) candidate.source,
              ].join(' • ');
              return CheckboxListTile(
                value: !exists && _selected.contains(index),
                onChanged:
                    exists ? null : (value) => _toggleCandidate(index, value),
                dense: true,
                controlAffinity: ListTileControlAffinity.trailing,
                secondary: CircleAvatar(
                  backgroundColor: Color(candidate.category.colorValue)
                      .withValues(alpha: 0.18),
                  child: Text(candidate.category.emoji),
                ),
                title: Text(
                  candidate.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  exists
                      ? '$details\nDéjà dans mes spots'
                      : '$details\n${Geo.formatCoordinates(candidate.latitude, candidate.longitude)}',
                ),
                isThreeLine: true,
              );
            },
          ),
        ),
      ),
    ];
  }

  Marker _markerFor(int index, ImportedSpot candidate, bool exists) {
    final selected = _selected.contains(index);
    return Marker(
      point: candidate.location,
      width: 36,
      height: 36,
      child: GestureDetector(
        onTap: exists ? null : () => _toggleCandidate(index, !selected),
        child: Container(
          decoration: BoxDecoration(
            color: Color(candidate.category.colorValue),
            shape: BoxShape.circle,
            border: Border.all(
              color: selected ? Colors.white : Colors.white70,
              width: selected ? 3 : 1.5,
            ),
            boxShadow: const [
              BoxShadow(color: Color(0x44000000), blurRadius: 4),
            ],
          ),
          alignment: Alignment.center,
          child: Opacity(
            opacity: exists ? 0.5 : 1,
            child: Text(
              candidate.category.emoji,
              style: const TextStyle(fontSize: 16),
            ),
          ),
        ),
      ),
    );
  }
}
