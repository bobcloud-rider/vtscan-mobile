import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

// ============================================================
// Theme util - light mode / dark mode untuk VTScan Mobile
// ============================================================

class ThemeState {
  static bool isDark = true; // default dark (sesuai branding app)
  static void Function()? onChange; // notifikasi ke UI untuk rebuild

  static Future<void> init() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      isDark = prefs.getBool('vt_theme_dark') ?? true;
    } catch (_) {}
  }

  static Future<void> setDark(bool v) async {
    isDark = v;
    onChange?.call(); // respon instan — sebelum persistensi async
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('vt_theme_dark', v);
    } catch (_) {}
  }

  static Future<void> toggle() => setDark(!isDark);
}

class AppPalette {
  static Color get bg =>
      ThemeState.isDark ? const Color(0xFF0B1020) : const Color(0xFFF2F5FA);
  static Color get card =>
      ThemeState.isDark ? const Color(0xFF141A2E) : const Color(0xFFFFFFFF);
  static Color get border =>
      ThemeState.isDark ? const Color(0xFF243050) : const Color(0xFFDCE4EF);
  static Color get muted =>
      ThemeState.isDark ? const Color(0xFF8FA0C0) : const Color(0xFF64748B);
  static Color get hint =>
      ThemeState.isDark ? const Color(0xFF5A6B8A) : const Color(0xFF94A3B8);
  static Color get input =>
      ThemeState.isDark ? const Color(0xFF0D1327) : const Color(0xFFEEF2F8);
  static Color get text =>
      ThemeState.isDark ? const Color(0xFFFFFFFF) : const Color(0xFF1E293B);
  static Color get textSoft =>
      ThemeState.isDark ? const Color(0xFFFFFFFF) : const Color(0xFF475569);
  // teks dengan opacity (dari hex alpha seperti 0x38FFFFFF, 0x54FFFFFF, 0x24FFFFFF)
  static Color get text38 => text.withValues(alpha: 0.38);
  static Color get text54 => text.withValues(alpha: 0.54);
  static Color get text24 => text.withValues(alpha: 0.24);
  static Color get onAccent => const Color(0xFFFFFFFF);
  static Color get btnSecondary =>
      ThemeState.isDark ? const Color(0xFF1E2740) : const Color(0xFFE8EEF7);
  static Color get errorBg =>
      ThemeState.isDark ? const Color(0xFF2A1518) : const Color(0xFFFDECEC);
  static Color get errorText =>
      ThemeState.isDark ? const Color(0xFFFF8A80) : const Color(0xFFB91C1C);

  // semantic tambahan (ikon / chart)
  static Color get info =>
      ThemeState.isDark ? const Color(0xFF22D3EE) : const Color(0xFF0891B2);
  static Color get purple =>
      ThemeState.isDark ? const Color(0xFF9C6BFF) : const Color(0xFF7C3AED);
  static Color get orange =>
      ThemeState.isDark ? const Color(0xFFFFA500) : const Color(0xFFEA580C);
  static Color get gold =>
      ThemeState.isDark ? const Color(0xFFFFD700) : const Color(0xFFCA8A04);

  // varian permukaan tambahan
  static Color get mutedStrong =>
      ThemeState.isDark ? const Color(0xFF7A8BA8) : const Color(0xFF4B5563);
  static Color get surface2 =>
      ThemeState.isDark ? const Color(0xFF1E2A4A) : const Color(0xFFEFF3F9);
  static Color get surface3 =>
      ThemeState.isDark ? const Color(0xFF2A2A2A) : const Color(0xFFE2E8F0);
  static Color get surface4 =>
      ThemeState.isDark ? const Color(0xFF1E1E1E) : const Color(0xFFE5E9F0);
  static Color get surface5 =>
      ThemeState.isDark ? const Color(0xFF121212) : const Color(0xFFEEF1F6);

  // semantic - tetap di kedua mode
  static Color get accent => const Color(0xFF3B82F6);
  static Color get good => const Color(0xFF28C76F);
  static Color get warn => const Color(0xFFFFAB2E);
  static Color get bad => const Color(0xFFFF4D4F);
  static Color get sun => const Color(0xFFF59E0B);
  static Color get moon => const Color(0xFF9C6BFF);
}

class AppTheme {
  static ThemeData get light => ThemeData(
    brightness: Brightness.light,
    colorScheme: ColorScheme.light(
      background: const Color(0xFFF2F5FA),
      surface: const Color(0xFFFFFFFF),
      onSurface: const Color(0xFF1E293B),
      onSurfaceVariant: const Color(0xFF64748B),
      outline: const Color(0xFFDCE4EF),
      outlineVariant: const Color(0xFFDCE4EF),
      surfaceVariant: const Color(0xFFEEF2F8),
      primary: const Color(0xFF3B82F6),
      onPrimary: const Color(0xFFFFFFFF),
      error: const Color(0xFFFF4D4F),
      onError: const Color(0xFFFFFFFF),
      errorContainer: const Color(0xFFFDECEC),
      onErrorContainer: const Color(0xFFB91C1C),
    ),
    scaffoldBackgroundColor: const Color(0xFFF2F5FA),
    cardColor: const Color(0xFFFFFFFF),
    splashColor: const Color(0xFFFFFFFF),
    hintColor: const Color(0xFF64748B),
    dividerColor: const Color(0xFFDCE4EF),
  );

  static ThemeData get dark => ThemeData(
    brightness: Brightness.dark,
    colorScheme: ColorScheme.dark(
      background: const Color(0xFF0B1020),
      surface: const Color(0xFF141A2E),
      onSurface: const Color(0xFFFFFFFF),
      onSurfaceVariant: const Color(0xFF8FA0C0),
      outline: const Color(0xFF243050),
      outlineVariant: const Color(0xFF243050),
      surfaceVariant: const Color(0xFF0D1327),
      primary: const Color(0xFF3B82F6),
      onPrimary: const Color(0xFFFFFFFF),
      error: const Color(0xFFFF4D4F),
      onError: const Color(0xFFFFFFFF),
      errorContainer: const Color(0xFF2A1518),
      onErrorContainer: const Color(0xFFFF8A80),
    ),
    scaffoldBackgroundColor: const Color(0xFF0B1020),
    cardColor: const Color(0xFF141A2E),
    splashColor: const Color(0xFF141A2E),
    hintColor: const Color(0xFF8FA0C0),
    dividerColor: const Color(0xFF243050),
  );
}

// ============================================================
// ThemeToggleSwitch - switch on/off dengan icon matahari / bulan
// ============================================================

class ThemeToggleSwitch extends StatefulWidget {
  final String? label;
  const ThemeToggleSwitch({super.key, this.label});

  @override
  State<ThemeToggleSwitch> createState() => _ThemeToggleSwitchState();
}

class _ThemeToggleSwitchState extends State<ThemeToggleSwitch> {
  @override
  Widget build(BuildContext context) {
    final dark = ThemeState.isDark;
    // Catatan: warna dianimasikan oleh AnimatedTheme (atas) — jangan pakai
    // AnimatedContainer lagi untuk warna, karena rebuild parent per-frame
    // (misal AnimatedCard) akan me-restart animasi warna setiap frame ->
    // thumb terlihat lompat/kedap-kedip. Hanya posisi thumb yang butuh
    // AnimatedPositioned.
    return GestureDetector(
      onTap: () => ThemeState.toggle(),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Theme.of(context).colorScheme.outline),
        ),
        child: Row(
          children: [
            // icon mode aktif
            Icon(
              dark ? Icons.nights_stay_rounded : Icons.wb_sunny_rounded,
              color: dark ? AppPalette.moon : AppPalette.sun,
              size: 24,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                widget.label ?? (dark ? 'Dark Mode' : 'Light Mode'),
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: Theme.of(context).colorScheme.onSurface,
                  fontSize: 14,
                ),
              ),
            ),
            // switch track — warna dianimasikan AnimatedTheme
            Container(
              width: 54,
              height: 28,
              decoration: BoxDecoration(
                color:
                    dark
                        ? AppPalette.accent
                        : Theme.of(context).colorScheme.outline,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Stack(
                children: [
                  AnimatedPositioned(
                    left: dark ? 24 : 2,
                    top: 2,
                    duration: const Duration(milliseconds: 300),
                    curve: Curves.easeInOut,
                    child: Container(
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.surface,
                        borderRadius: BorderRadius.circular(11),
                        border: Border.all(
                          color: Theme.of(context).colorScheme.surface,
                        ),
                      ),
                      child: Icon(
                        dark
                            ? Icons.nights_stay_rounded
                            : Icons.wb_sunny_rounded,
                        size: 14,
                        color: dark ? AppPalette.accent : AppPalette.sun,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================
// AnimatedCard - Card dengan animasi pergantian warna (theme)
// ============================================================
class AnimatedCard extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  final EdgeInsets? margin;
  final Color? color;
  final double borderRadius;

  const AnimatedCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.margin,
    this.color,
    this.borderRadius = 12,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeInOut,
      margin: margin,
      padding: padding,
      decoration: BoxDecoration(
        color: color ?? Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(borderRadius),
      ),
      child: child,
    );
  }
}
