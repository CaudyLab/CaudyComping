import 'package:flutter/material.dart';

import 'login_screen.dart';

/// Premier écran : l'image d'ouverture de l'application.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 3),
  )..forward();

  @override
  void initState() {
    super.initState();
    _openLogin();
  }

  Future<void> _openLogin() async {
    await Future<void>.delayed(const Duration(milliseconds: 2400));
    if (!mounted) return;
    await Navigator.of(context).pushReplacement(
      PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 600),
        pageBuilder: (_, _, _) => const LoginScreen(),
        transitionsBuilder: (_, animation, _, child) =>
            FadeTransition(opacity: animation, child: child),
      ),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFEFE6E1),
      body: AnimatedBuilder(
        animation: _controller,
        builder: (context, child) {
          final value = Curves.easeOut.transform(_controller.value);
          return Opacity(
            opacity: value.clamp(0.0, 1.0),
            child: Transform.scale(scale: 1 + 0.03 * value, child: child),
          );
        },
        child: SizedBox.expand(
          child: Image.asset(
            'assets/images/splash.jpg',
            fit: BoxFit.contain,
            alignment: Alignment.center,
          ),
        ),
      ),
    );
  }
}
