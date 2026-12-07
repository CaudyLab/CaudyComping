import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../models/spot.dart';
import '../providers/app_state.dart';
import '../services/location_service.dart';
import '../services/photo_service.dart';
import '../utils/geo.dart';
import 'spot_detail_screen.dart';

class AddSpotScreen extends StatefulWidget {
  const AddSpotScreen({super.key, this.initialLocation});

  final LatLng? initialLocation;

  @override
  State<AddSpotScreen> createState() => _AddSpotScreenState();
}

class _AddSpotScreenState extends State<AddSpotScreen> {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _noteController = TextEditingController();
  final MapController _mapController = MapController();
  final List<String> _photos = <String>[];

  late LatLng _location;
  SpotCategory _category = SpotCategory.camping;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _location = widget.initialLocation ?? const LatLng(46.6, 2.4);
    if (widget.initialLocation == null) _useCurrentLocation();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _noteController.dispose();
    _mapController.dispose();
    super.dispose();
  }

  Future<void> _useCurrentLocation() async {
    final position = await context.read<LocationService>().currentPosition();
    if (position == null || !mounted) return;
    setState(() {
      _location = LatLng(position.latitude, position.longitude);
    });
    _mapController.move(_location, 14);
  }

  Future<void> _pickPhotos({required bool fromCamera}) async {
    final files = await context
        .read<PhotoService>()
        .pickPhotos(fromCamera: fromCamera);
    if (files.isEmpty || !mounted) return;
    setState(() => _photos.addAll(files));
  }

  Future<void> _save() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Donnez un nom à votre spot.')),
      );
      return;
    }
    setState(() => _saving = true);
    final spot = await context.read<SpotsProvider>().addSpot(
          name: name,
          category: _category,
          note: _noteController.text.trim(),
          location: _location,
          photoFiles: _photos,
        );
    if (!mounted) return;
    context.read<MapFocus>().focus(_location);
    Navigator.pop(context);
    Navigator.push<void>(
      context,
      MaterialPageRoute<void>(builder: (_) => SpotDetailScreen(spot: spot)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Nouveau spot')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _nameController,
                decoration: const InputDecoration(
                  labelText: 'Nom du spot',
                  prefixIcon: Icon(Icons.edit_outlined),
                ),
              ),
              const SizedBox(height: 20),
              Text(
                'Catégorie',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: SpotCategory.values.map((category) {
                  return ChoiceChip(
                    label: Text('${category.emoji} ${category.label}'),
                    selected: _category == category,
                    onSelected: (_) => setState(() => _category = category),
                  );
                }).toList(),
              ),
              const SizedBox(height: 20),
              Text(
                'Position (touchez la carte pour la corriger)',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: SizedBox(
                  height: 220,
                  child: FlutterMap(
                    mapController: _mapController,
                    options: MapOptions(
                      initialCenter: _location,
                      initialZoom: 14,
                      onTap: (_, point) => setState(() => _location = point),
                    ),
                    children: [
                      TileLayer(
                        urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                        userAgentPackageName: 'com.caudy.caudycomping',
                        maxZoom: 19,
                      ),
                      MarkerLayer(
                        markers: [
                          Marker(
                            point: _location,
                            width: 40,
                            height: 40,
                            child: const Icon(
                              Icons.location_pin,
                              color: Colors.red,
                              size: 40,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      Geo.formatCoordinates(
                        _location.latitude,
                        _location.longitude,
                      ),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                  TextButton.icon(
                    onPressed: _useCurrentLocation,
                    icon: const Icon(Icons.my_location, size: 18),
                    label: const Text('Ma position'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _noteController,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Note (accès, souvenirs, conseils...)',
                  alignLabelWithHint: true,
                ),
              ),
              const SizedBox(height: 20),
              Text(
                'Photos',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: 8),
              if (_photos.isNotEmpty)
                SizedBox(
                  height: 100,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: _photos.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 8),
                    itemBuilder: (context, index) => _StoredPhoto(
                      fileName: _photos[index],
                      onDelete: () =>
                          setState(() => _photos.removeAt(index)),
                    ),
                  ),
                ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _pickPhotos(fromCamera: true),
                      icon: const Icon(Icons.photo_camera_outlined),
                      label: const Text('Prendre photo'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _pickPhotos(fromCamera: false),
                      icon: const Icon(Icons.photo_library_outlined),
                      label: const Text('Galerie'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              FilledButton.icon(
                onPressed: _saving ? null : _save,
                icon: _saving
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.save_outlined),
                label: Text(_saving ? 'Enregistrement...' : 'Enregistrer le spot'),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StoredPhoto extends StatelessWidget {
  const _StoredPhoto({required this.fileName, required this.onDelete});

  final String fileName;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<File>(
      future: context.read<PhotoService>().fileFor(fileName),
      builder: (context, snapshot) {
        return Stack(
          alignment: Alignment.topRight,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: snapshot.hasData
                  ? Image.file(
                      snapshot.data!,
                      width: 100,
                      height: 100,
                      fit: BoxFit.cover,
                    )
                  : Container(width: 100, height: 100, color: Colors.grey.shade300),
            ),
            IconButton(
              onPressed: onDelete,
              icon: const CircleAvatar(
                backgroundColor: Colors.black54,
                radius: 14,
                child: Icon(Icons.close, size: 16, color: Colors.white),
              ),
            ),
          ],
        );
      },
    );
  }
}
