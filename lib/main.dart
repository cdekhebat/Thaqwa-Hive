import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'core/app_theme.dart';
import 'core/responsive.dart';
import 'core/page_restore_observer.dart';
import 'firebase_options.dart';
import 'screens/home/auth_gate.dart';
import 'services/notification_service.dart';
import 'widgets/thaqwa_logo.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (!kIsWeb) {
    FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
  }
  runApp(const ThaqwaHiveApp());
}

class ThaqwaHiveApp extends StatelessWidget {
  const ThaqwaHiveApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: darkMode,
      builder: (context, dark, _) => MaterialApp(
        debugShowCheckedModeBanner: false,
        title: 'Thaqwa Hive',
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        themeMode: dark ? ThemeMode.dark : ThemeMode.light,
        navigatorObservers: [pageRestoreObserver],
        builder: (context, child) =>
            AppViewport(child: child ?? const SizedBox.shrink()),
        home: const FirebaseStartupGate(),
      ),
    );
  }
}

class FirebaseStartupGate extends StatefulWidget {
  const FirebaseStartupGate({super.key});

  @override
  State<FirebaseStartupGate> createState() => _FirebaseStartupGateState();
}

class _FirebaseStartupGateState extends State<FirebaseStartupGate> {
  late Future<void> startup;

  @override
  void initState() {
    super.initState();
    startup = _initializeFirebase();
  }

  Future<void> _initializeFirebase() =>
      _initializeServices().timeout(const Duration(seconds: 12));

  Future<void> _initializeServices() async {
    if (kIsWeb) {
      await Firebase.initializeApp(options: DefaultFirebaseOptions.web);
    } else {
      await Firebase.initializeApp();
    }
    await NotificationService.instance.initialize();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<void>(
      future: startup,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.done &&
            !snapshot.hasError) {
          return const AuthGate();
        }
        if (snapshot.hasError) {
          return StartupStatus(
            title: 'Firebase setup problem',
            message:
                'The app opened, but Firebase did not initialize. Check the Firebase configuration and internet connection.',
            detail: '${snapshot.error}',
            retryLabel: 'Try again',
            onRetry: () => setState(() => startup = _initializeFirebase()),
          );
        }
        return const StartupStatus(
          title: 'Thaqwa Hive',
          message: 'Starting app...',
        );
      },
    );
  }
}

class StartupStatus extends StatelessWidget {
  const StartupStatus({
    super.key,
    required this.title,
    required this.message,
    this.detail,
    this.retryLabel,
    this.onRetry,
  });

  final String title;
  final String message;
  final String? detail;
  final String? retryLabel;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(width: 320, child: ThaqwaLogo()),
              const SizedBox(height: 24),
              const CircularProgressIndicator(),
              const SizedBox(height: 18),
              Text(
                title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 8),
              Text(message, textAlign: TextAlign.center),
              if (detail != null) ...[
                const SizedBox(height: 8),
                Text(
                  detail!,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
              if (onRetry != null) ...[
                const SizedBox(height: 16),
                OutlinedButton(
                  onPressed: onRetry,
                  child: Text(retryLabel ?? 'Retry'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
