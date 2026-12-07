import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/app_state.dart';
import 'accessories_screen.dart';
import 'dashboard_screen.dart';
import 'itineraries_screen.dart';
import 'map_screen.dart';
import 'recipes_screen.dart';
import 'spots_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _index = 0;

  static const List<Widget> _pages = <Widget>[
    DashboardScreen(onNavigate: _noopNavigate),
    MapScreen(),
    SpotsScreen(),
    ItinerariesScreen(),
    RecipesScreen(),
    AccessoriesScreen(),
  ];

  static void _noopNavigate(int index) {}

  @override
  void initState() {
    super.initState();
    context.read<MapFocus>().addListener(_onMapFocus);
  }

  @override
  void dispose() {
    context.read<MapFocus>().removeListener(_onMapFocus);
    super.dispose();
  }

  void _onMapFocus() {
    if (context.read<MapFocus>().target != null && mounted) {
      setState(() => _index = 1);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pages = <Widget>[
      DashboardScreen(
        onNavigate: (index) => setState(() => _index = index),
      ),
      ..._pages.skip(1),
    ];

    return Scaffold(
      body: IndexedStack(index: _index, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (index) => setState(() => _index = index),
        labelBehavior: NavigationDestinationLabelBehavior.onlyShowSelected,
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home),
            label: 'Accueil',
          ),
          NavigationDestination(
            icon: Icon(Icons.map_outlined),
            selectedIcon: Icon(Icons.map),
            label: 'Carte',
          ),
          NavigationDestination(
            icon: Icon(Icons.place_outlined),
            selectedIcon: Icon(Icons.place),
            label: 'Spots',
          ),
          NavigationDestination(
            icon: Icon(Icons.route_outlined),
            selectedIcon: Icon(Icons.route),
            label: 'Trajets',
          ),
          NavigationDestination(
            icon: Icon(Icons.restaurant_menu_outlined),
            selectedIcon: Icon(Icons.restaurant_menu),
            label: 'Recettes',
          ),
          NavigationDestination(
            icon: Icon(Icons.shopping_bag_outlined),
            selectedIcon: Icon(Icons.shopping_bag),
            label: 'Achats',
          ),
        ],
      ),
    );
  }
}
