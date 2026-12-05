import 'package:firebase_core/firebase_core.dart';
import 'package:material_ui/material_ui.dart';

import 'core/data/app_repository.dart';
import 'core/data/app_scope.dart';
import 'core/data/firestore_service.dart';
import 'core/firebase/auth_service.dart';
import 'core/firebase/firebase_options.dart';
import 'core/theme/app_theme.dart';
import 'features/auth/auth_screens.dart';
import 'features/shell/app_shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Firebase is optional: if initialization fails (no network, missing native
  // config) the app still runs in local demo mode rather than showing a blank
  // screen.
  AuthService? auth;
  FirestoreService? cloud;
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    auth = AuthService();
    cloud = FirestoreService();
  } catch (e) {
    debugPrint('Firebase init failed, running in local mode: $e');
  }

  runApp(WisedonaApp(authService: auth, firestoreService: cloud));
}

/// Root widget: owns the repository and routes between auth and the shell.
class WisedonaApp extends StatefulWidget {
  const WisedonaApp({super.key, this.authService, this.firestoreService});

  /// When null the app runs in local demo mode (used by widget tests).
  final AuthService? authService;

  /// Shared Firestore backend. Null in local demo mode, which keeps widget
  /// tests hermetic.
  final FirestoreService? firestoreService;

  @override
  State<WisedonaApp> createState() => _WisedonaAppState();
}

class _WisedonaAppState extends State<WisedonaApp> {
  final AppRepository _repo = AppRepository();
  bool _splashDone = false;

  @override
  void initState() {
    super.initState();
    _repo.authService = widget.authService;
    _repo.firestoreService = widget.firestoreService;
    _repo.load();
  }

  @override
  void dispose() {
    _repo.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AppScope(
      repository: _repo,
      child: MaterialApp(
        title: 'Wisedona 360',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        // Only the auth gate listens to the repository. The shell and its
        // tabs subscribe individually via AppScope, so a wallet update no
        // longer rebuilds every screen in the app.
        home: _splashDone
            ? _AuthGate(repository: _repo)
            : SplashScreen(
                onContinue: () => setState(() => _splashDone = true),
              ),
      ),
    );
  }
}

/// Routes between login and the shell, rebuilding only when sign-in state
/// changes rather than on every repository notification.
class _AuthGate extends StatelessWidget {
  const _AuthGate({required this.repository});

  final AppRepository repository;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: repository,
      builder: (context, _) {
        if (!repository.isSignedIn) {
          return LoginScreen(onSignedIn: () {});
        }
        return const AppShell();
      },
    );
  }
}
