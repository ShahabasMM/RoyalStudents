import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'screens/login_screen.dart';
import 'screens/register_screen.dart';
import 'screens/home_screen.dart';
import 'screens/attendance_screen.dart';
import 'screens/timetable_screen.dart';
import 'screens/doubts_screen.dart';
import 'screens/announcements_screen.dart';
import 'screens/library_screen.dart';
import 'screens/syllabus_screen.dart';
import 'screens/leave_apply_screen.dart';
import 'screens/online_class_screen.dart';
import 'screens/internal_marks_screen.dart';
import 'screens/results_screen.dart';
import 'screens/addon_courses_screen.dart';
import 'screens/fee_stats_screen.dart';
import 'theme/app_theme.dart';
import 'screens/profile_screen.dart';
import 'screens/splash_screen.dart';
import 'screens/reset_password_screen.dart';
import 'services/app_navigation.dart';
import 'services/password_recovery_intent.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // ============================================================
  // SUPABASE INITIALIZATION
  // ============================================================

  await Supabase.initialize(
    url: 'https://mjkyncdqagdhgfzwqkko.supabase.co',
    publishableKey: 'sb_publishable_8kSWCn8IXEFIfuJ8CKwEiw_uEsLehgP',
    authOptions: const FlutterAuthClientOptions(
      // Keep the Supabase session in platform storage across app restarts.
      // Supabase Flutter defaults this to true, but make the app's intended
      // login behaviour explicit here.
      persistSession: true,
      autoRefreshToken: true,
    ),
  );

  runApp(const RoyalCollegeApp());
}

// ============================================================
// GLOBAL SUPABASE CLIENT
// ============================================================

final supabase = Supabase.instance.client;

// ============================================================
// ROYAL COLLEGE APP
// ============================================================

class RoyalCollegeApp extends StatefulWidget {
  const RoyalCollegeApp({super.key});

  @override
  State<RoyalCollegeApp> createState() => _RoyalCollegeAppState();
}

class _RoyalCollegeAppState extends State<RoyalCollegeApp> {
  StreamSubscription<AuthState>? _authSubscription;
  bool _passwordRecovery = false;

  @override
  void initState() {
    super.initState();
    _passwordRecovery = takePasswordRecoveryIntent();
    _authSubscription = supabase.auth.onAuthStateChange.listen((state) {
      if (state.event == AuthChangeEvent.passwordRecovery) {
        _openPasswordRecovery();
      }
    });
  }

  void _openPasswordRecovery() {
    if (_passwordRecovery) return;
    _passwordRecovery = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      appNavigatorKey.currentState?.pushNamedAndRemoveUntil(
        '/reset-password',
        (route) => false,
      );
    });
  }

  void _continueAfterRecovery() {
    _passwordRecovery = false;
    appNavigatorKey.currentState?.pushNamedAndRemoveUntil(
      '/home',
      (route) => false,
    );
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      navigatorKey: appNavigatorKey,
      scaffoldMessengerKey: appScaffoldMessengerKey,

      title: 'Royal College Student',

      // ========================================================
      // GLOBAL THEME + POPPINS
      // ========================================================

      theme: AppTheme.theme.copyWith(
        textTheme: GoogleFonts.poppinsTextTheme(
          AppTheme.theme.textTheme,
        ),
      ),

      // ========================================================
      // AUTH INITIAL ROUTE
      // ========================================================

      home: _passwordRecovery
          ? ResetPasswordScreen(
              onContinue: _continueAfterRecovery,
            )
          : const SplashScreen(),

      // ========================================================
      // ROUTES
      // ========================================================

      routes: {
        '/login': (_) => const LoginScreen(),
        '/reset-password': (_) => ResetPasswordScreen(
              onContinue: _continueAfterRecovery,
            ),
        '/register': (_) => const RegisterScreen(),
        '/home': (_) => const HomeScreen(),
        '/attendance': (_) => const AttendanceScreen(),
        '/timetable': (_) => const TimetableScreen(),
        '/doubts': (_) => const DoubtsScreen(),
        '/announcements': (_) => const AnnouncementsScreen(),
        '/library': (_) => const LibraryScreen(),
        '/syllabus': (_) => const SyllabusScreen(),
        '/leave': (_) => const LeaveApplyScreen(),
        '/online-class': (_) => const OnlineClassScreen(),
        '/internal-marks': (_) => const InternalMarksScreen(),
        '/results': (_) => const ResultsScreen(),
        '/addon-courses': (_) => const AddonCoursesScreen(),
        '/fee-stats': (_) => const FeeStatsScreen(),
        '/profile': (_) => const ProfileScreen(),
      },
    );
  }
}

// ============================================================
// AUTH GATE
// ============================================================

class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<AuthState>(
      stream: supabase.auth.onAuthStateChange,
      builder: (context, snapshot) {
        // ------------------------------------------------------
        // Check current session
        // ------------------------------------------------------

        // Prefer the latest auth event (including an explicit sign-out) and
        // use the restored session while the stream is attaching.
        final session = snapshot.hasData
            ? snapshot.data!.session
            : supabase.auth.currentSession;

        // ------------------------------------------------------
        // User is logged in
        // ------------------------------------------------------

        if (session != null) {
          return const HomeScreen();
        }

        // ------------------------------------------------------
        // User is not logged in
        // ------------------------------------------------------

        return const LoginScreen();
      },
    );
  }
}
