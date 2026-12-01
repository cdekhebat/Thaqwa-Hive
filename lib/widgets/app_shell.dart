import 'package:flutter/material.dart';

import '../core/responsive.dart';
import 'appearance_settings.dart';

class AppShell extends StatelessWidget {
  const AppShell({
    super.key,
    required this.title,
    required this.subtitle,
    required this.onLogout,
    required this.child,
    this.actions = const [],
  });

  final String title;
  final String subtitle;
  final VoidCallback onLogout;
  final Widget child;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
            Text(
              subtitle,
              style: TextStyle(
                fontSize: 12,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        actions: [
          ...actions,
          SettingsButton(onLogout: onLogout),
        ],
      ),
      body: ResponsiveContent(child: child),
    );
  }
}
