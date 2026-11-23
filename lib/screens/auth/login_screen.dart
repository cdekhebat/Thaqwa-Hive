import 'package:flutter/material.dart';

import '../../core/app_theme.dart';
import '../../services/auth_service.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, required this.auth, this.message});

  final AuthService auth;
  final String? message;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final email = TextEditingController();
  final password = TextEditingController();
  bool loading = false;
  String? error;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.dark,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'THAQWA HIVE',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: AppColors.brightGreen,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Branch Ops',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 42,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Fast ordering, sales reporting, and driver tracking.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Color(0xFFADCEBE)),
                  ),
                  const SizedBox(height: 32),
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0C2B1E),
                      borderRadius: BorderRadius.circular(24),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _darkField(email, 'Email'),
                        const SizedBox(height: 12),
                        _darkField(password, 'Password', obscure: true),
                        const SizedBox(height: 14),
                        ElevatedButton(
                          onPressed: loading
                              ? null
                              : () => _submit(signUp: false),
                          child: Text(loading ? 'Please wait...' : 'Log In'),
                        ),
                        const SizedBox(height: 10),
                        OutlinedButton(
                          onPressed: loading
                              ? null
                              : () => _submit(signUp: true),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.white,
                            side: const BorderSide(color: Color(0xFF34885D)),
                          ),
                          child: const Text('Create Account'),
                        ),
                        if ((error ?? widget.message) != null) ...[
                          const SizedBox(height: 12),
                          Text(
                            error ?? widget.message!,
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: Color(0xFFFFC2C2)),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _darkField(
    TextEditingController controller,
    String hint, {
    bool obscure = false,
  }) {
    return TextField(
      controller: controller,
      obscureText: obscure,
      style: const TextStyle(color: Colors.white),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(color: Color(0xFFA2C3B3)),
        fillColor: const Color(0xFF082016),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: const BorderSide(color: Color(0xFF2A5E42)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: const BorderSide(color: AppColors.brightGreen),
        ),
      ),
    );
  }

  Future<void> _submit({required bool signUp}) async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      if (signUp) {
        await widget.auth.signUp(email.text.trim(), password.text);
      } else {
        await widget.auth.login(email.text.trim(), password.text);
      }
    } catch (e) {
      setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }
}
