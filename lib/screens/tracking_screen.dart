import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../models/itinerary.dart';
import '../providers/app_state.dart';
import '../providers/steps_provider.dart';
import '../utils/geo.dart';
import '../utils/map_tiles.dart';
import 'itinerary_detail_screen.dart';

class TrackingScreen extends StatefulWidget {
  const TrackingScreen({super.key});

  @override
  State<TrackingScreen> createState() => _TrackingScreenState();
}

class _TrackingScreenState extends State<TrackingScreen> {
  final TextEditingController _nameController = TextEditingController();
  Timer? _timer;
  ItineraryType _type = ItineraryType.randonnee;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _start(TrackingProvider tracking) async {
    final success = await tracking.start(
      name: _nameController.text.trim(),
      type: _type,
    );
    if (success && mounted) {
      FocusScope.of(context).unfocus();
    }
  }

  Future<void> _stop(TrackingProvider tracking) async {
    final itinerary = await tracking.stop();
    if (itinerary == null || !mounted) return;
    Navigator.push<void>(
      context,
      MaterialPageRoute<void>(
        builder: (_) => ItineraryDetailScreen(itinerary: itinerary),
      ),
    );
  }

  Future<void> _discard(TrackingProvider tracking) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Annuler le suivi ?'),
        content: const Text('Les points GPS enregistrés seront supprimés.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Continuer'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Annuler le suivi'),
          ),
        ],
      ),
    );
    if (confirm == true) await tracking.discard();
  }

  @override
  Widget build(BuildContext context) {
    final tracking = context.watch<TrackingProvider>();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Suivi GPS'),
        automaticallyImplyLeading: false,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: tracking.isTracking
              ? _LiveTracking(tracking: tracking, onStop: _stop, onDiscard: _discard)
              : _StartForm(
                  nameController: _nameController,
                  type: _type,
                  onTypeChanged: (value) => setState(() => _type = value),
                  onStart: () => _start(tracking),
                  error: tracking.error,
                ),
        ),
      ),
    );
  }
}

class _StartForm extends StatelessWidget {
  const _StartForm({
    required this.nameController,
    required this.type,
    required this.onTypeChanged,
    required this.onStart,
    required this.error,
  });

  final TextEditingController nameController;
  final ItineraryType type;
  final ValueChanged<ItineraryType> onTypeChanged;
  final VoidCallback onStart;
  final String? error;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          color: Theme.of(context).colorScheme.primaryContainer,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Icon(
                  Icons.gps_fixed,
                  color: Theme.of(context).colorScheme.onPrimaryContainer,
                  size: 36,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    'Chaque suivi crée un nouvel itinéraire. Les points GPS sont enregistrés sur votre téléphone.',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onPrimaryContainer,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 24),
        TextField(
          controller: nameController,
          decoration: const InputDecoration(
            labelText: 'Nom de l\'itinéraire (facultatif)',
            prefixIcon: Icon(Icons.edit_outlined),
          ),
        ),
        const SizedBox(height: 20),
        Text('Type de circuit', style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: ItineraryType.values.map((item) {
            return ChoiceChip(
              label: Text('${item.emoji} ${item.label}'),
              selected: type == item,
              onSelected: (_) => onTypeChanged(item),
            );
          }).toList(),
        ),
        if (error != null) ...[
          const SizedBox(height: 16),
          _ErrorBanner(message: error!),
        ],
        const SizedBox(height: 32),
        FilledButton.icon(
          onPressed: onStart,
          icon: const Icon(Icons.play_arrow),
          label: const Text('Démarrer le suivi GPS'),
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(54),
          ),
        ),
        const SizedBox(height: 14),
        Text(
          'Gardez l\'application ouverte pendant le suivi. Le GPS en arrière-plan nécessite un service supplémentaire.',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }
}

class _LiveTracking extends StatelessWidget {
  const _LiveTracking({
    required this.tracking,
    required this.onStop,
    required this.onDiscard,
  });

  final TrackingProvider tracking;
  final Future<void> Function(TrackingProvider) onStop;
  final Future<void> Function(TrackingProvider) onDiscard;

  @override
  Widget build(BuildContext context) {
    final position = tracking.lastPosition;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          color: Colors.green.shade50,
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Row(
              children: [
                const Icon(Icons.radio_button_checked, color: Colors.green),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Enregistrement en cours',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 17,
                        ),
                      ),
                      Text(
                        '${tracking.currentType.emoji} ${tracking.currentName}',
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),
        SizedBox(
          height: 230,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: _TrackingMap(tracking: tracking),
          ),
        ),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 20),
            child: Row(
              children: [
                _Stat(
                  icon: Icons.straighten,
                  value: Geo.formatDistance(tracking.distanceMeters),
                  label: 'Distance',
                ),
                _Stat(
                  icon: Icons.timer_outlined,
                  value: Geo.formatDuration(tracking.elapsed),
                  label: 'Durée',
                ),
                _Stat(
                  icon: Icons.gps_fixed,
                  value: '${tracking.pointCount}',
                  label: 'Points',
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Builder(
          builder: (context) {
            final steps = context.watch<StepsProvider>();
            final reached = steps.goalReached;
            return Card(
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: reached
                      ? const Color(0xFF2E7D32).withValues(alpha: 0.15)
                      : Theme.of(context).colorScheme.primaryContainer,
                  child: Icon(
                    steps.isWalking ? Icons.directions_walk : Icons.hiking,
                    color: reached
                        ? const Color(0xFF2E7D32)
                        : Theme.of(context).colorScheme.onPrimaryContainer,
                  ),
                ),
                title: Text(
                  '${steps.todaySteps} pas aujourd\'hui',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  reached
                      ? 'Bravo, vous êtes dans la bonne voie, continuez !'
                      : steps.isWalking
                          ? 'Marche détectée — objectif ${steps.goal} pas.'
                          : 'Objectif ${steps.goal} pas · ${steps.remaining} restants.',
                ),
                trailing: SizedBox(
                  width: 44,
                  height: 44,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      CircularProgressIndicator(
                        value: steps.progress,
                        strokeWidth: 4,
                        backgroundColor:
                            Theme.of(context).colorScheme.surfaceContainerHighest,
                      ),
                      Text(
                        '${(steps.progress * 100).round()}%',
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 12),
        if (position != null)
          Card(
            child: ListTile(
              leading: const Icon(Icons.location_on_outlined),
              title: const Text('Position actuelle'),
              subtitle: Text(
                Geo.formatCoordinates(position.latitude, position.longitude),
              ),
              trailing: Text(
                '± ${position.accuracy.round()} m',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ),
        if (tracking.error != null) ...[
          const SizedBox(height: 12),
          _ErrorBanner(message: tracking.error!),
        ],
        const SizedBox(height: 32),
        FilledButton.icon(
          onPressed: () => onStop(tracking),
          icon: const Icon(Icons.stop),
          label: const Text('Arrêter et enregistrer'),
          style: FilledButton.styleFrom(
            backgroundColor: Colors.red,
            minimumSize: const Size.fromHeight(54),
          ),
        ),
        const SizedBox(height: 8),
        TextButton(
          onPressed: () => onDiscard(tracking),
          child: const Text('Annuler sans enregistrer'),
        ),
      ],
    );
  }
}

class _TrackingMap extends StatefulWidget {
  const _TrackingMap({required this.tracking});

  final TrackingProvider tracking;

  @override
  State<_TrackingMap> createState() => _TrackingMapState();
}

class _TrackingMapState extends State<_TrackingMap> {
  final MapController _controller = MapController();
  MapStyle _style = MapStyle.plan;
  LatLng? _lastCenter;

  @override
  void initState() {
    super.initState();
    _followPosition();
  }

  @override
  void didUpdateWidget(covariant _TrackingMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    _followPosition();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _followPosition() {
    final current = widget.tracking.currentLatLng;
    if (current == null || current == _lastCenter) return;
    _lastCenter = current;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _controller.move(current, 15);
    });
  }

  @override
  Widget build(BuildContext context) {
    final points =
        widget.tracking.points.map((point) => point.latLng).toList();
    final current = widget.tracking.currentLatLng;
    return Stack(
      children: [
        FlutterMap(
          mapController: _controller,
          options: MapOptions(
            initialCenter: current ?? const LatLng(46.6, 2.4),
            initialZoom: current == null ? 6 : 15,
            minZoom: 2,
            maxZoom: 19,
          ),
          children: [
            BaseTileLayer(style: _style),
            if (points.length > 1)
              PolylineLayer(
                polylines: [
                  Polyline(
                    points: points,
                    color: Colors.redAccent,
                    strokeWidth: 4,
                  ),
                ],
              ),
            if (current != null)
              MarkerLayer(
                markers: [
                  Marker(
                    point: current,
                    width: 28,
                    height: 28,
                    child: const CircleAvatar(
                      backgroundColor: Colors.redAccent,
                      child: Icon(
                        Icons.gps_fixed,
                        color: Colors.white,
                        size: 15,
                      ),
                    ),
                  ),
                ],
              ),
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
      ],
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

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.orange.shade100,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          const Icon(Icons.warning_amber_outlined, color: Colors.orange),
          const SizedBox(width: 10),
          Expanded(child: Text(message)),
        ],
      ),
    );
  }
}
