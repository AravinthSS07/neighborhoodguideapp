import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'firebase_options.dart';
import 'models/spot_card.dart';
import 'services/offline_service.dart';
import 'services/pilot_seed_service.dart';
import 'services/notification_service.dart';
import 'screens/discover_screen.dart';
import 'screens/match_vibe_screen.dart';
import 'screens/pocket_guide_screen.dart';
import 'screens/add_gem_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Hive.initFlutter();
  await Hive.openBox(OfflineService.boxName);

  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  } catch (e) {
    debugPrint('Offline or Firebase init skipped: $e');
  }

  // Launch UI immediately so the user never sees a black/blank waiting screen
  runApp(const NeighborhoodGuideApp());

  // Run remote authentication and seed checks in the background without blocking the UI
  _initBackgroundServices();
}

Future<void> _initBackgroundServices() async {
  try {
    await FirebaseAppCheck.instance.activate(
      providerAndroid: const AndroidDebugProvider(),
    );
    await FirebaseAuth.instance.signInAnonymously();
    await PilotSeedService.seedPilotSpots();
  } catch (e) {
    debugPrint('Background services init skipped: $e');
  }
}

class NeighborhoodGuideApp extends StatelessWidget {
  const NeighborhoodGuideApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Neighborhood Guide',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorSchemeSeed: Colors.teal,
        useMaterial3: true,
      ),
      home: const MainNavigationShell(),
    );
  }
}

class MainNavigationShell extends StatefulWidget {
  const MainNavigationShell({super.key});

  @override
  State<MainNavigationShell> createState() => _MainNavigationShellState();
}

class _MainNavigationShellState extends State<MainNavigationShell> {
  int _selectedIndex = 0; // Opens on Explore (DiscoverScreen)
  List<SpotCard>? _customRoute;

  @override
  void initState() {
    super.initState();
    NotificationService().initialize(
      onStopWalk: () {
        _clearRoute();
        OfflineService().clearActiveWalk();
      },
    );
  }

  void _openPocketGuideWithRoute(List<SpotCard> route) {
    setState(() {
      _customRoute = route;
      _selectedIndex = 2; // Switch to Pocket Guide tab
    });
  }

  void _clearRoute() {
    NotificationService().cancelWalkNotification();
    setState(() {
      _customRoute = null;
    });
  }

  void _navigateToMatchVibe() {
    setState(() {
      _selectedIndex = 1;
    });
  }

  @override
  Widget build(BuildContext context) {
    final screens = [
      DiscoverScreen(onOpenWalkWithSpots: _openPocketGuideWithRoute),
      MatchVibeScreen(onStartWalk: _openPocketGuideWithRoute),
      PocketGuideScreen(
        initialRoute: _customRoute,
        onClearRoute: _clearRoute,
        onNavigateToMatchVibe: _navigateToMatchVibe,
      ),
      const AddGemScreen(),
    ];

    return Scaffold(
      body: screens[_selectedIndex],
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: (index) {
          setState(() => _selectedIndex = index);
        },
        destinations: const [
          NavigationDestination(icon: Icon(Icons.near_me), label: 'Explore'),
          NavigationDestination(icon: Icon(Icons.explore), label: 'Match Vibe'),
          NavigationDestination(icon: Icon(Icons.map), label: 'Pocket Guide'),
          NavigationDestination(
            icon: Icon(Icons.add_location_alt),
            label: 'Add Gem',
          ),
        ],
      ),
    );
  }
}