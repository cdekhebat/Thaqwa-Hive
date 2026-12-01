import 'package:flutter/material.dart';
import 'package:lucide_icons/lucide_icons.dart';
import '../core/app_theme.dart';

class AppearanceSwitch extends StatelessWidget {
  const AppearanceSwitch({super.key});
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: darkMode,
    builder: (context, dark, _) => SwitchListTile(
      secondary: Icon(dark ? LucideIcons.moon : LucideIcons.sun, size: 20),
      title: const Text('Dark mode'),
      value: dark,
      onChanged: setDarkMode,
    ),
  );
}

class SettingsButton extends StatelessWidget {
  const SettingsButton({super.key, required this.onLogout});
  final VoidCallback onLogout;
  @override
  Widget build(BuildContext context) => PopupMenuButton<String>(
    tooltip: 'Settings',
    icon: const Icon(LucideIcons.settings),
    onSelected: (value) {
      if (value == 'theme') setDarkMode(!darkMode.value);
      if (value == 'logout') onLogout();
    },
    itemBuilder: (_) => [
      CheckedPopupMenuItem(
        value: 'theme',
        checked: darkMode.value,
        child: const Text('Dark mode'),
      ),
      const PopupMenuItem(
        value: 'logout',
        child: ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(LucideIcons.logOut, size: 19),
          title: Text('Log out'),
        ),
      ),
    ],
  );
}
