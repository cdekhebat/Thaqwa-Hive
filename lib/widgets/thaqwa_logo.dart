import 'package:flutter/material.dart';

class ThaqwaLogo extends StatelessWidget {
  const ThaqwaLogo({super.key});

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(8),
    child: Container(
      color: Colors.white,
      height: 110,
      child: Image.asset(
        'assets/branding/thaqwa_malaysia.png',
        fit: BoxFit.cover,
        semanticLabel: 'Thaqwa Malaysia logo',
      ),
    ),
  );
}
