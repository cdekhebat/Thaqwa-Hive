import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../models/app_user.dart';
import '../../services/auth_service.dart';
import '../../core/page_restore_observer.dart';
import '../auth/login_screen.dart';
import 'page_restorer.dart';
import 'role_router.dart';

class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = AuthService(FirebaseAuth.instance, FirebaseFirestore.instance);
    return StreamBuilder<User?>(
      stream: auth.authChanges(),
      builder: (context, snapshot) {
        final user = snapshot.data;
        if (user == null) {
          if (snapshot.connectionState != ConnectionState.waiting) {
            pageRestoreObserver.deactivate();
          }
          return LoginScreen(auth: auth);
        }
        return StreamBuilder<AppUser?>(
          stream: auth.watchProfile(user.uid),
          builder: (context, profileSnapshot) {
            if (profileSnapshot.connectionState == ConnectionState.waiting) {
              return _StartupStatus(
                message: 'Opening Thaqwa Hive...',
                onLogout: auth.logout,
              );
            }
            if (profileSnapshot.hasError) {
              return _StartupStatus(
                message:
                    'Could not load your profile. Check internet, Firestore rules, and Firebase setup.',
                detail: '${profileSnapshot.error}',
                onLogout: auth.logout,
              );
            }
            final profile = profileSnapshot.data;
            if (profile == null) {
              return LoginScreen(
                auth: auth,
                message: 'No Firestore profile found for this account.',
              );
            }
            if (!profile.active) {
              return _StartupStatus(
                message: profile.deleted
                    ? 'Your staff access has been removed. Contact the owner.'
                    : 'Your account is awaiting admin approval.',
                onLogout: auth.logout,
              );
            }
            return PageRestorer(
              key: ValueKey(
                '${profile.uid}/${profile.role}/${profile.branchId}',
              ),
              user: profile,
              child: RoleRouter(user: profile, auth: auth),
            );
          },
        );
      },
    );
  }
}

class _StartupStatus extends StatelessWidget {
  const _StartupStatus({
    required this.message,
    required this.onLogout,
    this.detail,
  });

  final String message;
  final String? detail;
  final Future<void> Function() onLogout;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CircularProgressIndicator(),
              const SizedBox(height: 18),
              Text(message, textAlign: TextAlign.center),
              if (detail != null) ...[
                const SizedBox(height: 8),
                Text(
                  detail!,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
              const SizedBox(height: 16),
              OutlinedButton(
                onPressed: onLogout,
                child: const Text('Log out and retry'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
