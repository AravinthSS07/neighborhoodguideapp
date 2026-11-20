import 'package:material_ui/material_ui.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'firebase_options.dart';
import 'services/pilot_seed_service.dart';
import 'screens/match_vibe_screen.dart';
import 'screens/pocket_guide_screen.dart';
import 'screens/add_gem_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Hive.initFlutter();

  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );

    await FirebaseAppCheck.instance.activate(
      providerAndroid: const AndroidDebugProvider(),
    );

    await FirebaseAuth.instance.signInAnonymously();
  } catch (e) {
    debugPrint('Firebase init error: $e');
  }

  runApp(const NeighborhoodGuideApp());
}

class NeighborhoodGuideApp extends StatelessWidget {
  const NeighborhoodGuideApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Neighborhood Guide',
      debugShowCheckedModeBanner: false,
      locale: const Locale('en', 'US'),
      localizationsDelegates: const [
        DefaultMaterialLocalizations.delegate,
        DefaultWidgetsLocalizations.delegate,
      ],
      supportedLocales: const [
        Locale('en', 'US'),
        Locale('en', 'IN'),
      ],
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
  int _selectedIndex = 1;

  final List<Widget> _screens = const [
    MatchVibeScreen(),
    PocketGuideScreen(),
    AddGemScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: _screens[_selectedIndex],
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: (index) {
          setState(() => _selectedIndex = index);
        },
        destinations: const [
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