import 'package:flutter/material.dart';
import 'theme_util.dart';

// ============================================================
// Splash Screen - layar pembuka saat app pertama dibuka
// Menampilkan logo + nama app dengan animasi, lalu callback
// ke onDone (setelah ~1.8s) untuk melanjutkan ke login/home.
// ============================================================

class SplashScreen extends StatefulWidget {
  final VoidCallback onDone;
  const SplashScreen({super.key, required this.onDone});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _fade;
  late final Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );
    _fade = CurvedAnimation(parent: _controller, curve: Curves.easeOut);
    _scale = Tween<double>(
      begin: 0.8,
      end: 1.0,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOut));
    _controller.forward().then((_) {
      if (mounted) {
        Future.delayed(const Duration(milliseconds: 500), () {
          if (mounted) widget.onDone();
        });
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: scheme.background,
      body: Center(
        child: FadeTransition(
          opacity: _fade,
          child: ScaleTransition(
            scale: _scale,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // ikon shield
                Container(
                  width: 88,
                  height: 88,
                  decoration: BoxDecoration(
                    color: AppPalette.accent.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(
                      color: AppPalette.accent.withValues(alpha: 0.4),
                      width: 2,
                    ),
                  ),
                  child: Icon(
                    Icons.shield_rounded,
                    size: 48,
                    color: AppPalette.accent,
                  ),
                ),
                const SizedBox(height: 24),
                RichText(
                  text: TextSpan(
                    children: [
                      TextSpan(
                        text: 'VT',
                        style: TextStyle(
                          color: AppPalette.accent,
                          fontWeight: FontWeight.bold,
                          fontSize: 40,
                          letterSpacing: 1,
                        ),
                      ),
                      TextSpan(
                        text: 'Scan',
                        style: TextStyle(
                          color: scheme.onSurface,
                          fontWeight: FontWeight.bold,
                          fontSize: 40,
                          letterSpacing: 1,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'Mobile',
                  style: TextStyle(
                    color: scheme.onSurfaceVariant,
                    fontSize: 18,
                    fontWeight: FontWeight.w500,
                    letterSpacing: 6,
                  ),
                ),
                const SizedBox(height: 28),
                Text(
                  'Pemeriksa File Aman',
                  style: TextStyle(
                    color: scheme.onSurfaceVariant.withValues(alpha: 0.8),
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 24),
                SizedBox(
                  width: 28,
                  height: 4,
                  child: CircularProgressIndicator(
                    strokeWidth: 4,
                    color: AppPalette.accent,
                    backgroundColor: AppPalette.accent.withValues(alpha: 0.2),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
