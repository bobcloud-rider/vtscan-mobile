import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'theme_util.dart';

// ============================================================
// STATS SCREEN - aggregate metadata usage dari Firestore
// DITAMPILKAN DI APP (bukan di server) - gratis, tanpa tagihan
// PRIVASI: hanya menampilkan angka aggregate (jumlah event,
// pengguna, rasio). Tidak menampilkan path, nama, atau hash.
// ============================================================

class StatsScreen extends StatefulWidget {
  StatsScreen({super.key});

  @override
  State<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends State<StatsScreen> {
  bool _loading = true;
  String? _error;
  int totalEvents = 0;
  int totalUsers = 0;
  final Map<String, int> _byType = {};
  final Map<String, int> _byDay = {};
  List<Map<String, dynamic>> _recent = [];

  static const _typeLabels = {
    'login': 'Login',
    'logout': 'Logout',
    'tab_open': 'Tab dibuka',
    'scan_complete': 'Scan selesai',
    'guard_on': 'Guard aktif',
    'guard_off': 'Guard nonaktif',
    'app_open': 'App dibuka',
  };

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final snap =
          await FirebaseFirestore.instance
              .collection('usage_events')
              .orderBy('ts', descending: true)
              .limit(1000)
              .get();
      final Set<String> users = {};
      final now = DateTime.now();
      for (final doc in snap.docs) {
        final d = doc.data() as Map<String, dynamic>;
        totalEvents++;
        final uid = (d['userId'] ?? 'anonymous').toString();
        users.add(uid);
        final type = (d['type'] ?? 'unknown').toString();
        _byType[type] = (_byType[type] ?? 0) + 1;
        final ts = d['ts'];
        String dayKey = '-';
        if (ts is Timestamp) {
          final dt = ts.toDate();
          dayKey =
              '${dt.year}-${dt.month.toString().padLeft(2, '0')}-'
              '${dt.day.toString().padLeft(2, '0')}';
        } else if (ts is DateTime) {
          dayKey =
              '${ts.year}-${ts.month.toString().padLeft(2, '0')}-'
              '${ts.day.toString().padLeft(2, '0')}';
        }
        _byDay[dayKey] = (_byDay[dayKey] ?? 0) + 1;
        if (_recent.length < 30) _recent.add(d);
      }
      totalUsers = users.length;
      setState(() => _loading = false);
    } catch (e) {
      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Statistik Penggunaan'),
        backgroundColor: AppPalette.card,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_rounded, color: AppPalette.text),
          onPressed: () => Navigator.pop(context),
        ),
        actions: [
          IconButton(
            icon: Icon(Icons.info_outline_rounded, color: AppPalette.text),
            onPressed: _showInfo,
            tooltip: 'Info',
          ),
          IconButton(
            icon: Icon(Icons.refresh_rounded, color: AppPalette.text),
            onPressed: _load,
          ),
        ],
      ),
      backgroundColor: AppPalette.bg,
      body: SafeArea(
        child:
            _loading
                ? Center(
                  child: CircularProgressIndicator(color: AppPalette.accent),
                )
                : _error != null
                ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.cloud_off_rounded,
                        size: 48,
                        color: AppPalette.warn,
                      ),
                      SizedBox(height: 8),
                      Text(
                        'Gagal memuat data\n$_error',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: AppPalette.muted, fontSize: 12),
                      ),
                    ],
                  ),
                )
                : ListView(
                  padding: EdgeInsets.all(16),
                  children: [
                    // SUMMARY CARDS
                    Row(
                      children: [
                        _bigCard(
                          totalEvents.toString(),
                          'Total event',
                          AppPalette.accent,
                        ),
                        SizedBox(width: 12),
                        _bigCard(
                          totalUsers.toString(),
                          'Pengguna unik',
                          AppPalette.good,
                        ),
                      ],
                    ),
                    SizedBox(height: 16),
                    // BY TYPE
                    _section('Event per jenis'),
                    if (_byType.isEmpty)
                      _empty('Belum ada data')
                    else
                      ..._byType.entries.map(
                        (e) => _barRow(
                          _typeLabels[e.key] ?? e.key,
                          e.value,
                          totalEvents,
                        ),
                      ),
                    SizedBox(height: 16),
                    // BY DAY (7 terakhir)
                    _section('Event 7 hari terakhir'),
                    _recent7Days(),
                    SizedBox(height: 16),
                    _privacyNote(),
                  ],
                ),
      ),
    );
  }

  void _showInfo() {
    showDialog(
      context: context,
      builder:
          (c) => AlertDialog(
            backgroundColor: AppPalette.card,
            title: Row(
              children: [
                Icon(Icons.info_outline_rounded, color: AppPalette.accent),
                SizedBox(width: 8),
                Text('Tentang Statistik'),
              ],
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Halaman ini menampilkan ringkasan metadata penggunaan aplikasi '
                    'VTScan Mobile dari seluruh pengguna (tersimpan di Firestore).',
                    style: TextStyle(fontSize: 12, color: AppPalette.muted),
                  ),
                  SizedBox(height: 10),
                  Text(
                    '• Total event: jumlah aktivitas (login, scan, guard, dll).',
                    style: TextStyle(fontSize: 12, color: AppPalette.muted),
                  ),
                  Text(
                    '• Pengguna unik: jumlah akun Google berbeda.',
                    style: TextStyle(fontSize: 12, color: AppPalette.muted),
                  ),
                  Text(
                    '• Event per jenis: login, logout, tab, scan, guard.',
                    style: TextStyle(fontSize: 12, color: AppPalette.muted),
                  ),
                  Text(
                    '• Event 7 hari terakhir: aktivitas harian.',
                    style: TextStyle(fontSize: 12, color: AppPalette.muted),
                  ),
                  SizedBox(height: 10),
                  Text(
                    'Privasi: hanya metadata (login, tab, scan, guard, versi, model HP) '
                    'yang dikumpulkan. File, nama file, hash, URL, dan API key TIDAK '
                    'PERNAH dikirim ke server.',
                    style: TextStyle(fontSize: 12, color: AppPalette.good),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c),
                child: Text('Tutup'),
              ),
            ],
          ),
    );
  }

  Widget _bigCard(String value, String label, Color color) {
    return Expanded(
      child: Container(
        padding: EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppPalette.card,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppPalette.border),
        ),
        child: Column(
          children: [
            Text(
              value,
              style: TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
            SizedBox(height: 4),
            Text(
              label,
              style: TextStyle(fontSize: 11, color: AppPalette.muted),
            ),
          ],
        ),
      ),
    );
  }

  Widget _section(String title) {
    return Text(
      title,
      style: TextStyle(
        fontWeight: FontWeight.bold,
        fontSize: 14,
        color: AppPalette.text,
      ),
    );
  }

  Widget _barRow(String label, int count, int total) {
    final pct = total > 0 ? (count * 100 / total).clamp(0.0, 100.0) : 0;
    return Padding(
      padding: EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          SizedBox(
            width: 110,
            child: Text(
              label,
              style: TextStyle(fontSize: 12, color: AppPalette.muted),
            ),
          ),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: pct / 100,
                minHeight: 10,
                backgroundColor: AppPalette.input,
                valueColor: AlwaysStoppedAnimation(AppPalette.accent),
              ),
            ),
          ),
          SizedBox(width: 8),
          SizedBox(
            width: 36,
            child: Text(
              count.toString(),
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: AppPalette.text,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _recent7Days() {
    final days = <String>[];
    final now = DateTime.now();
    for (var i = 6; i >= 0; i--) {
      final d = now.subtract(Duration(days: i));
      days.add(
        '${d.month.toString().padLeft(2, '0')}-'
        '${d.day.toString().padLeft(2, '0')}',
      );
    }
    return Row(
      children: [
        ...days.map(
          (d) => Expanded(
            child: Container(
              padding: EdgeInsets.symmetric(vertical: 12, horizontal: 4),
              decoration: BoxDecoration(
                color: AppPalette.card,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppPalette.border),
              ),
              child: Column(
                children: [
                  Text(
                    (_byDay[_dayKeyOf(d)] ?? 0).toString(),
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                      color: AppPalette.text,
                    ),
                  ),
                  SizedBox(height: 4),
                  Text(
                    d,
                    style: TextStyle(fontSize: 10, color: AppPalette.muted),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  String _dayKeyOf(String mmdd) {
    final now = DateTime.now();
    return '${now.year}-$mmdd';
  }

  Widget _empty(String msg) {
    return Container(
      padding: EdgeInsets.all(16),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: AppPalette.card,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppPalette.border),
      ),
      child: Text(msg, style: TextStyle(color: AppPalette.muted, fontSize: 12)),
    );
  }

  Widget _privacyNote() {
    return Container(
      padding: EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppPalette.card.withOpacity(0.6),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.privacy_tip_rounded, size: 16, color: AppPalette.good),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              'Hanya metadata penggunaan yang dikumpulkan: login/logout, '
              'tab, scan, guard, versi app, model HP.\n\nFile, nama file, '
              'hash, URL, dan API key TIDAK PERNAH dikirim.',
              style: TextStyle(fontSize: 11, color: AppPalette.muted),
            ),
          ),
        ],
      ),
    );
  }
}
