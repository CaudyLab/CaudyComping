import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../providers/auth_provider.dart';
import '../providers/steps_provider.dart';
import '../services/location_service.dart';
import '../widgets/profile_action.dart';
import 'tracking_screen.dart';
import 'assistant_screen.dart';

/// Écran d'accueil repensé : fond plein écran + widgets flottants + galerie accessible par glisser.
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key, required this.onNavigate});

  final ValueChanged<int> onNavigate;

  /// Notificateur global pour le fond d'écran (modifié depuis les paramètres/profil).
  static final ValueNotifier<String?> backgroundNotifier = ValueNotifier<String?>(null);

  /// Notificateur pour rafra?chir le widget m?t?o quand le lieu change.
  static final ValueNotifier<int> weatherLocationNotifier = ValueNotifier<int>(0);

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen>
    with TickerProviderStateMixin {
  // Configuration du fond d'écran
  String? _customBackgroundPath;
  bool _showWidgetGallery = false;
  double _galleryDragProgress = 0.0;

  // Positions des widgets déplaçables
  final Map<String, Offset> _widgetPositions = {
    'weather': const Offset(20, 120),
    'steps': const Offset(20, 300),
    'actions': const Offset(20, 480),
  };

  // Animation pour la galerie
  late AnimationController _galleryController;
  late Animation<double> _galleryAnimation;

  @override
  void initState() {
    super.initState();
    _loadCustomBackground();
    DashboardScreen.backgroundNotifier.addListener(_onBackgroundChanged);
    _galleryController = AnimationController(
      duration: const Duration(milliseconds: 400),
      vsync: this,
    );
    _galleryAnimation = CurvedAnimation(
      parent: _galleryController,
      curve: Curves.easeOutCubic,
    );
  }

  void _onBackgroundChanged() {
    if (!mounted) return;
    setState(() => _customBackgroundPath = DashboardScreen.backgroundNotifier.value);
  }

  @override
  void dispose() {
    DashboardScreen.backgroundNotifier.removeListener(_onBackgroundChanged);
    _galleryController.dispose();
    super.dispose();
  }

  Future<void> _loadCustomBackground() async {
    final prefs = await SharedPreferences.getInstance();
    final path = prefs.getString('dashboard_background');
    final resolved = (path != null && await File(path).exists()) ? path : null;
    DashboardScreen.backgroundNotifier.value = resolved;
    if (mounted) setState(() => _customBackgroundPath = resolved);
  }

  void _resetBackground() {
    DashboardScreen.backgroundNotifier.value = null;
    setState(() => _customBackgroundPath = null);
    SharedPreferences.getInstance().then(
      (p) => p.remove('dashboard_background'),
    );
  }

  void _onGalleryDragUpdate(DragUpdateDetails details) {
    setState(() {
      _galleryDragProgress =
          (_galleryDragProgress - details.primaryDelta! / 300).clamp(0.0, 1.0);
    });
  }

  void _onGalleryDragEnd(DragEndDetails details) {
    if (_galleryDragProgress > 0.5) {
      _galleryController.forward();
      setState(() => _showWidgetGallery = true);
    } else {
      _galleryController.reverse();
      setState(() => _showWidgetGallery = false);
    }
    setState(() => _galleryDragProgress = 0.0);
  }

  void _closeGallery() {
    _galleryController.reverse();
    setState(() => _showWidgetGallery = false);
  }

  void _addWidget(String widgetId) {
    setState(() {
      _widgetPositions[widgetId] = Offset(
        20 + _widgetPositions.length * 10.0,
        120 + _widgetPositions.length * 80.0,
      );
    });
    _closeGallery();
  }

  void _removeWidget(String widgetId) {
    setState(() => _widgetPositions.remove(widgetId));
  }

  @override
  Widget build(BuildContext context) {
    final profile = context.watch<AuthProvider>().profile;
    final greeting = _greeting(profile?.name);
    final dateLabel = _dateLabel();

    return Scaffold(
      body: Stack(
        children: [
          // ========== FOND PLEIN ÉCRAN ==========
          _buildBackground(),
          // ========== CONTENU PRINCIPAL (FIXE, SANS SCROLL) ==========
          SafeArea(
            child: Column(
              children: [
                _buildGreetingArea(greeting, dateLabel),
                Expanded(
                  child: Stack(
                    children: [
                      if (_widgetPositions.containsKey('weather'))
                        _DraggableWidget(
                          key: const ValueKey('weather'),
                          initialPosition: _widgetPositions['weather']!,
                          onPositionChanged: (pos) => setState(
                            () => _widgetPositions['weather'] = pos,
                          ),
                          onRemove: () => _removeWidget('weather'),
                          child: const _CompactWeatherWidget(),
                        ),
                      if (_widgetPositions.containsKey('steps'))
                        _DraggableWidget(
                          key: const ValueKey('steps'),
                          initialPosition: _widgetPositions['steps']!,
                          onPositionChanged: (pos) => setState(
                            () => _widgetPositions['steps'] = pos,
                          ),
                          onRemove: () => _removeWidget('steps'),
                          child: const _StepsWidget(),
                        ),
                      if (_widgetPositions.containsKey('actions'))
                        _DraggableWidget(
                          key: const ValueKey('actions'),
                          initialPosition: _widgetPositions['actions']!,
                          onPositionChanged: (pos) => setState(
                            () => _widgetPositions['actions'] = pos,
                          ),
                          onRemove: () => _removeWidget('actions'),
                          child: _ActionButtonsWidget(
                            onNavigate: widget.onNavigate,
                          ),
                        ),
                    ],
                  ),
                ),
                GestureDetector(
                  onTap: () {
                    _galleryController.forward();
                    setState(() => _showWidgetGallery = true);
                  },
                  child: _buildDragIndicator(),
                ),
                const SizedBox(height: 8),
              ],
            ),
          ),

          // ========== GALERIE DE WIDGETS ==========
          AnimatedBuilder(
            animation: _galleryAnimation,
            builder: (context, child) {
              if (!_showWidgetGallery && _galleryAnimation.value == 0) {
                return const SizedBox.shrink();
              }
              return _buildWidgetGallery();
            },
          ),
        ],
      ),
    );
  }

  Widget _buildBackground() {
    if (_customBackgroundPath != null) {
      return Positioned.fill(
        child: Image.file(
          File(_customBackgroundPath!),
          fit: BoxFit.cover,
          alignment: Alignment.topCenter,
        ),
      );
    }
    // Fond par défaut (splash.jpg ou couleur)
    return Positioned.fill(
      child: Image.asset(
        'assets/images/splash.jpg',
        fit: BoxFit.cover,
        alignment: const Alignment(0, -0.15),
        errorBuilder: (_, _, _) =>
            Container(color: Theme.of(context).colorScheme.primaryContainer),
      ),
    );
  }

  Widget _buildGreetingArea(String greeting, String dateLabel) {
    final theme = Theme.of(context);
    return Container(
      padding: EdgeInsets.fromLTRB(
        20,
        MediaQuery.paddingOf(context).top + 16,
        20,
        16,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.9),
                        borderRadius: BorderRadius.circular(100),
                      ),
                      child: Text(
                        dateLabel.toUpperCase(),
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1,
                          color: theme.colorScheme.primary,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      greeting,
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.4,
                        color: Colors.white,
                        shadows: [
                          const Shadow(
                            color: Colors.black45,
                            blurRadius: 4,
                            offset: Offset(0, 2),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const ProfileAction(),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDragIndicator() {
    return GestureDetector(
      onVerticalDragUpdate: _onGalleryDragUpdate,
      onVerticalDragEnd: _onGalleryDragEnd,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          children: [
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.6),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Glissez pour voir les widgets',
              style: TextStyle(
                fontSize: 11,
                color: Colors.white.withValues(alpha: 0.7),
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildWidgetGallery() {
    final theme = Theme.of(context);
    final availableWidgets = [
      _GalleryWidgetItem(
        id: 'weather',
        title: 'Météo semaine',
        icon: Icons.cloud_outlined,
        color: const Color(0xFF0288D1),
        isAdded: _widgetPositions.containsKey('weather'),
      ),
      _GalleryWidgetItem(
        id: 'steps',
        title: 'Mes pas',
        icon: Icons.directions_walk,
        color: const Color(0xFF00897B),
        isAdded: _widgetPositions.containsKey('steps'),
      ),
      _GalleryWidgetItem(
        id: 'actions',
        title: 'Actions rapides',
        icon: Icons.dashboard_outlined,
        color: const Color(0xFF2E7D32),
        isAdded: _widgetPositions.containsKey('actions'),
      ),
      _GalleryWidgetItem(
        id: 'map',
        title: 'Ouvrir la carte',
        icon: Icons.map_outlined,
        color: const Color(0xFF2E7D32),
        isAction: true,
        onTap: () {
          _closeGallery();
          widget.onNavigate(1);
        },
      ),
      _GalleryWidgetItem(
        id: 'itinerary',
        title: 'Nouvel itinéraire',
        icon: Icons.route_outlined,
        color: const Color(0xFF0288D1),
        isAction: true,
        onTap: () {
          _closeGallery();
          Navigator.push<void>(
            context,
            MaterialPageRoute<void>(builder: (_) => const TrackingScreen()),
          );
        },
      ),
      _GalleryWidgetItem(
        id: 'recipes',
        title: 'Mes recettes',
        icon: Icons.restaurant_menu,
        color: const Color(0xFFD84315),
        isAction: true,
        onTap: () {
          _closeGallery();
          widget.onNavigate(4);
        },
      ),
      _GalleryWidgetItem(
        id: 'assistant',
        title: 'Assistant IA',
        icon: Icons.auto_awesome_outlined,
        color: const Color(0xFF6A1B9A),
        isAction: true,
        onTap: () {
          _closeGallery();
          Navigator.push<void>(
            context,
            MaterialPageRoute<void>(builder: (_) => const AssistantScreen()),
          );
        },
      ),
    ];

    return Positioned.fill(
      child: Material(
        color: Colors.black.withValues(alpha: 0.4 * _galleryAnimation.value),
        child: GestureDetector(
          onTap: _closeGallery,
          child: Align(
            alignment: Alignment.bottomCenter,
            child: Transform.translate(
              offset: Offset(0, 300 * (1 - _galleryAnimation.value)),
              child: Container(
                margin: const EdgeInsets.all(16),
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surface,
                  borderRadius: BorderRadius.circular(24),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.2),
                      blurRadius: 20,
                      offset: const Offset(0, -10),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Galerie de widgets',
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Row(
                          children: [
                            if (_customBackgroundPath != null)
                              IconButton(
                                onPressed: () {
                                  _resetBackground();
                                  _closeGallery();
                                },
                                tooltip: 'Réinitialiser le fond',
                                icon: const Icon(Icons.restart_alt),
                              ),
                            IconButton(
                              onPressed: _closeGallery,
                              icon: const Icon(Icons.close),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: availableWidgets.map((item) {
                        if (item.isAction) {
                          return _GalleryActionCard(item: item);
                        }
                        return _GalleryWidgetCard(
                          item: item,
                          onToggle: () {
                            if (item.isAdded) {
                              _removeWidget(item.id);
                            } else {
                              _addWidget(item.id);
                            }
                          },
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Appuyez longuement sur un widget pour le déplacer',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.outline,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  String _greeting(String? name) {
    final hour = DateTime.now().hour;
    final moment = hour < 6
        ? 'Bonne nuit'
        : hour < 12
        ? 'Bonjour'
        : hour < 18
        ? 'Bon après-midi'
        : 'Bonsoir';
    if (name == null || name.trim().isEmpty) return moment;
    return '$moment, ${name.trim().split(RegExp(r'\s+')).first}';
  }

  String _dateLabel() {
    const weekdays = [
      'lundi',
      'mardi',
      'mercredi',
      'jeudi',
      'vendredi',
      'samedi',
      'dimanche',
    ];
    const months = [
      'janvier',
      'février',
      'mars',
      'avril',
      'mai',
      'juin',
      'juillet',
      'août',
      'septembre',
      'octobre',
      'novembre',
      'décembre',
    ];
    final now = DateTime.now();
    return '${weekdays[now.weekday - 1]} ${now.day} ${months[now.month - 1]}';
  }
}

// ========== WIDGET DRAGGABLE ==========
class _DraggableWidget extends StatefulWidget {
  const _DraggableWidget({
    super.key,
    required this.initialPosition,
    required this.onPositionChanged,
    required this.onRemove,
    required this.child,
  });

  final Offset initialPosition;
  final ValueChanged<Offset> onPositionChanged;
  final VoidCallback onRemove;
  final Widget child;

  @override
  State<_DraggableWidget> createState() => _DraggableWidgetState();
}

class _DraggableWidgetState extends State<_DraggableWidget> {
  late Offset _position;
  bool _isDragging = false;

  @override
  void initState() {
    super.initState();
    _position = widget.initialPosition;
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final safeTop = MediaQuery.paddingOf(context).top;
    final safeBottom = MediaQuery.paddingOf(context).bottom;
    final safeLeft = MediaQuery.paddingOf(context).left;
    final safeRight = MediaQuery.paddingOf(context).right;

    return Positioned(
      left: _position.dx.clamp(safeLeft, size.width - safeRight - 300),
      top: _position.dy.clamp(safeTop + 100, size.height - safeBottom - 200),
      child: GestureDetector(
        onPanStart: (_) => setState(() => _isDragging = true),
        onPanUpdate: (details) {
          setState(() {
            _position += details.delta;
            widget.onPositionChanged(_position);
          });
        },
        onPanEnd: (_) => setState(() => _isDragging = false),
        onLongPress: widget.onRemove,
        child: AnimatedScale(
          scale: _isDragging ? 1.02 : 1.0,
          duration: const Duration(milliseconds: 100),
          child: Material(
            elevation: _isDragging ? 12 : 4,
            borderRadius: BorderRadius.circular(20),
            color: Colors.transparent,
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

// ========== WIDGET MÉTÉO COMPACT ==========
class _CompactWeatherWidget extends StatelessWidget {
  const _CompactWeatherWidget();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: 280,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.95),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.1),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.cloud_outlined,
                size: 20,
                color: Color(0xFF0288D1),
              ),
              const SizedBox(width: 8),
              Text(
                'Météo de la semaine',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const Spacer(),
              Icon(
                Icons.drag_handle,
                size: 18,
                color: theme.colorScheme.outline,
              ),
            ],
          ),
          const SizedBox(height: 12),
          const WeatherWidgetCompact(),
        ],
      ),
    );
  }
}

// Version compacte du widget météo existant
class WeatherWidgetCompact extends StatefulWidget {
  const WeatherWidgetCompact({super.key});

  @override
  State<WeatherWidgetCompact> createState() => _WeatherWidgetCompactState();
}

class _WeatherWidgetCompactState extends State<WeatherWidgetCompact> {
  static const double _fallbackLatitude = 46.6;
  static const double _fallbackLongitude = 2.4;
  static const String _prefLat = 'weather_lat';
  static const String _prefLon = 'weather_lon';
  static const String _prefLabel = 'weather_label';

  List<_WeatherDayCompact> _days = const [];
  bool _loading = true;
  String _locationLabel = 'Ma position';

  @override
  void initState() {
    super.initState();
    _loadWeather();
    DashboardScreen.weatherLocationNotifier.addListener(_loadWeather);
  }

  @override
  void dispose() {
    DashboardScreen.weatherLocationNotifier.removeListener(_loadWeather);
    super.dispose();
  }

  Future<void> _loadWeather() async {
    if (mounted) setState(() => _loading = true);
    final locationService = context.read<LocationService>();
    double lat = _fallbackLatitude;
    double lon = _fallbackLongitude;
    String label = 'Ma position';
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedLat = prefs.getDouble(_prefLat);
      final savedLon = prefs.getDouble(_prefLon);
      final savedLabel = prefs.getString(_prefLabel);
      if (savedLat != null && savedLon != null) {
        lat = savedLat;
        lon = savedLon;
        label = (savedLabel == null || savedLabel.trim().isEmpty)
            ? 'Lieu choisi'
            : savedLabel;
      } else {
        final pos = await locationService.currentPosition();
        if (pos != null) {
          lat = pos.latitude;
          lon = pos.longitude;
          label = 'Ma position';
        }
      }

      final uri = Uri.parse(
        'https://api.open-meteo.com/v1/forecast?latitude=$lat&longitude=$lon'
        '&daily=weathercode,temperature_2m_max,temperature_2m_min&timezone=auto&forecast_days=7',
      );
      final client = HttpClient();
      final req = await client.getUrl(uri);
      final resp = await req.close().timeout(const Duration(seconds: 10));
      final body = await resp.transform(utf8.decoder).join();
      client.close();
      final data = jsonDecode(body) as Map<String, dynamic>;
      final daily = (data['daily'] as Map?) ?? {};
      final times = (daily['time'] as List?)?.cast<String>() ?? [];
      final codes = (daily['weathercode'] as List?)?.cast<num>() ?? [];
      final maxes = (daily['temperature_2m_max'] as List?)?.cast<num>() ?? [];
      final mins = (daily['temperature_2m_min'] as List?)?.cast<num>() ?? [];
      final days = <_WeatherDayCompact>[];
      for (var i = 0; i < 7 && i < times.length; i++) {
        days.add(
          _WeatherDayCompact(
            date: times[i],
            code: i < codes.length ? codes[i].toInt() : 0,
            maxTemp: i < maxes.length ? maxes[i].toDouble() : 0,
            minTemp: i < mins.length ? mins[i].toDouble() : 0,
          ),
        );
      }
      if (!mounted) return;
      setState(() {
        _days = days;
        _locationLabel = label;
        _loading = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _locationLabel = label;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(
        child: SizedBox(
          height: 40,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }
    if (_days.isEmpty) {
      return const Text('Météo indisponible', style: TextStyle(fontSize: 12));
    }

    final today = _days.first;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(Icons.place_outlined, size: 14, color: Color(0xFF0288D1)),
            const SizedBox(width: 4),
            Expanded(
              child: Text(
                _locationLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
              ),
            ),
            Text(
              '${today.maxTemp.round()}° / ${today.minTemp.round()}°',
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: Color(0xFF0288D1),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 68,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: _days.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (_, i) => _DayChipCompact(day: _days[i]),
          ),
        ),
      ],
    );
  }
}

class _WeatherDayCompact {
  const _WeatherDayCompact({
    required this.date,
    required this.code,
    required this.maxTemp,
    required this.minTemp,
  });
  final String date;
  final int code;
  final double maxTemp;
  final double minTemp;

  String get label {
    const w = ['Dim', 'Lun', 'Mar', 'Mer', 'Jeu', 'Ven', 'Sam'];
    final p = date.split('-');
    if (p.length < 3) return date;
    final d = DateTime(int.parse(p[0]), int.parse(p[1]), int.parse(p[2]));
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    if (d == today) return 'Auj.';
    if (d == today.add(const Duration(days: 1))) return 'Dem.';
    return w[d.weekday % 7];
  }

  IconData get iconData {
    if (code == 0) return Icons.wb_sunny_outlined;
    if (code <= 2) return Icons.wb_cloudy_outlined;
    if (code == 3) return Icons.cloud_outlined;
    if (code == 45 || code == 48) return Icons.foggy;
    if ((code >= 51 && code <= 67) || (code >= 80 && code <= 82)) {
      return Icons.grain;
    }
    if ((code >= 71 && code <= 77) || code == 85 || code == 86) {
      return Icons.ac_unit;
    }
    if (code >= 95) return Icons.thunderstorm_outlined;
    return Icons.cloud_outlined;
  }
}

class _DayChipCompact extends StatelessWidget {
  const _DayChipCompact({required this.day});
  final _WeatherDayCompact day;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 60,
      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
      decoration: BoxDecoration(
        color: Theme.of(context)
            .colorScheme
            .primaryContainer
            .withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(day.iconData, size: 18, color: const Color(0xFF0288D1)),
          const SizedBox(height: 2),
          Text(
            day.label,
            style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 2),
          Text(
            '${day.maxTemp.round()}°',
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
          ),
          Text(
            '${day.minTemp.round()}°',
            style: TextStyle(
              fontSize: 9,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

// ========== WIDGET PAS ==========
class _StepsWidget extends StatefulWidget {
  const _StepsWidget();

  @override
  State<_StepsWidget> createState() => _StepsWidgetState();
}

class _StepsWidgetState extends State<_StepsWidget> {
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final steps = context.watch<StepsProvider>();
    if (steps.goalJustReached) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final provider = context.read<StepsProvider>();
        if (!provider.goalJustReached) return;
        provider.clearGoalJustReached();
        _showGoalReachedMessage(context);
      });
    }
  }

  void _showGoalReachedMessage(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: const Icon(Icons.emoji_events, color: Color(0xFF2E7D32), size: 40),
        title: const Text('Bravo !'),
        content: const Text(
          'Vous êtes dans la bonne voie, continuez !\n\n'
          'Votre objectif de pas du jour est atteint. Belle marche !',
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Continuer'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final steps = context.watch<StepsProvider>();
    final goal = steps.goal;
    final today = steps.todaySteps;
    final progress = steps.progress;
    final reached = steps.goalReached;

    return Container(
      width: 280,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.95),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.1),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.directions_walk,
                size: 20,
                color: reached ? const Color(0xFF2E7D32) : const Color(0xFF00897B),
              ),
              const SizedBox(width: 8),
              Text(
                'Mes pas du jour',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const Spacer(),
              if (steps.isWalking)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: const Color(0xFF2E7D32).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: const Text(
                    'Marche',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF2E7D32),
                    ),
                  ),
                ),
              const SizedBox(width: 6),
              Icon(Icons.drag_handle, size: 18, color: theme.colorScheme.outline),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '$today',
                style: theme.textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: const Color(0xFF00897B),
                  height: 1,
                ),
              ),
              const SizedBox(width: 6),
              Padding(
                padding: const EdgeInsets.only(bottom: 3),
                child: Text(
                  '/ $goal pas',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 8,
              backgroundColor: const Color(0xFF00897B).withValues(alpha: 0.12),
              valueColor: AlwaysStoppedAnimation<Color>(
                reached ? const Color(0xFF2E7D32) : const Color(0xFF00897B),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            reached
                ? 'Bravo, vous êtes dans la bonne voie, continuez !'
                : steps.permissionDenied
                    ? 'Autorisez l\'accès à l\'activité physique pour compter vos pas.'
                    : !steps.available
                        ? 'Compteur de pas indisponible sur cet appareil.'
                        : 'Encore ${steps.remaining} pas pour atteindre votre objectif.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: reached
                  ? const Color(0xFF2E7D32)
                  : theme.colorScheme.onSurfaceVariant,
              fontWeight: reached ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
          if (steps.permissionDenied)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () => context.read<StepsProvider>().requestAccess(),
                style: TextButton.styleFrom(
                  padding: EdgeInsets.zero,
                  minimumSize: const Size(0, 32),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: const Text('Autoriser'),
              ),
            ),
          const SizedBox(height: 4),
          Text(
            'Enregistré automatiquement chaque jour.',
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.outline,
            ),
          ),
        ],
      ),
    );
  }
}

// ========== WIDGET BOUTONS ACTIONS ==========
class _ActionButtonsWidget extends StatelessWidget {
  const _ActionButtonsWidget({required this.onNavigate});
  final ValueChanged<int> onNavigate;

  @override
  Widget build(BuildContext context) {
    final buttons = [
      _ActionBtnData(
        icon: Icons.map_outlined,
        label: 'Carte',
        color: const Color(0xFF2E7D32),
        onTap: () => onNavigate(1),
      ),
      _ActionBtnData(
        icon: Icons.route_outlined,
        label: 'Itinéraire',
        color: const Color(0xFF0288D1),
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const TrackingScreen()),
        ),
      ),
      _ActionBtnData(
        icon: Icons.restaurant_menu,
        label: 'Recettes',
        color: const Color(0xFFD84315),
        onTap: () => onNavigate(4),
      ),
      _ActionBtnData(
        icon: Icons.backpack_outlined,
        label: 'Accessoires',
        color: const Color(0xFFF9A825),
        onTap: () => onNavigate(5),
      ),
      _ActionBtnData(
        icon: Icons.auto_awesome_outlined,
        label: 'Assistant IA',
        color: const Color(0xFF6A1B9A),
        onTap: () {
          Navigator.push<void>(
            context,
            MaterialPageRoute<void>(builder: (_) => const AssistantScreen()),
          );
        },
      ),
    ];

    final theme = Theme.of(context);
    return Container(
      width: 320,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.95),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.1),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.dashboard_outlined,
                size: 20,
                color: Color(0xFF2E7D32),
              ),
              const SizedBox(width: 8),
              Text(
                'Actions rapides',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const Spacer(),
              Icon(
                Icons.drag_handle,
                size: 18,
                color: theme.colorScheme.outline,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: buttons.map((b) => _ActionButton(data: b)).toList(),
          ),
        ],
      ),
    );
  }
}

class _ActionBtnData {
  const _ActionBtnData({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({required this.data});
  final _ActionBtnData data;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: data.color.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: data.onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          width: 70,
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(data.icon, color: data.color, size: 24),
              const SizedBox(height: 6),
              Text(
                data.label,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: data.color,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ========== GALERIE ITEMS ==========
class _GalleryWidgetItem {
  const _GalleryWidgetItem({
    required this.id,
    required this.title,
    required this.icon,
    required this.color,
    this.isAdded = false,
    this.isAction = false,
    this.onTap,
  });

  final String id;
  final String title;
  final IconData icon;
  final Color color;
  final bool isAdded;
  final bool isAction;
  final VoidCallback? onTap;
}

class _GalleryWidgetCard extends StatelessWidget {
  const _GalleryWidgetCard({required this.item, required this.onToggle});
  final _GalleryWidgetItem item;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: item.isAdded
          ? item.color.withValues(alpha: 0.15)
          : theme.colorScheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onToggle,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          width: 140,
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(item.icon, color: item.color, size: 28),
              const SizedBox(height: 8),
              Text(
                item.title,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 4),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    item.isAdded
                        ? Icons.check_circle
                        : Icons.add_circle_outline,
                    size: 16,
                    color: item.isAdded
                        ? item.color
                        : theme.colorScheme.outline,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    item.isAdded ? 'Ajouté' : 'Ajouter',
                    style: TextStyle(
                      fontSize: 11,
                      color: item.isAdded
                          ? item.color
                          : theme.colorScheme.outline,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GalleryActionCard extends StatelessWidget {
  const _GalleryActionCard({required this.item});
  final _GalleryWidgetItem item;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: item.color.withValues(alpha: 0.1),
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: item.onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          width: 140,
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(item.icon, color: item.color, size: 28),
              const SizedBox(height: 8),
              Text(
                item.title,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: item.color,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 4),
              Text('Action', style: TextStyle(fontSize: 11, color: item.color)),
            ],
          ),
        ),
      ),
    );
  }
}
