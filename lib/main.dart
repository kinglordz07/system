// ignore_for_file: deprecated_member_use, unrelated_type_equality_checks

import 'package:codexhub01/collabscreen/lobby.dart';
import 'package:flutter/material.dart';
import 'package:codexhub01/parts/code_editor.dart';
import 'package:codexhub01/parts/friendlist.dart';
import 'package:codexhub01/parts/learning_tools.dart';
import 'package:codexhub01/parts/mentorship.dart';
import 'package:codexhub01/parts/profilescreen.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:codexhub01/parts/log_in.dart';
import 'package:codexhub01/utils/resetpasscallback.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:codexhub01/utils/forgotpass.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'dart:async'; // Add this import for StreamSubscription

bool isOffline = false;

final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();
final supabase = Supabase.instance.client;
final ValueNotifier<ThemeMode> themeNotifier = ValueNotifier(ThemeMode.light);

Future<void> loadUserTheme(String userId) async {
  try {
    final supabase = Supabase.instance.client;
    final response = await supabase
        .from('profiles')
        .select('is_dark_mode')
        .eq('id', userId)
        .maybeSingle();

    if (response != null && response['is_dark_mode'] == true) {
      themeNotifier.value = ThemeMode.dark;
    } else {
      themeNotifier.value = ThemeMode.light;
    }
  } catch (e) {
    ('Error loading user theme: $e');
    themeNotifier.value = ThemeMode.light;
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Detect connection
  final connectivityResult = await Connectivity().checkConnectivity();
  isOffline = connectivityResult == ConnectivityResult.none;

  // Set up error handling
  FlutterError.onError = (FlutterErrorDetails details) {
    debugPrint('Caught error: ${details.exception}');
  };

  final prefs = await SharedPreferences.getInstance();
  final isDark = prefs.getBool('isDarkMode') ?? false;
  themeNotifier.value = isDark ? ThemeMode.dark : ThemeMode.light;

  // Initialize Supabase (but don't block app if it fails)
  try {
    const url = 'https://ohvelhlrehojqrvaqsim.supabase.co';
    const anonKey =
        'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6Im9odmVsaGxyZWhvanFydmFxc2ltIiwicm9sZSI6ImFub24iLCJpYXQiOjE3NTQ0ODExMTIsImV4cCI6MjA3MDA1NzExMn0.qo4Cd5B8IzcYZ-I5aVDsqYo3l1DAwwWF_fauNAVu1BE';

    assert(
      url.isNotEmpty && anonKey.isNotEmpty,
      'Supabase credentials are missing',
    );

    await Supabase.initialize(url: url, anonKey: anonKey);
    debugPrint('Supabase initialized successfully');
  } catch (e, stackTrace) {
    debugPrint('Failed to initialize Supabase: $e');
    debugPrint('Stack trace: $stackTrace');
    isOffline = true; // Force offline mode if Supabase fails
  }

  runApp(const CodeHubApp());
}

class CodeHubApp extends StatelessWidget {
  const CodeHubApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: themeNotifier,
      builder: (context, themeMode, child) {
        return MaterialApp(
          title: 'CodeXHub',
          debugShowCheckedModeBanner: false,
          navigatorKey: navigatorKey,
          theme: ThemeData(
            primarySwatch: Colors.indigo,
            scaffoldBackgroundColor: Colors.grey[100],
            appBarTheme: const AppBarTheme(
              backgroundColor: Colors.indigo,
              foregroundColor: Colors.white,
              elevation: 4,
              centerTitle: true,
            ),
          ),
          darkTheme: ThemeData.dark().copyWith(
            primaryColor: Colors.indigo,
            scaffoldBackgroundColor: Colors.grey[900],
            appBarTheme: const AppBarTheme(
              backgroundColor: Colors.indigo,
              foregroundColor: Colors.white,
            ),
            cardTheme: CardThemeData(
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
          ),
          themeMode: themeMode,
          initialRoute: '/',
          routes: {
            '/': (context) => const SignIn(),
            '/forgot-password': (context) => const ForgotPasswordScreen(),
            '/reset-callback': (context) => const ResetPasswordCallback(),
            '/dashboard': (context) => DashboardScreen(), // Add direct dashboard route
          },
          onGenerateRoute: (settings) {
            if (settings.name == '/reset-callback') {
              final Uri? uri = settings.arguments as Uri?;
              return MaterialPageRoute(
                builder: (context) => const ResetPasswordCallback(),
                settings: RouteSettings(
                  name: '/reset-callback',
                  arguments: uri,
                ),
              );
            }
            return null;
          },
        );
      },
    );
  }
}

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  bool _isOffline = false;
  late StreamSubscription<List<ConnectivityResult>> _connectivitySubscription;

  final List<Map<String, dynamic>> menuItems = [
    {
      'title': 'Collaboration Lobby',
      'icon': Icons.group_work,
      'route': CollabLobbyScreen(),
      'offlineAllowed': false,
    },
    {
      'title': 'Mentorship',
      'icon': Icons.support_agent,
      'route': MentorshipScreen(),
      'offlineAllowed': false,
    },
    {
      'title': 'Code Editor',
      'icon': Icons.code,
      'route': CollabCodeEditorScreen(roomId: 'local_editor_${DateTime.now().millisecondsSinceEpoch}'),
      'offlineAllowed': true,
    },
    {
      'title': 'User Profile',
      'icon': Icons.account_circle,
      'route': ProfileScreen(themeNotifier: themeNotifier),
      'offlineAllowed': true,
    },
    {
      'title': 'Friend List',
      'icon': Icons.people_outline,
      'route': FriendList(),
      'offlineAllowed': false,
    },
    {
      'title': 'Learning Tools',
      'icon': Icons.book_outlined,
      'route': LearningTools(),
      'offlineAllowed': true,
    },
  ];

  @override
  void initState() {
    super.initState();
    _checkConnectivity();
    _connectivitySubscription = Connectivity().onConnectivityChanged.listen(
          (List<ConnectivityResult> results) {
        setState(() {
          _isOffline = results.isEmpty || results.contains(ConnectivityResult.none);
        });
      },
    );
  }

  @override
  void dispose() {
    _connectivitySubscription.cancel();
    super.dispose();
  }

  Future<void> _checkConnectivity() async {
    final List<ConnectivityResult> results = await Connectivity().checkConnectivity();
    setState(() {
      _isOffline = results.isEmpty || results.contains(ConnectivityResult.none);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('CodeXHub Dashboard'),
        automaticallyImplyLeading: false,
        actions: [
          if (_isOffline)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8.0),
              child: Row(
                children: [
                  Icon(Icons.offline_bolt, color: Colors.amber),
                  SizedBox(width: 4),
                  Text(
                    'Offline',
                    style: TextStyle(
                      color: Colors.amber,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          children: [
            if (_isOffline)
              Container(
                width: double.infinity,
                padding: EdgeInsets.all(12),
                margin: EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: Colors.amber.withOpacity(0.1),
                  border: Border.all(color: Colors.amber),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    Icon(Icons.info_outline, color: Colors.amber, size: 20),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'You are currently offline. Some features may be limited.',
                        style: TextStyle(
                          color: Colors.amber,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            Expanded(
              child: GridView.builder(
                itemCount: menuItems.length,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  crossAxisSpacing: 16,
                  mainAxisSpacing: 16,
                  childAspectRatio: 1,
                ),
                itemBuilder: (context, index) => DashboardTile(
                  title: menuItems[index]['title'] as String,
                  iconData: menuItems[index]['icon'] as IconData,
                  screen: menuItems[index]['route'] as Widget,
                  offlineAllowed: menuItems[index]['offlineAllowed'] as bool,
                  isOffline: _isOffline,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class DashboardTile extends StatelessWidget {
  final String title;
  final IconData iconData;
  final Widget screen;
  final bool offlineAllowed;
  final bool isOffline;

  const DashboardTile({
    super.key,
    required this.title,
    required this.iconData,
    required this.screen,
    required this.offlineAllowed,
    required this.isOffline,
  });

  @override
  Widget build(BuildContext context) {
    final bool isDisabled = isOffline && !offlineAllowed;
    
    return Card(
      color: isDisabled ? Colors.grey[300] : null,
      child: InkWell(
        onTap: isDisabled 
            ? null
            : () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (context) => screen),
                );
              },
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Stack(
                children: [
                  Icon(
                    iconData, 
                    size: 40, 
                    color: isDisabled ? Colors.grey : Colors.indigo
                  ),
                  if (isDisabled)
                    Positioned(
                      right: 0,
                      child: Icon(
                        Icons.offline_bolt,
                        size: 16,
                        color: Colors.amber,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                title,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                  color: isDisabled ? Colors.grey : null,
                ),
              ),
              if (isDisabled) ...[
                const SizedBox(height: 4),
                Text(
                  'Offline Only',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 10,
                    color: Colors.grey[600],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}