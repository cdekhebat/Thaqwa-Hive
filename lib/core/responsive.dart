import 'package:flutter/material.dart';

class AppBreakpoints {
  const AppBreakpoints._();

  static const compact = 600.0;
  static const desktop = 1024.0;
  static const workspace = 1120.0;
  static const canvas = 1440.0;
}

/// Keeps very wide browser windows readable while remaining full-screen on
/// phones and tablets.
class AppViewport extends StatelessWidget {
  const AppViewport({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth > AppBreakpoints.canvas
            ? AppBreakpoints.canvas
            : constraints.maxWidth;
        return ColoredBox(
          color: Theme.of(context).scaffoldBackgroundColor,
          child: Center(
            child: SizedBox(
              width: width,
              height: constraints.maxHeight,
              child: child,
            ),
          ),
        );
      },
    );
  }
}

/// A bounded body for list- and form-based operational screens.
class ResponsiveContent extends StatelessWidget {
  const ResponsiveContent({
    super.key,
    required this.child,
    this.maxWidth = AppBreakpoints.workspace,
  });

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth > maxWidth
            ? maxWidth
            : constraints.maxWidth;
        return Center(
          child: SizedBox(
            width: width,
            height: constraints.maxHeight,
            child: child,
          ),
        );
      },
    );
  }
}
