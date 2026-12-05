import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'firebase_options.dart';
import 'models/spot_card.dart';
import 'services/offline_service.dart';
import 'services/pilot_seed_service.dart';
import 'services/notification_service.dart';
import 'services/theme_service.dart';
import 'services/user_service.dart';
import 'theme/app_theme.dart';
import 'screens/discover_screen.dart';
import 'screens/match_vibe_screen.dart';
import 'screens/pocket_guide_screen.dart';
import 'screens/add_gem_screen.dart';
import 'screens/onboarding_chat_screen.dart';
import 'screens/profile_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);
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
    const bool forceDebugAppCheck =
        bool.fromEnvironment('USE_DEBUG_APP_CHECK', defaultValue: true);
    final bool useDebugProvider = kDebugMode || forceDebugAppCheck;

    await FirebaseAppCheck.instance.activate(
      providerAndroid: useDebugProvider
          ? const AndroidDebugProvider()
          : const AndroidPlayIntegrityProvider(),
    );
    // Ping App Check to trigger debug provider initialization
    FirebaseAppCheck.instance.getToken(false).catchError((_) => null);
  } catch (e) {
    debugPrint('App Check activation skipped: $e');
  }

  try {
    await FirebaseAuth.instance.signInAnonymously();
    // Auto-sync App Check debug token to Firestore so developer can easily whitelist testers
    const channel = MethodChannel('com.innovotribe.locallens/app_check_debug');
    final token = await channel.invokeMethod<String>('getDebugSecret');
    if (token != null && token.isNotEmpty) {
      await UserService().syncDeviceDebugToken(token);
    }
  } catch (e) {
    debugPrint('Anonymous auth or token sync skipped: $e');
  }

  try {
    await PilotSeedService.seedPilotSpots();
  } catch (e) {
    debugPrint('Seed check skipped: $e');
  }
}

class NeighborhoodGuideApp extends StatefulWidget {
  const NeighborhoodGuideApp({super.key});

  @override
  State<NeighborhoodGuideApp> createState() => _NeighborhoodGuideAppState();
}

class _NeighborhoodGuideAppState extends State<NeighborhoodGuideApp> {
  bool _isOnboardingCompleted = false;

  @override
  void initState() {
    super.initState();
    _checkOnboarding();
  }

  void _checkOnboarding() {
    setState(() {
      _isOnboardingCompleted = UserService().hasCompletedOnboarding();
    });
  }

  void _handleOnboardingCompleted() {
    setState(() {
      _isOnboardingCompleted = true;
    });
  }

  void _handleResetOnboarding() {
    setState(() {
      _isOnboardingCompleted = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: ThemeService().themeModeNotifier,
      builder: (context, themeMode, _) {
        return MaterialApp(
          title: 'Neighborhood Guide',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          themeMode: themeMode,
          home: _isOnboardingCompleted
              ? MainNavigationShell(onResetOnboarding: _handleResetOnboarding)
              : OnboardingChatScreen(onCompleted: _handleOnboardingCompleted),
        );
      },
    );
  }
}

class MainNavigationShell extends StatefulWidget {
  final VoidCallback? onResetOnboarding;

  const MainNavigationShell({super.key, this.onResetOnboarding});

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

  void _openProfile(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ProfileScreen(
          onResetOnboarding: widget.onResetOnboarding,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final screens = [
      DiscoverScreen(
        onOpenWalkWithSpots: _openPocketGuideWithRoute,
        onOpenProfile: () => _openProfile(context),
      ),
      MatchVibeScreen(
        onStartWalk: _openPocketGuideWithRoute,
        onOpenProfile: () => _openProfile(context),
      ),
      PocketGuideScreen(
        initialRoute: _customRoute,
        onClearRoute: _clearRoute,
        onNavigateToMatchVibe: _navigateToMatchVibe,
        onOpenProfile: () => _openProfile(context),
      ),
      AddGemScreen(
        onOpenProfile: () => _openProfile(context),
      ),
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