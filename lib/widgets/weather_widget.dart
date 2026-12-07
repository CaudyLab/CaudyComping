import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/location_service.dart';

class WeatherDay {
  const WeatherDay({
    required this.date,
    required this.code,
    required this.maxTemperature,
    required this.minTemperature,
  });

  final String date;
  final int code;
  final double maxTemperature;
  final double minTemperature;

  String get label {
    const weekdays = ['Dim', 'Lun', 'Mar', 'Mer', 'Jeu', 'Ven', 'Sam'];
    final parts = date.split('-');
    if (parts.length < 3) return date;
    final month = int.tryParse(parts[1]) ?? 1;
    final day = int.tryParse(parts[2]) ?? 1;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final dateTime = DateTime(now.year, month, day);
    final isToday = dateTime == today;
    final isTomorrow = dateTime == today.add(const Duration(days: 1));
    final prefix = isToday
        ? 'Aujourd\'hui'
        : isTomorrow
        ? 'Demain'
        : weekdays[dateTime.weekday - 1];
    return '$prefix ${day.toString().padLeft(2, '0')}';
  }

  String get icon {
    switch (code) {
      case 0:
        return '☀️';
      case 1:
        return '🌤️';
      case 2:
        return '⛅';
      case 3:
        return '☁️';
      case 45:
      case 48:
        return '🌫️';
      case 51:
      case 53:
      case 55:
      case 56:
      case 57:
      case 61:
      case 63:
      case 65:
      case 80:
      case 81:
      case 82:
        return '🌧️';
      case 71:
      case 73:
      case 75:
      case 77:
        return '❄️';
      case 95:
      case 96:
      case 99:
        return '⛈️';
      default:
        return '☀️';
    }
  }
}

/// Widget « Météo de la semaine » : prévisions météo des 7 prochains jours.
///
/// Données issues de l'API publique Open-Meteo (aucune clé API requise).
class WeatherWidget extends StatefulWidget {
  const WeatherWidget({super.key});

  @override
  State<WeatherWidget> createState() => _WeatherWidgetState();
}

class _WeatherWidgetState extends State<WeatherWidget> {
  static const double _fallbackLatitude = 46.6;
  static const double _fallbackLongitude = 2.4;

  List<WeatherDay> _days = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadWeather();
  }

  Future<void> _loadWeather() async {
    double latitude = _fallbackLatitude;
    double longitude = _fallbackLongitude;
    try {
      final position = await context.read<LocationService>().currentPosition();
      if (position != null) {
        latitude = position.latitude;
        longitude = position.longitude;
      }
      final uri = Uri.parse(
        'https://api.open-meteo.com/v1/forecast?latitude=$latitude&longitude=$longitude'
        '&daily=weathercode,temperature_2m_max,temperature_2m_min'
        '&forecast_days=7',
      );
      final client = HttpClient();
      final request = await client.getUrl(uri);
      final response = await request.close().timeout(
        const Duration(seconds: 12),
      );
      final body = await response.transform(utf8.decoder).join();
      client.close();
      final data = jsonDecode(body) as Map<String, dynamic>;
      final daily = (data['daily'] as Map<String, dynamic>?) ?? const {};
      final times = (daily['time'] as List?)?.cast<String>() ?? const [];
      final codes = (daily['weathercode'] as List?)?.cast<int>() ?? const [];
      final maxes =
          (daily['temperature_2m_max'] as List?)?.cast<double>() ?? const [];
      final mins =
          (daily['temperature_2m_min'] as List?)?.cast<double>() ?? const [];
      final days = <WeatherDay>[];
      for (var i = 0; i < 7 && i < times.length; i++) {
        days.add(
          WeatherDay(
            date: times[i],
            code: codes.isNotEmpty ? codes[i] : 0,
            maxTemperature: maxes.isNotEmpty ? maxes[i] : 0,
            minTemperature: mins.isNotEmpty ? mins[i] : 0,
          ),
        );
      }
      if (!mounted) return;
      if (days.isNotEmpty) {
        setState(() {
          _days = days;
          _loading = false;
          _error = null;
        });
      } else {
        setState(() {
          _loading = false;
          _error = 'Données météo indisponibles.';
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = 'Données météo indisponibles.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Text(
                  '🌤️ Météo de la semaine',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (_loading)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: CircularProgressIndicator(),
                ),
              )
            else if (_error != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  _error!,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              )
            else if (_days.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  'Pas de données météo pour le moment.',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              )
            else
              ..._days.map((day) => _buildDayRow(context, day)),
          ],
        ),
      ),
    );
  }

  Widget _buildDayRow(BuildContext context, WeatherDay day) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Text(day.icon, style: const TextStyle(fontSize: 28)),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              day.label,
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
          Text(
            '${day.maxTemperature.round()}°',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(width: 8),
          Text(
            '${day.minTemperature.round()}°',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}
