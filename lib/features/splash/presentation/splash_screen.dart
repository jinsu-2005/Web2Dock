import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

/// Minimal splash view (zero artificial delay; only used if explicitly routed).
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.go('/');
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Image.asset('AppIcon.png', width: 96, height: 96),
      ),
    );
  }
}
