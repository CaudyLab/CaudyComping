import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'data/database.dart';
import 'providers/accessories_provider.dart';
import 'providers/app_state.dart';
import 'providers/auth_provider.dart';
import 'providers/offline_maps_provider.dart';
import 'providers/recipes_provider.dart';
import 'providers/steps_provider.dart';
import 'screens/splash_screen.dart';
import 'services/location_service.dart';
import 'services/photo_service.dart';
import 'services/tile_cache.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Prépare le cache disque des tuiles pour la carte hors-ligne.
  try {
    await TileCacheService.instance.initialize();
  } catch (_) {
    // Sans cache disque, la carte reste utilisable en ligne.
  }
  runApp(const CaudyApp());
}

class CaudyApp extends StatelessWidget {
  const CaudyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        Provider<AppDatabase>.value(value: AppDatabase.instance),
        Provider<PhotoService>(create: (_) => PhotoService()),
        Provider<LocationService>(create: (_) => LocationService()),
        ChangeNotifierProvider<AuthProvider>(
          create: (context) => AuthProvider(context.read<AppDatabase>())..load(),
        ),
        ChangeNotifierProvider<SpotsProvider>(
          create: (context) => SpotsProvider(
            context.read<AppDatabase>(),
            context.read<PhotoService>(),
          )..load(),
        ),
        ChangeNotifierProvider<ItinerariesProvider>(
          create: (context) =>
              ItinerariesProvider(context.read<AppDatabase>())..load(),
        ),
        ChangeNotifierProvider<RecipesProvider>(
          create: (context) => RecipesProvider(
            context.read<AppDatabase>(),
            context.read<PhotoService>(),
          )..load(),
        ),
        ChangeNotifierProvider<AccessoriesProvider>(
          create: (context) =>
              AccessoriesProvider(context.read<AppDatabase>())..load(),
        ),
        ChangeNotifierProvider<OfflineMapsProvider>(
          create: (context) =>
              OfflineMapsProvider(context.read<AppDatabase>())..load(),
        ),
        ChangeNotifierProvider<TrackingProvider>(
          create: (context) => TrackingProvider(
            context.read<AppDatabase>(),
            context.read<LocationService>(),
            context.read<ItinerariesProvider>(),
          ),
        ),
        ChangeNotifierProvider<StepsProvider>(
          create: (context) =>
              StepsProvider(context.read<AppDatabase>())..load(),
        ),
        ChangeNotifierProvider<MapFocus>(create: (_) => MapFocus()),
      ],
      child: MaterialApp(
        title: 'Caudy Comping',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          useMaterial3: true,
          colorScheme: ColorScheme.fromSeed(
            seedColor: const Color(0xFF2E7D32),
            brightness: Brightness.light,
          ),
          scaffoldBackgroundColor: const Color(0xFFF7F3EC),
          appBarTheme: const AppBarTheme(centerTitle: true, elevation: 0),
          inputDecorationTheme: const InputDecorationTheme(
            border: OutlineInputBorder(),
          ),
          cardTheme: CardThemeData(
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.all(Radius.circular(16)),
            ),
          ),
        ),
        home: const SplashScreen(),
      ),
    );
  }
}
