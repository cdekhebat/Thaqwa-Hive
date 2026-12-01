import 'dart:convert';
import 'package:flutter/material.dart';
import 'page_session.dart';

RouteSettings rememberedPage(
  String page, [
  Map<String, String> values = const {},
]) => RouteSettings(name: 'remember:${jsonEncode({'page': page, ...values})}');

class PageRestoreObserver extends NavigatorObserver {
  PageRestoreObserver({
    String? Function(String)? read,
    void Function(String, String)? write,
    void Function(String)? clear,
  }) : _read = read ?? readPageSession,
       _write = write ?? writePageSession,
       _clear = clear ?? clearPageSession;
  final String? Function(String) _read;
  final void Function(String, String) _write;
  final void Function(String) _clear;
  String? _key;
  final _pages = <Route<dynamic>, String>{};

  List<Map<String, dynamic>> activate(String uid, String role) {
    _key = 'thaqwa.page.$uid.$role';
    _pages.clear();
    try {
      final saved = jsonDecode(_read(_key!) ?? '[]');
      if (saved is List) {
        return saved
            .whereType<Map>()
            .map((item) => Map<String, dynamic>.from(item))
            .toList();
      }
    } catch (_) {}
    return [];
  }

  void deactivate() {
    if (_key != null) _clear(_key!);
    _key = null;
    _pages.clear();
  }

  void _save() {
    if (_key == null) return;
    final pages = <Object>[];
    for (final value in _pages.values) {
      try {
        pages.add(jsonDecode(value));
      } catch (_) {}
    }
    _write(_key!, jsonEncode(pages));
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    final name = route.settings.name;
    if (name != null && name.startsWith('remember:')) {
      _pages[route] = name.substring('remember:'.length);
      _save();
    }
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (_pages.remove(route) != null) _save();
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (_pages.remove(route) != null) _save();
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    if (oldRoute != null) _pages.remove(oldRoute);
    final name = newRoute?.settings.name;
    if (newRoute != null && name != null && name.startsWith('remember:')) {
      _pages[newRoute] = name.substring('remember:'.length);
    }
    _save();
  }
}

final pageRestoreObserver = PageRestoreObserver();
