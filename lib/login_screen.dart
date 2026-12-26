import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'event_tracker.dart';
import 'theme_util.dart';
import 'onboarding.dart';

// ============================================================
// LOGIN SCREEN - Login dengan Google + Terms & Service
// ============================================================

class LoginScreen extends StatefulWidget {
  final VoidCallback onLoginSuccess;
  LoginScreen({super.key, required this.onLoginSuccess});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  bool _agreed = false;
  bool _isLoading = false;
  String? _error;

  Future<void> _loginWithGoogle() async {
    if (!_agreed) {
      setState(
        () => _error = 'Harap centang Syarat & Ketentuan terlebih dahulu',
      );
      return;
    }
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final googleSignIn = GoogleSignIn();
      final account = await googleSignIn.signIn();
      if (account == null) {
        setState(() {
          _isLoading = false;
          _error = 'Sign-in dibatalkan';
        });
        return;
      }
      final authentication = await account.authentication;
      final credential = GoogleAuthProvider.credential(
        idToken: authentication.idToken!,
      );
      await FirebaseAuth.instance.signInWithCredential(credential);
      await EventTracker.track('login');
      if (mounted) {
        // POPUP INFO PERTAMA KALI - akun / data / informasi user
        // Muncul hanya sekali. Terima -> masuk app; Tidak -> tetap di login.
        try {
          final prefs = await SharedPreferences.getInstance();
          final firstTime = !(prefs.getBool('vt_info_shown') ?? false);
          if (firstTime) {
            final accepted = await showFirstTimeInfoPopup(context) ?? false;
            if (accepted) {
              await prefs.setBool('vt_info_shown', true);
              widget.onLoginSuccess();
            } else {
              // User memilih "Tidak" - kembali ke halaman login
              await FirebaseAuth.instance.signOut();
              setState(() {
                _isLoading = false;
              });
            }
          } else {
            widget.onLoginSuccess();
          }
        } catch (_) {
          widget.onLoginSuccess();
        }
      }
    } catch (e) {
      setState(() {
        _isLoading = false;
        _error = 'Login gagal: ${e.toString()}';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppPalette.bg,
      body: SafeArea(
        child: ListView(
          padding: EdgeInsets.all(20),
          children: [
            SizedBox(height: 20),
            Center(
              child: Container(
                padding: EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: AppPalette.card,
                  shape: BoxShape.circle,
                  border: Border.all(color: AppPalette.accent, width: 2),
                ),
                child: Icon(
                  Icons.shield_rounded,
                  size: 56,
                  color: AppPalette.accent,
                ),
              ),
            ),
            SizedBox(height: 16),
            Center(
              child: RichText(
                text: TextSpan(
                  children: [
                    TextSpan(
                      text: 'VT',
                      style: TextStyle(
                        color: AppPalette.text,
                        fontWeight: FontWeight.bold,
                        fontSize: 28,
                      ),
                    ),
                    TextSpan(
                      text: 'Scan',
                      style: TextStyle(
                        color: AppPalette.accent,
                        fontWeight: FontWeight.bold,
                        fontSize: 28,
                      ),
                    ),
                    TextSpan(
                      text: ' Mobile',
                      style: TextStyle(
                        color: AppPalette.textSoft,
                        fontSize: 18,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            SizedBox(height: 8),
            Center(
              child: Text(
                'Pemindai malware lokal — file tidak pernah keluar dari HP',
                style: TextStyle(color: AppPalette.muted, fontSize: 12),
              ),
            ),
            SizedBox(height: 24),
            // Syarat & Ketentuan
            Container(
              padding: EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppPalette.card,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppPalette.border),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Checkbox(
                    value: _agreed,
                    onChanged: (v) => setState(() => _agreed = v ?? false),
                    activeColor: AppPalette.accent,
                    checkColor: AppPalette.text,
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Syarat & Ketentuan',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                          ),
                        ),
                        SizedBox(height: 6),
                        Text(
                          'Dengan masuk, Anda setuju bahwa VTScan Mobile '
                          'mengirim data penggunaan metadata (login, tab, scan, '
                          'guard) ke Firebase untuk keperluan analitik.\n\n'
                          'File, nama file, hash, URL, dan API key Anda '
                          'TIDAK PERNAH dikirim.',
                          style: TextStyle(
                            color: AppPalette.muted,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(height: 20),
            // Tombol Login dengan Google
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _isLoading ? null : _loginWithGoogle,
                icon:
                    _isLoading
                        ? SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: AppPalette.text,
                          ),
                        )
                        : Icon(
                          Icons.login_rounded,
                          color: AppPalette.text,
                          size: 20,
                        ),
                label: Text(
                  'Login dengan Google',
                  style: TextStyle(
                    color: AppPalette.text,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppPalette.accent,
                  padding: EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
            ),
            if (_error != null) ...[
              SizedBox(height: 12),
              Container(
                padding: EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppPalette.errorBg,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppPalette.bad),
                ),
                child: Text(
                  _error!,
                  style: TextStyle(color: AppPalette.errorText, fontSize: 12),
                ),
              ),
            ],
            SizedBox(height: 20),
            Container(
              padding: EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppPalette.card.withOpacity(0.6),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.privacy_tip_rounded,
                    size: 16,
                    color: AppPalette.good,
                  ),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Privasi: File tidak pernah di-upload. Hanya SHA-256 hash '
                      'yang dikirim ke VirusTotal. READ-ONLY, tidak ada '
                      'hapus/karantina.',
                      style: TextStyle(fontSize: 11, color: AppPalette.muted),
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(height: 20),
            // THEME SWITCHER — di paling bawah
            ThemeToggleSwitch(),
            SizedBox(height: 20),
          ],
        ),
      ),
    );
  }
}
