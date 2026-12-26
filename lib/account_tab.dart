import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'event_tracker.dart';
import 'stats_screen.dart';
import 'theme_util.dart';

// ============================================================
// ACCOUNT TAB - email user, logout, section API key
// (menggantikan About tab + API Key tab lama)
// ============================================================

String formatDurationSec(int sec) {
  final h = sec ~/ 3600;
  final m = (sec % 3600) ~/ 60;
  if (h > 0) return '$h jam $m mnt';
  return '$m mnt';
}

class AccountTab extends StatefulWidget {
  final String apiKey;
  final dynamic quota; // QuotaTracker
  final Function(String) onSave;
  final VoidCallback? onLogout;

  AccountTab({
    super.key,
    required this.apiKey,
    required this.quota,
    required this.onSave,
    this.onLogout,
  });

  @override
  State<AccountTab> createState() => _AccountTabState();
}

class _AccountTabState extends State<AccountTab> {
  late TextEditingController ctrl;
  Map<String, dynamic> quotaSnap = {};
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    ctrl = TextEditingController(text: widget.apiKey);
    _refreshQuota();
  }

  @override
  void didUpdateWidget(covariant AccountTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.apiKey != widget.apiKey) {
      ctrl.text = widget.apiKey;
      _refreshQuota();
    }
  }

  void _refreshQuota() {
    try {
      final Function() snapshot = widget.quota.snapshot;
      quotaSnap = Map<String, dynamic>.from(snapshot());
    } catch (_) {
      quotaSnap = {};
    }
    setState(() {});
  }

  Future<void> _saveKey() async {
    final key = ctrl.text.trim();
    if (key.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('API Key tidak boleh kosong')));
      return;
    }
    if (key.length != 64) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'API Key tidak valid (harus 64 karakter). Pastikan key lengkap.',
          ),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }
    if (!RegExp(r'^[0-9a-fA-F]{64}$').hasMatch(key)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'API Key tidak valid — hanya boleh 64 karakter heksadesimal (0-9, a-f).',
          ),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }
    setState(() => _isSaving = true);
    widget.onSave(key);
    if (mounted) {
      setState(() => _isSaving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('API Key disimpan!'),
          backgroundColor: Colors.green,
        ),
      );
    }
  }

  Future<void> _logout() async {
    try {
      await FirebaseAuth.instance.signOut();
      await EventTracker.track('logout');
      if (mounted) widget.onLogout?.call();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Logout gagal')));
      }
    }
  }

  Future<void> _launch(String url) async {
    try {
      final uri = Uri.parse(url);
      if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
        if (mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text('Tidak bisa membuka link')));
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Gagal buka link')));
      }
    }
  }

  @override
  void dispose() {
    ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    return ListView(
      padding: EdgeInsets.all(16),
      children: [
        // PROFILE
        AnimatedCard(
          padding: EdgeInsets.zero,
          child: Padding(
            padding: EdgeInsets.all(16),
            child: Column(
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surface,
                    shape: BoxShape.circle,
                    border: Border.all(color: AppPalette.accent, width: 2),
                  ),
                  child: Icon(
                    Icons.person_rounded,
                    size: 30,
                    color: AppPalette.accent,
                  ),
                ),
                SizedBox(height: 10),
                Text(
                  user?.email ?? 'User Google',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
                SizedBox(height: 4),
                Text(
                  'VTScan Mobile • Versi 1.0.0',
                  style: TextStyle(
                    fontSize: 12,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
        SizedBox(height: 12),
        // API KEY SECTION
        AnimatedCard(
          padding: EdgeInsets.zero,
          child: Padding(
            padding: EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'VirusTotal API Key',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                ),
                SizedBox(height: 6),
                Text(
                  'Free: 4 lookups/min — virustotal.com → avatar → API key. '
                  'Key disimpan lokal di HP saja.',
                  style: TextStyle(
                    fontSize: 12,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                SizedBox(height: 12),
                TextField(
                  controller: ctrl,
                  obscureText: true,
                  decoration: InputDecoration(
                    hintText: 'paste key',
                    filled: true,
                    fillColor: Theme.of(context).colorScheme.surfaceVariant,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: BorderSide(
                        color: Theme.of(context).colorScheme.outline,
                      ),
                    ),
                  ),
                ),
                SizedBox(height: 12),
                Row(
                  children: [
                    ElevatedButton(
                      onPressed: _isSaving ? null : _saveKey,
                      child:
                          _isSaving
                              ? SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color:
                                      Theme.of(context).colorScheme.onSurface,
                                ),
                              )
                              : Text('Save Key'),
                    ),
                    SizedBox(width: 10),
                    OutlinedButton(
                      onPressed: _refreshQuota,
                      child: Text('Refresh Quota'),
                    ),
                  ],
                ),
                SizedBox(height: 12),
                Text(
                  widget.apiKey.isEmpty
                      ? 'No key yet — local heuristics only.'
                      : (RegExp(r'^[0-9a-fA-F]{64}$').hasMatch(widget.apiKey)
                          ? 'Key configured ✓ VirusTotal lookups enabled.'
                          : 'Key tidak valid format (harus 64 heksadesimal) — lookup VT akan gagal.'),
                  style: TextStyle(
                    color:
                        widget.apiKey.isEmpty
                            ? AppPalette.warn
                            : (RegExp(
                                  r'^[0-9a-fA-F]{64}$',
                                ).hasMatch(widget.apiKey)
                                ? AppPalette.good
                                : AppPalette.bad),
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
        ),
        SizedBox(height: 12),
        // VIRUSTOTAL LINKS
        AnimatedCard(
          padding: EdgeInsets.zero,
          child: Padding(
            padding: EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Akun & API Key VirusTotal',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                ),
                SizedBox(height: 6),
                Text(
                  'Buka situs VirusTotal untuk login dan mengambil API key gratis (64 karakter heksadesimal).',
                  style: TextStyle(
                    fontSize: 12,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed:
                            () =>
                                _launch('https://www.virustotal.com/gui/login'),
                        icon: Icon(Icons.login_rounded, size: 16),
                        label: Text('Login VirusTotal'),
                      ),
                    ),
                    SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed:
                            () => _launch(
                              'https://www.virustotal.com/gui/my-apikey',
                            ),
                        icon: Icon(Icons.key_rounded, size: 16),
                        label: Text('Ambil API Key'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        SizedBox(height: 12),
        // QUOTA SUMMARY
        AnimatedCard(
          padding: EdgeInsets.zero,
          child: Padding(
            padding: EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'VirusTotal Quota',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                ),
                SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    _stat(
                      '${quotaSnap['day_left'] ?? '-'}',
                      'left today',
                      (quotaSnap['day_left'] ?? 0) > 50
                          ? AppPalette.good
                          : AppPalette.warn,
                    ),
                    _stat(
                      '${quotaSnap['month_left'] ?? 0}',
                      'left this month',
                      Theme.of(context).colorScheme.onSurface,
                    ),
                    _stat(
                      quotaSnap['resets_in'] != null
                          ? formatDurationSec(quotaSnap['resets_in'] as int)
                          : '-',
                      'until reset',
                      Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        SizedBox(height: 12),
        // STATS
        AnimatedCard(
          padding: EdgeInsets.zero,
          child: Padding(
            padding: EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Statistik Penggunaan',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                ),
                SizedBox(height: 6),
                Text(
                  'Data penggunaan metadata (login, tab, scan, guard) dari '
                  'semua pengguna — cocok untuk pemantauan proyek.',
                  style: TextStyle(
                    fontSize: 12,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                SizedBox(height: 12),
                ElevatedButton.icon(
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => StatsScreen()),
                    );
                  },
                  icon: Icon(
                    Icons.bar_chart_rounded,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                  label: Text(
                    'Lihat Statistik',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurface,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppPalette.accent,
                  ),
                ),
              ],
            ),
          ),
        ),
        SizedBox(height: 12),
        // LOGOUT
        AnimatedCard(
          color: Theme.of(context).colorScheme.errorContainer,
          padding: EdgeInsets.zero,
          child: Padding(
            padding: EdgeInsets.all(16),
            child: Column(
              children: [
                ElevatedButton.icon(
                  onPressed: _logout,
                  icon: Icon(
                    Icons.logout_rounded,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                  label: Text(
                    'Keluar (Logout)',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppPalette.bad,
                  ),
                ),
              ],
            ),
          ),
        ),
        SizedBox(height: 20),
        Center(
          child: Text(
            'VTScan Mobile • READ-ONLY • No Upload',
            style: TextStyle(
              fontSize: 10,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }

  Widget _stat(String value, String label, Color color) {
    return Column(
      children: [
        Text(
          value,
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 20,
            color: color,
          ),
        ),
        Text(
          label,
          style: TextStyle(
            fontSize: 10,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}
