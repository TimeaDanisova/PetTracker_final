import 'package:flutter/material.dart';
import '../pets/pets_screen.dart';
import '../map/map_screen.dart';
import '../activity/activity_screen.dart';
import '../settings/settings_screen.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;
  int? selectedDeviceId;

  void selectDevice(int id) {
    setState(() {
      selectedDeviceId = id;
    });
  }

  void _handleViewerLeft() {
    setState(() {
      selectedDeviceId = null; // Odznačíme obojok
      _index = 0;             // Prepne na "Moje zvieratá"
    });
  }

  void _handleDeviceDeleted(int id) {
    setState(() {
      selectedDeviceId = null; // Vymažeme vybrané ID
      _index = 0;              // Prepne na "Moje zvieratá"
    });
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      PetsScreen(
        selectedDeviceId: selectedDeviceId,
        onSelectDevice: selectDevice,
      ),
      MapScreen(
        deviceId: selectedDeviceId,
        onGoActivity: () => setState(() => _index = 2),
        onGoSettings: () => setState(() => _index = 3),
      ),
      ActivityScreen(deviceId: selectedDeviceId),
      SettingsScreen(
        deviceId: selectedDeviceId, 
        onViewerLeft: _handleViewerLeft, // Pošleme callback dolu
        onDeleted: _handleDeviceDeleted,
      ),
    ];

    return Scaffold(
      body: pages[_index],
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.pets), label: 'Moje zvieratá'),
          NavigationDestination(icon: Icon(Icons.map), label: 'Mapa'),
          NavigationDestination(icon: Icon(Icons.bar_chart), label: 'Aktivita'),
          NavigationDestination(icon: Icon(Icons.settings), label: 'Nastavenia'),
        ],
      ),
    );
  }
}