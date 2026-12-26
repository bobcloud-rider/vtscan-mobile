import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:crypto/crypto.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:path/path.dart' as p;
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:archive/archive.dart';
import 'splash_screen.dart';
import 'onboarding.dart';
import 'package:archive/archive_io.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

// Firebase
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'theme_util.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

// Screen / tracker
import 'firebase_options.dart';
import 'login_screen.dart';
import 'event_tracker.dart';
import 'account_tab.dart';
import 'stats_screen.dart';

// ============================================================
// VTScan Mobile - Flutter port of Python VTScan
// FAZA RIZAL ANNAFI - 2411100 - IFB5A
// READ-ONLY by design, hash-only, no file upload
// ============================================================

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  runApp(VTScanApp());
}

class VTScanApp extends StatefulWidget {
  VTScanApp({super.key});

  @override
  State<VTScanApp> createState() => _VTScanAppState();
}

class _VTScanAppState extends State<VTScanApp> {
  bool _splashDone = false;

  @override
  void initState() {
    super.initState();
    ThemeState.onChange = () {
      if (mounted) setState(() {});
    };
    ThemeState.init();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'VTScan Mobile',
      debugShowCheckedModeBanner: false,
      themeMode: ThemeState.isDark ? ThemeMode.dark : ThemeMode.light,
      theme: ThemeState.isDark ? AppTheme.dark : AppTheme.light,
      home:
          _splashDone
              ? AnimatedTheme(
                duration: const Duration(milliseconds: 300),
                curve: Curves.easeInOut,
                data: ThemeState.isDark ? AppTheme.dark : AppTheme.light,
                child: AppRoot(),
              )
              : SplashScreen(onDone: () => setState(() => _splashDone = true)),
    );
  }
}

// FIX #4: minimize app (Android) - SystemChrome tidak punya API minimize.
// Native: MainActivity.moveTaskToBack(true) via MethodChannel 'app_control'.
MethodChannel _appControlChannel = MethodChannel('app_control');

Future<void> minimizeApp() async {
  if (!Platform.isAndroid) return;
  try {
    await _appControlChannel.invokeMethod('minimize');
  } catch (_) {}
}

// ROOT DECIDER - cek apakah sudah login / punya API key
class AppRoot extends StatefulWidget {
  AppRoot({super.key});
  @override
  State<AppRoot> createState() => _AppRootState();
}

class _AppRootState extends State<AppRoot> {
  bool isLoading = true;
  bool isLoggedIn = false;

  @override
  void initState() {
    super.initState();
    _checkLogin();
  }

  Future<void> _checkLogin() async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      setState(() {
        isLoggedIn = user != null;
        isLoading = false;
      });
    } catch (_) {
      setState(() => isLoading = false);
    }
  }

  void _onLoginSuccess() {
    setState(() => isLoggedIn = true);
  }

  void _onLogout() {
    setState(() => isLoggedIn = false);
  }

  @override
  Widget build(BuildContext context) {
    if (isLoading) {
      return Scaffold(
        backgroundColor: Theme.of(context).colorScheme.background,
        body: Center(
          child: CircularProgressIndicator(color: AppPalette.accent),
        ),
      );
    }
    if (isLoggedIn) {
      return VTScanHome(onLogout: _onLogout);
    } else {
      return LoginScreen(onLoginSuccess: _onLoginSuccess);
    }
  }
}

// -------------------- MODELS --------------------

class ThreatKbEntry {
  final String token;
  final String name;
  final String what;
  final String advice;
  final String severity; // critical/high/medium/low
  ThreatKbEntry(this.token, this.name, this.what, this.advice, this.severity);
}

final List<ThreatKbEntry> threatKb = [
  ThreatKbEntry(
    'ransom',
    'Ransomware',
    'Mengenkripsi file Anda dan meminta tebusan.',
    'PUTUSKAN internet sekarang. Jangan bayar. Restore dari backup.',
    'critical',
  ),
  ThreatKbEntry(
    'wiper',
    'Wiper',
    'Menghancurkan data permanen. Tidak ada recovery.',
    'Putuskan internet segera dan restore dari backup.',
    'critical',
  ),
  ThreatKbEntry(
    'stealer',
    'Info-stealer',
    'Mencuri password, cookie browser, dompet kripto.',
    'Ganti password dari PERANGKAT LAIN, aktifkan 2FA.',
    'critical',
  ),
  ThreatKbEntry(
    'redline',
    'Info-stealer (RedLine)',
    'Stealer password & dompet kripto yang terkenal.',
    'Ganti password dari perangkat lain segera.',
    'critical',
  ),
  ThreatKbEntry(
    'keylog',
    'Keylogger',
    'Merekam semua yang Anda ketik termasuk password.',
    'Ganti password dari perangkat lain.',
    'critical',
  ),
  ThreatKbEntry(
    'banker',
    'Banking trojan',
    'Mengincar login m-banking dan payment.',
    'Hubungi bank dan ganti kredensial dari perangkat lain.',
    'critical',
  ),
  ThreatKbEntry(
    'spy',
    'Spyware',
    'Memantau aktivitas layar, file, webcam.',
    'Hapus, lalu ganti password dari perangkat lain.',
    'critical',
  ),
  ThreatKbEntry(
    'rat',
    'Remote Access Trojan',
    'Memberi penyerang kendali penuh jarak jauh atas HP/PC.',
    'Putuskan internet dan hapus sebelum melakukan apa pun.',
    'critical',
  ),
  ThreatKbEntry(
    'backdoor',
    'Backdoor',
    'Membuka jalan tersembunyi agar penyerang bisa kembali.',
    'Hapus dan cek apa lagi yang terinstal.',
    'critical',
  ),
  ThreatKbEntry(
    'rootkit',
    'Rootkit',
    'Bersembunyi dalam sistem agar antivirus tidak melihatnya.',
    'Sangat sulit dihapus - install ulang adalah yang paling aman.',
    'critical',
  ),
  ThreatKbEntry(
    'bootkit',
    'Bootkit',
    'Menginfeksi proses boot, loading sebelum OS.',
    'Install ulang biasanya satu-satunya solusi terpercaya.',
    'critical',
  ),
  ThreatKbEntry(
    'worm',
    'Worm',
    'Menyebar otomatis ke file lain, USB, atau HP lain.',
    'Hapus, lalu scan USB dan perangkat lain di jaringan sama.',
    'critical',
  ),
  ThreatKbEntry(
    'botnet',
    'Bot / botnet client',
    'Mendaftarkan HP Anda ke jaringan untuk serangan.',
    'Hapus dan ganti password.',
    'critical',
  ),
  ThreatKbEntry(
    'miner',
    'Cryptominer',
    'Diam-diam pakai CPU/GPU untuk mining kripto orang lain.',
    'Tidak merusak tapi boros daya dan bikin panas. Hapus.',
    'high',
  ),
  ThreatKbEntry(
    'coinminer',
    'Cryptominer',
    'Menambang kripto pakai hardware Anda.',
    'Hapus - bikin lambat dan boros baterai.',
    'high',
  ),
  ThreatKbEntry(
    'ddos',
    'DDoS tool',
    'Memakai koneksi Anda untuk menyerang server lain.',
    'Hapus - bisa bikin akun internet disuspend.',
    'high',
  ),
  ThreatKbEntry(
    'dropper',
    'Dropper',
    'Tugasnya hanya menginstal malware lain.',
    'Apapun yang di-drop mungkin masih ada - scan penuh.',
    'critical',
  ),
  ThreatKbEntry(
    'downloader',
    'Downloader',
    'Mengunduh dan menginstal malware lanjutan.',
    'Anggap ada yang lain terinstal juga - scan penuh.',
    'critical',
  ),
  ThreatKbEntry(
    'loader',
    'Loader',
    'Mengantar dan menjalankan payload berbahaya lain.',
    'Scan penuh untuk temukan apa yang di-load.',
    'critical',
  ),
  ThreatKbEntry(
    'injector',
    'Code injector',
    'Menyuntikkan kode berbahaya ke program sah.',
    'Jalankan scan offline penuh.',
    'critical',
  ),
  ThreatKbEntry(
    'trojan',
    'Trojan',
    'Pura-pura berguna tapi melakukan hal berbahaya di belakang.',
    'Hapus. Jangan jalankan lagi.',
    'critical',
  ),
  ThreatKbEntry(
    'virus',
    'File-infecting virus',
    'Menempel ke program lain dan menyebar.',
    'Scan penuh - file lain mungkin sudah terinfeksi.',
    'critical',
  ),
  ThreatKbEntry(
    'exploit',
    'Exploit',
    'Menyalahgunakan celah software untuk jalankan kode.',
    'Hapus dan pastikan OS & browser update.',
    'critical',
  ),
  ThreatKbEntry(
    'phish',
    'Phishing',
    'Meniru layanan asli untuk mencuri kredensial.',
    'Jangan masukkan password. Hapus.',
    'high',
  ),
  ThreatKbEntry(
    'scam',
    'Scam / fraud',
    'Dirancang untuk menipu Anda agar membayar.',
    'Abaikan dan hapus.',
    'high',
  ),
  ThreatKbEntry(
    'fakealert',
    'Fake antivirus',
    'Menampilkan peringatan virus palsu untuk menakut-nakuti.',
    'Hapus. Antivirus asli tidak pernah minta bayar via pop-up.',
    'high',
  ),
  ThreatKbEntry(
    'rogue',
    'Rogue software',
    'Pura-pura jadi alat keamanan tapi bukan.',
    'Uninstall dan hapus installer.',
    'high',
  ),
  ThreatKbEntry(
    'hacktool',
    'Hacking tool',
    'Alat untuk cracking, keygen, atau menyerang sistem.',
    'Sering dibundel dengan malware asli. Hapus kecuali sengaja.',
    'medium',
  ),
  ThreatKbEntry(
    'keygen',
    'Key generator / crack',
    'Alat pembobol lisensi software.',
    'Sangat umum membawa malware. Sangat disarankan hapus.',
    'medium',
  ),
  ThreatKbEntry(
    'patcher',
    'Cracked-software patcher',
    'Memodifikasi software untuk bypass lisensi.',
    'Umumnya dibundel malware. Hapus kecuali percaya sumbernya.',
    'medium',
  ),
  ThreatKbEntry(
    'adware',
    'Adware',
    'Menyuntikkan iklan, redirect pencarian, atau pop-up.',
    'Mengganggu bukan berbahaya. Uninstall.',
    'medium',
  ),
  ThreatKbEntry(
    'pua',
    'Potentially Unwanted Application',
    'Bukan malware - toolbar, bundel ekstra, optimiser agresif.',
    'Biasanya aman dihapus. Sering ikut dari software gratis.',
    'low',
  ),
  ThreatKbEntry(
    'pup',
    'Potentially Unwanted Program',
    'Software bundel yang tidak diinginkan.',
    'Aman untuk uninstall.',
    'low',
  ),
  ThreatKbEntry(
    'riskware',
    'Riskware',
    'Alat sah yang bisa disalahgunakan (remote admin).',
    'Aman jika sengaja instal. Mencurigakan jika tidak.',
    'low',
  ),
  ThreatKbEntry(
    'unwanted',
    'Unwanted software',
    'Software bundel atau pengganggu.',
    'Aman dihapus.',
    'low',
  ),
  ThreatKbEntry(
    'heur',
    'Heuristic detection',
    'Ditandai karena pola perilaku bukan signature dikenal.',
    'Bisa false positive - cek berapa engine yang setuju.',
    'medium',
  ),
  ThreatKbEntry(
    'gen',
    'Generic detection',
    'Cocok pola keluarga luas bukan sampel exact.',
    'Cek berapa engine yang setuju sebelum memutuskan.',
    'medium',
  ),
  ThreatKbEntry(
    'packed',
    'Packed / obfuscated file',
    'Dikompres atau diacak untuk sembunyikan isinya.',
    'Software sah juga melakukan ini - timbang dengan sinyal lain.',
    'low',
  ),
];

const genericTokens = {'trojan', 'virus', 'gen', 'heur', 'packed', 'unwanted'};
const severityOrder = {'critical': 3, 'high': 2, 'medium': 1, 'low': 0};

class ClassifiedThreat {
  final ThreatKbEntry primary;
  final List<ThreatKbEntry> also;
  final String family;
  final String severity;
  ClassifiedThreat({
    required this.primary,
    required this.also,
    required this.family,
    required this.severity,
  });
}

class VtResult {
  String status; // found, unknown, no_key, quota, error, skipped
  int malicious;
  int suspicious;
  int undetected;
  int enginesTotal;
  List<Map<String, dynamic>> detections;
  ClassifiedThreat? threat;
  String popularLabel;
  String permalink;
  String detail;
  String? typeDescription;
  String? signature;
  String? verifiedPublisher;

  VtResult({
    required this.status,
    this.malicious = 0,
    this.suspicious = 0,
    this.undetected = 0,
    this.enginesTotal = 0,
    this.detections = const [],
    this.threat,
    this.popularLabel = '',
    this.permalink = '',
    this.detail = '',
    this.typeDescription,
    this.signature,
    this.verifiedPublisher,
  });
}

class ScanItem {
  final File file;
  final String name;
  final String rel;
  final int size;
  String sha256;
  String type;
  List<String> notes;
  double entropy;
  VtResult? vt;
  String verdict;
  String vclass; // bad, warn, meh, good
  int score;
  List<String> reasons;
  String? error;

  ScanItem({
    required this.file,
    required this.name,
    required this.rel,
    required this.size,
    this.sha256 = '',
    this.type = 'unknown',
    this.notes = const [],
    this.entropy = 0.0,
    this.vt,
    this.verdict = '...',
    this.vclass = 'meh',
    this.score = 0,
    this.reasons = const [],
    this.error,
  });
}

// -------------------- UTILS --------------------

String humanBytes(int n) {
  double v = n.toDouble();
  const units = ['B', 'KB', 'MB', 'GB', 'TB'];
  int i = 0;
  while (v >= 1024 && i < units.length - 1) {
    v /= 1024;
    i++;
  }
  return '${v.toStringAsFixed(1)} ${units[i]}';
}

String formatDuration(int seconds) {
  if (seconds < 60) return '${seconds}s';
  if (seconds < 3600) {
    final m = seconds ~/ 60;
    final s = seconds % 60;
    return '${m}m ${s.toString().padLeft(2, '0')}s';
  }
  final h = seconds ~/ 3600;
  final m = (seconds % 3600) ~/ 60;
  return '${h}h ${m.toString().padLeft(2, '0')}m';
}

// Magic bytes like Python version
final List<MapEntry<List<int>, String>> magicSignatures = [
  MapEntry([0x4D, 0x5A], 'PE executable / DLL (Windows)'),
  MapEntry([0x7F, 0x45, 0x4C, 0x46], 'ELF executable (Linux)'),
  MapEntry([0x50, 0x4B, 0x03, 0x04], 'ZIP container (zip/docx/xlsx/jar/apk)'),
  MapEntry([0x52, 0x61, 0x72, 0x21, 0x1A, 0x07], 'RAR archive'),
  MapEntry([0x37, 0x7A, 0xBC, 0xAF, 0x27, 0x1C], '7-Zip archive'),
  MapEntry([0x1F, 0x8B], 'GZIP stream'),
  MapEntry([0x25, 0x50, 0x44, 0x46], 'PDF document'),
  MapEntry([0xD0, 0xCF, 0x11, 0xE0], 'Legacy OLE2 Office document'),
  MapEntry([0xCA, 0xFE, 0xBA, 0xBE], 'Java class / Mach-O fat binary'),
  MapEntry([0x23, 0x21], 'Script with shebang'),
];

final riskyExts = {
  '.exe',
  '.dll',
  '.scr',
  '.com',
  '.pif',
  '.bat',
  '.cmd',
  '.ps1',
  '.vbs',
  '.js',
  '.jse',
  '.wsf',
  '.hta',
  '.msi',
  '.jar',
  '.lnk',
  '.reg',
};
final executableExts = {'.exe', '.dll', '.sys', '.scr', '.ocx', '.cpl', '.msi'};

Future<Map<String, dynamic>> identifyFile(File file) async {
  List<String> notes = [];
  String ftype = 'unknown / raw data';
  try {
    final raf = await file.open();
    final head = await raf.read(4096);
    await raf.close();
    // check magic
    for (var entry in magicSignatures) {
      final sig = entry.key;
      if (head.length >= sig.length) {
        bool match = true;
        for (int i = 0; i < sig.length; i++) {
          if (head[i] != sig[i]) {
            match = false;
            break;
          }
        }
        if (match) {
          ftype = entry.value;
          break;
        }
      }
    }
    final path = file.path;
    final ext =
        path.contains('.') ? '.${path.split('.').last.toLowerCase()}' : '';
    if (riskyExts.contains(ext)) {
      notes.add('Extension $ext is directly executable on Windows/Android.');
    }
    if (ftype.startsWith('PE') && !executableExts.contains(ext) && ext != '') {
      notes.add(
        'Content is a Windows executable but the extension is $ext - mismatch.',
      );
    }
    final doubleExtRegex = RegExp(
      r'\.(jpg|png|pdf|doc|docx|txt|mp4)\.(exe|scr|bat|cmd|js|vbs)$',
      caseSensitive: false,
    );
    if (doubleExtRegex.hasMatch(path)) {
      notes.add('Double extension detected - classic disguise technique.');
    }
    // check MZ but no DOS stub
    if (ftype.startsWith('PE')) {
      final headStr = String.fromCharCodes(head);
      if (!headStr.contains('This program cannot be run in DOS mode')) {
        notes.add(
          'MZ header present but DOS stub string missing - unusual, possibly packed.',
        );
      }
    }
  } catch (e) {
    notes.add('Could not read header: $e');
  }
  return {'type': ftype, 'notes': notes};
}

Future<double> entropySample(File file, int size) async {
  try {
    const spots = 8;
    int per = min(1024 * 1024, max(65536, size ~/ spots));
    List<int> counts = List.filled(256, 0);
    int total = 0;
    final raf = await file.open();
    for (int i = 0; i < spots; i++) {
      int off = (size ~/ spots) * i;
      if (size <= per * spots && i > 0) break;
      if (off >= size) break;
      await raf.setPosition(off);
      final block = await raf.read(min(per, size - off));
      if (block.isEmpty) break;
      for (var b in block) {
        counts[b]++;
      }
      total += block.length;
    }
    await raf.close();
    if (total == 0) return 0.0;
    double ent = 0.0;
    for (var c in counts) {
      if (c > 0) {
        double p = c / total;
        ent -= p * (log(p) / ln2);
      }
    }
    return double.parse(ent.toStringAsFixed(3));
  } catch (e) {
    return 0.0;
  }
}

Future<String> hashFileWithProgress(
  File file,
  void Function(int read, int total) onProgress,
) async {
  final total = await file.length();
  final completer = Completer<Digest>();
  final sink = sha256.startChunkedConversion(
    ChunkedConversionSink.withCallback((chunks) {
      if (chunks.isNotEmpty) completer.complete(chunks.single);
    }),
  );
  int read = 0;
  await for (var chunk in file.openRead()) {
    read += chunk.length;
    sink.add(chunk);
    onProgress(read, total);
  }
  sink.close();
  final digest = await completer.future;
  return digest.toString();
}

// Threat classification ported from Python
ClassifiedThreat? classifyThreat(
  List<Map<String, dynamic>> detections,
  Map<String, dynamic>? vtAttrs,
) {
  String blob =
      detections
          .map((d) => (d['result'] ?? '') as String)
          .join(' ')
          .toLowerCase();
  String suggested = '';
  List<String> popularNames = [];
  if (vtAttrs != null) {
    final ptc =
        vtAttrs['popular_threat_classification'] as Map<String, dynamic>?;
    if (ptc != null) {
      suggested =
          (ptc['suggested_threat_label'] ?? '').toString().toLowerCase();
      final popular = ptc['popular_threat_name'] as List<dynamic>?;
      if (popular != null) {
        popularNames =
            popular.map((e) => (e['value'] ?? '').toString()).toList();
        blob = '$blob $suggested ${popularNames.join(' ')}'.toLowerCase();
      }
    }
  }

  List<ThreatKbEntry> hits = [];
  for (var entry in threatKb) {
    if (blob.contains(entry.token)) {
      hits.add(entry);
    }
  }
  if (hits.isEmpty) return null;

  hits.sort((a, b) {
    bool aGen = genericTokens.contains(a.token);
    bool bGen = genericTokens.contains(b.token);
    if (aGen != bGen) {
      return aGen ? 1 : -1;
    }
    int aSev = severityOrder[a.severity] ?? 0;
    int bSev = severityOrder[b.severity] ?? 0;
    return bSev.compareTo(aSev);
  });

  // dedup by name
  Set<String> seen = {};
  List<ThreatKbEntry> uniq = [];
  for (var h in hits) {
    if (!seen.contains(h.name)) {
      seen.add(h.name);
      uniq.add(h);
    }
  }

  String family = '';
  if (popularNames.isNotEmpty)
    family = popularNames.first;
  else if (suggested.isNotEmpty)
    family = suggested;

  return ClassifiedThreat(
    primary: uniq.first,
    also: uniq.length > 1 ? uniq.sublist(1, min(4, uniq.length)) : [],
    family: family,
    severity: uniq.first.severity,
  );
}

Map<String, dynamic> fuseVerdict(
  VtResult vt,
  List<String> staticNotes,
  String type,
  double entropy,
) {
  int score = 0;
  List<String> reasons = [];

  // API KEY BELUM DIPASANG => SEMUA hasil adalah peringatan, bukan clean
  if (vt.status == 'no_key') {
    return {
      'verdict': 'BELUM DIPERIKSA',
      'class': 'warn',
      'score': 0,
      'reasons': [
        'API Key VirusTotal belum dipasang - file hanya di-hash + heuristik lokal, TIDAK diverifikasi VirusTotal.',
        'PASANG API KEY terlebih dahulu di Tab Account, lalu scan ulang untuk mendapat hasil sebenarnya.',
      ],
    };
  }
  if (vt.status == 'quota' || vt.status == 'error') {
    return {
      'verdict': 'TIDAK DIPERIKSA',
      'class': 'meh',
      'score': 0,
      'reasons': [
        'VirusTotal tidak dapat dihubungi (${vt.detail.isNotEmpty ? vt.detail : vt.status}) - hasil belum terverifikasi.',
        'Coba scan ulang nanti (kuota harian reset otomatis).',
      ],
    };
  }

  if (vt.status == 'found') {
    int m = vt.malicious;
    int s = vt.suspicious;
    if (m >= 5) {
      score += 100;
      reasons.add('$m VirusTotal engines flag this as malicious.');
    } else if (m >= 2) {
      score += 55;
      reasons.add(
        '$m VirusTotal engines flag this - likely real, verify vendors.',
      );
    } else if (m == 1) {
      score += 18;
      reasons.add(
        '1 VirusTotal engine flags this - most likely false positive.',
      );
    } else if (s > 0) {
      score += 12;
      reasons.add('$s engines mark it suspicious.');
    } else {
      reasons.add('0 / ${vt.enginesTotal} VirusTotal engines flag this file.');
    }
    if (vt.threat != null && m >= 1) {
      reasons.add(
        'Type: ${vt.threat!.primary.name} - ${vt.threat!.primary.what}',
      );
      reasons.add('What to do: ${vt.threat!.primary.advice}');
    }
    if (vt.verifiedPublisher == 'Signed' || vt.verifiedPublisher == 'Valid') {
      score -= 15;
      reasons.add(
        'Digitally signed${vt.signature != null ? ' by ${vt.signature}' : ''}.',
      );
    }
  } else if (vt.status == 'unknown') {
    score += 15;
    reasons.add(
      'Unknown to VirusTotal - no crowd verdict, judge on local heuristics alone.',
    );
  }

  for (var n in staticNotes) {
    if (n.contains('Double extension'))
      score += 45;
    else if (n.contains('mismatch'))
      score += 30;
    else if (n.toLowerCase().contains('packed'))
      score += 12;
    else
      score += 10;
    reasons.add(n);
  }

  if (entropy > 7.8 && type.startsWith('PE')) {
    score += 12;
    reasons.add(
      'Very high entropy ($entropy) for an executable - packed or encrypted.',
    );
  }

  String verdict, vclass;
  if (score >= 80) {
    verdict = 'MALICIOUS';
    vclass = 'bad';
  } else if (score >= 35) {
    verdict = 'SUSPICIOUS';
    vclass = 'warn';
  } else if (score >= 12) {
    verdict = 'UNRATED';
    vclass = 'meh';
  } else {
    verdict = 'LIKELY CLEAN';
    vclass = 'good';
  }

  return {
    'verdict': verdict,
    'class': vclass,
    'score': max(score, 0),
    'reasons': reasons,
  };
}

// Quota tracker
class QuotaTracker {
  static const int dailyQuota = 500;
  static const int monthlyQuota = 15500;

  int dayUsed = 0;
  int monthUsed = 0;
  String day = '';
  String month = '';

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    day = prefs.getString('quota_day') ?? '';
    month = prefs.getString('quota_month') ?? '';
    dayUsed = prefs.getInt('quota_day_used') ?? 0;
    monthUsed = prefs.getInt('quota_month_used') ?? 0;

    final today = DateTime.now().toUtc().toIso8601String().substring(0, 10);
    final thisMonth = today.substring(0, 7);
    if (day != today) {
      day = today;
      dayUsed = 0;
    }
    if (month != thisMonth) {
      month = thisMonth;
      monthUsed = 0;
    }
    await _save();
  }

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('quota_day', day);
    await prefs.setString('quota_month', month);
    await prefs.setInt('quota_day_used', dayUsed);
    await prefs.setInt('quota_month_used', monthUsed);
  }

  Map<String, dynamic> snapshot() {
    final now = DateTime.now().toUtc();
    final tomorrow = DateTime.utc(now.year, now.month, now.day + 1);
    final resetsIn = tomorrow.difference(now).inSeconds;
    int dayLeft = max(0, dailyQuota - dayUsed);
    int monthLeft = max(0, monthlyQuota - monthUsed);
    return {
      'day_used': dayUsed,
      'day_limit': dailyQuota,
      'day_left': dayLeft,
      'month_used': monthUsed,
      'month_limit': monthlyQuota,
      'month_left': monthLeft,
      'resets_in': resetsIn,
      'allowed': min(dayLeft, monthLeft),
    };
  }

  Future<void> consume(int n) async {
    dayUsed += n;
    monthUsed += n;
    await _save();
  }

  int remaining() {
    final snap = snapshot();
    return snap['allowed'] as int;
  }
}

class RateLimiter {
  final double interval; // seconds
  double last = 0;
  RateLimiter({this.interval = 15.0}); // 4/min = 15 sec

  Future<void> wait() async {
    final now = DateTime.now().millisecondsSinceEpoch / 1000.0;
    final delay = last + interval - now;
    if (delay > 0) {
      await Future.delayed(Duration(milliseconds: (delay * 1000).toInt()));
    }
    last = DateTime.now().millisecondsSinceEpoch / 1000.0;
  }

  double nextIn() {
    final now = DateTime.now().millisecondsSinceEpoch / 1000.0;
    return max(0.0, last + interval - now);
  }
}

// Cache manager for VT results (30 days)
class VtCacheManager {
  static String key = 'vt_cache';
  static const int ttlSeconds = 30 * 86400;

  Future<Map<String, dynamic>> load() async {
    final prefs = await SharedPreferences.getInstance();
    final jsonStr = prefs.getString(key);
    if (jsonStr == null) return {};
    try {
      return jsonDecode(jsonStr) as Map<String, dynamic>;
    } catch (_) {
      return {};
    }
  }

  Future<void> save(Map<String, dynamic> cache) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(key, jsonEncode(cache));
  }

  Future<VtResult?> getCached(String sha256) async {
    final cache = await load();
    final entry = cache[sha256];
    if (entry == null) return null;
    final ts = entry['_ts'] as int? ?? 0;
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    if (now - ts > ttlSeconds) return null;
    final vtJson = entry['vt'] as Map<String, dynamic>;
    return _fromJson(vtJson);
  }

  Future<void> putCached(String sha256, VtResult vt) async {
    final cache = await load();
    cache[sha256] = {
      '_ts': DateTime.now().millisecondsSinceEpoch ~/ 1000,
      'vt': _toJson(vt),
    };
    await save(cache);
  }

  Map<String, dynamic> _toJson(VtResult vt) {
    return {
      'status': vt.status,
      'malicious': vt.malicious,
      'suspicious': vt.suspicious,
      'undetected': vt.undetected,
      'enginesTotal': vt.enginesTotal,
      'detections': vt.detections,
      'popularLabel': vt.popularLabel,
      'permalink': vt.permalink,
      'detail': vt.detail,
      'typeDescription': vt.typeDescription,
      'signature': vt.signature,
      'verifiedPublisher': vt.verifiedPublisher,
      'threat':
          vt.threat != null
              ? {
                'primary': {
                  'token': vt.threat!.primary.token,
                  'name': vt.threat!.primary.name,
                  'what': vt.threat!.primary.what,
                  'advice': vt.threat!.primary.advice,
                  'severity': vt.threat!.primary.severity,
                },
                'family': vt.threat!.family,
                'severity': vt.threat!.severity,
              }
              : null,
    };
  }

  VtResult _fromJson(Map<String, dynamic> json) {
    ClassifiedThreat? threat;
    if (json['threat'] != null) {
      final t = json['threat'] as Map<String, dynamic>;
      final p = t['primary'] as Map<String, dynamic>;
      threat = ClassifiedThreat(
        primary: ThreatKbEntry(
          p['token'],
          p['name'],
          p['what'],
          p['advice'],
          p['severity'],
        ),
        also: [],
        family: t['family'] ?? '',
        severity: t['severity'] ?? 'low',
      );
    }
    return VtResult(
      status: json['status'] ?? 'unknown',
      malicious: json['malicious'] ?? 0,
      suspicious: json['suspicious'] ?? 0,
      undetected: json['undetected'] ?? 0,
      enginesTotal: json['enginesTotal'] ?? 0,
      detections:
          (json['detections'] as List<dynamic>? ?? [])
              .cast<Map<String, dynamic>>(),
      threat: threat,
      popularLabel: json['popularLabel'] ?? '',
      permalink: json['permalink'] ?? '',
      detail: json['detail'] ?? '',
      typeDescription: json['typeDescription'],
      signature: json['signature'],
      verifiedPublisher: json['verifiedPublisher'],
    );
  }
}

Future<VtResult> vtLookup(
  String sha256,
  String apiKey,
  QuotaTracker quota,
  RateLimiter rate,
  VtCacheManager cache,
) async {
  if (apiKey.isEmpty) {
    return VtResult(
      status: 'no_key',
      detail: 'No VirusTotal API key configured.',
      permalink: 'https://www.virustotal.com/gui/file/$sha256',
    );
  }

  // check cache first
  final cached = await cache.getCached(sha256);
  if (cached != null) {
    return cached;
  }

  if (quota.remaining() <= 0) {
    final snap = quota.snapshot();
    return VtResult(
      status: 'quota',
      detail:
          'Daily quota used (${snap['day_used']}/${snap['day_limit']}). Resets in ${snap['resets_in'] ~/ 3600}h ${(snap['resets_in'] % 3600) ~/ 60}m.',
      permalink: 'https://www.virustotal.com/gui/file/$sha256',
    );
  }

  await rate.wait();

  final url = Uri.parse('https://www.virustotal.com/api/v3/files/$sha256');
  try {
    final response = await http
        .get(
          url,
          headers: {
            'x-apikey': apiKey,
            'accept': 'application/json',
            'User-Agent': 'vtscan-mobile/1.0',
          },
        )
        .timeout(Duration(seconds: 45));

    if (response.statusCode == 404) {
      final vt = VtResult(
        status: 'unknown',
        detail: 'VirusTotal has never seen this file.',
        permalink: 'https://www.virustotal.com/gui/file/$sha256',
      );
      await cache.putCached(sha256, vt);
      await quota.consume(1);
      return vt;
    }
    if (response.statusCode == 401) {
      return VtResult(status: 'error', detail: 'API key rejected (401).');
    }
    if (response.statusCode == 429) {
      final body = response.body;
      if (body.toLowerCase().contains('quota')) {
        final snap = quota.snapshot();
        return VtResult(
          status: 'quota',
          detail:
              'VirusTotal says quota exhausted. Local count ${snap['day_used']}/${snap['day_limit']} today. Resets in ${snap['resets_in'] ~/ 3600}h.',
          permalink: 'https://www.virustotal.com/gui/file/$sha256',
        );
      }
      return VtResult(
        status: 'error',
        detail: 'Rate limited (429). Free tier = 4 req/min.',
      );
    }
    if (response.statusCode != 200) {
      return VtResult(status: 'error', detail: 'HTTP ${response.statusCode}');
    }

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    final attrs = (data['data']?['attributes'] ?? {}) as Map<String, dynamic>;
    final stats = (attrs['last_analysis_stats'] ?? {}) as Map<String, dynamic>;
    final results =
        (attrs['last_analysis_results'] ?? {}) as Map<String, dynamic>;

    List<Map<String, dynamic>> detections = [];
    results.forEach((eng, r) {
      final cat = (r as Map<String, dynamic>)['category'];
      if (cat == 'malicious' || cat == 'suspicious') {
        detections.add({
          'engine': eng,
          'category': cat,
          'result': r['result'] ?? 'detected',
        });
      }
    });
    detections.sort(
      (a, b) => (a['engine'] as String).toLowerCase().compareTo(
        (b['engine'] as String).toLowerCase(),
      ),
    );

    int total = 0;
    for (var k in [
      'malicious',
      'suspicious',
      'undetected',
      'harmless',
      'timeout',
      'failure',
      'type-unsupported',
    ]) {
      total += (stats[k] as int? ?? 0);
    }

    final threat = classifyThreat(detections, attrs);

    final vt = VtResult(
      status: 'found',
      malicious: stats['malicious'] ?? 0,
      suspicious: stats['suspicious'] ?? 0,
      undetected: stats['undetected'] ?? 0,
      enginesTotal: total,
      detections: detections,
      threat: threat,
      popularLabel:
          (attrs['popular_threat_classification']?['suggested_threat_label'] ??
                  '')
              as String,
      permalink: 'https://www.virustotal.com/gui/file/$sha256',
      typeDescription: attrs['type_description'] as String?,
      signature:
          (attrs['signature_info']?['product'] ??
                  attrs['signature_info']?['description'])
              as String?,
      verifiedPublisher: (attrs['signature_info']?['verified'])?.toString(),
    );

    await cache.putCached(sha256, vt);
    await quota.consume(1);
    return vt;
  } catch (e) {
    return VtResult(status: 'error', detail: 'network: $e');
  }
}

// -------------------- UI --------------------

class VTScanHome extends StatefulWidget {
  final VoidCallback? onLogout;
  VTScanHome({super.key, this.onLogout});

  @override
  State<VTScanHome> createState() => _VTScanHomeState();
}

class _VTScanHomeState extends State<VTScanHome> {
  int tabIndex = 0;
  final List<ScanItem> scannedItems = [];
  String apiKey = '';
  final QuotaTracker quota = QuotaTracker();
  final RateLimiter rate = RateLimiter(interval: 15);
  final VtCacheManager cache = VtCacheManager();
  final List<int> _tabHistory = [
    0,
  ]; // tab sebelumnya (0=Scan, 1=Results, 2=Guard, 3=Files, 4=Account)
  final Map<String, Object?> _guardNative = {}; // native guard state
  Timer? _nativeGuardPoll;
  StreamSubscription<dynamic>? _nativeGuardSub;
  int _explorerKey = 0; // kunci untuk force refresh Explorer

  static MethodChannel _nativeGuardChannel = MethodChannel('vtguard');
  static EventChannel _nativeGuardEvents = EventChannel('vtguard_events');

  // FIX #4: handle back navigation (dikintercept, tidak pernah exit)
  bool _handleBack() {
    // Explorer (tab 3) -> batal pemilihan jika ada, jika tidak -> naik folder handled internal
    if (tabIndex == 3) {
      _explorerKey++;
      setState(() {});
      return false; // handled: selection di-cancel (ExplorerTab rebuild dengan key baru)
    }
    // Jika ada history tab > 1, kembali ke tab sebelumnya
    if (_tabHistory.length > 1) {
      _tabHistory.removeLast();
      setState(() => tabIndex = _tabHistory.last);
      return false; // handled: navigasi tab, jangan pop
    }
    // Jika di tab Scan (home) tanpa history -> MINIMIZE app (bukan exit)
    minimizeApp();
    return false; // handled: minimize, tidak exit
  }

  @override
  void initState() {
    super.initState();
    _loadKeyAndQuota();
    _loadSession();
    _setupNativeGuard();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() {});
    });
    // POPUP PANDU TAB - muncul otomatis hanya sekali saat pertama login
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      try {
        final prefs = await SharedPreferences.getInstance();
        if (prefs.getBool('vt_tab_guide_shown') != true) {
          await showTabInfoPopup(context, 0); // pertama kali: tab Scan
          if (mounted) {
            await prefs.setBool('vt_tab_guide_shown', true);
          }
        }
      } catch (_) {}
    });
  }

  @override
  void dispose() {
    _nativeGuardPoll?.cancel();
    _nativeGuardSub?.cancel();
    super.dispose();
  }

  Future<void> _setupNativeGuard() async {
    try {
      // Set listener on EventChannel (StreamSubscription bukan Future, jangan await)
      _nativeGuardSub = _nativeGuardEvents.receiveBroadcastStream().listen((
        data,
      ) {
        if (data is Map) _handleNativeThreat(Map<String, dynamic>.from(data));
      }, onError: (_) {});
      // Get initial status
      final status = await _nativeGuardChannel
          .invokeMethod<Map<String, dynamic>>('status');
      if (status != null) {
        _guardNative['state'] = status['state'];
        _guardNative['roots'] = status['roots'];
        _guardNative['known'] = status['known'];
        if (mounted) setState(() {});
      }
    } catch (_) {}
  }

  void _handleNativeThreat(Map<String, dynamic> data) {
    // Build ScanItem dari threat JSON
    final path = data['path'] as String? ?? '';
    final name = data['name'] as String? ?? '';
    final size = data['size'] as int? ?? 0;
    final sha256 = data['sha256'] as String? ?? '';
    final vClass = data['vclass'] as String? ?? 'meh';
    final verdict = data['verdict'] as String? ?? 'UNRATED';
    final vtMal = data['malicious'] as int? ?? 0;
    final vtTotal = data['enginesTotal'] as int? ?? 0;
    final permalink = data['permalink'] as String? ?? '';
    final reasonList =
        (data['reasons'] as List<dynamic>? ?? [])
            .map((e) => e.toString())
            .toList();

    final file = File(path);
    final vt = VtResult(
      status: 'found',
      malicious: vtMal,
      enginesTotal: vtTotal,
      permalink: permalink,
    );
    final item = ScanItem(
      file: file,
      name: name,
      rel: path,
      size: size,
      sha256: sha256,
      type: data['type'] as String? ?? 'unknown',
      notes:
          (data['notes'] as List<dynamic>? ?? [])
              .map((e) => e.toString())
              .toList(),
      entropy: (data['entropy'] as num?)?.toDouble() ?? 0.0,
      vt: vt,
      verdict: verdict,
      vclass: vClass,
      score: (data['score'] as num?)?.toInt() ?? 0,
      reasons: reasonList,
    );

    if (mounted) {
      setState(() {
        if (!scannedItems.any((e) => e.file.path == path)) {
          scannedItems.insert(0, item);
        }
      });
      _saveSession();
      _showThreatPopup(item);
    }
  }

  Future<void> _showThreatPopup(ScanItem item) async {
    // tab 1 = Results — tampilkan dialog popup di sini; di tab lain cukup snackbar
    if (tabIndex != 1) {
      // skip jika tidak di tab Results — cukup snackbar
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('🛡️ Ditemukan: ${item.name} — ${item.verdict}'),
            backgroundColor: item.vclass == 'bad' ? Colors.red : Colors.orange,
          ),
        );
      }
      return;
    }
    if (mounted) {
      showDialog(
        context: context,
        builder:
            (c) => AlertDialog(
              backgroundColor: Theme.of(context).colorScheme.surface,
              title: Row(
                children: [
                  Icon(
                    Icons.warning_rounded,
                    color:
                        item.vclass == 'bad' ? AppPalette.bad : AppPalette.warn,
                  ),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '🚨 File Berbahaya Terdeteksi',
                      style: TextStyle(
                        color:
                            item.vclass == 'bad'
                                ? AppPalette.bad
                                : AppPalette.warn,
                      ),
                    ),
                  ),
                ],
              ),
              content: SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: 320),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'File: ${item.name}',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                      SizedBox(height: 6),
                      Text(
                        'Path: ${item.file.path}',
                        style: TextStyle(
                          fontSize: 11,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                      SizedBox(height: 8),
                      Container(
                        padding: EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: (item.vclass == 'bad'
                                  ? AppPalette.bad
                                  : AppPalette.warn)
                              .withOpacity(0.15),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: (item.vclass == 'bad'
                                    ? AppPalette.bad
                                    : AppPalette.warn)
                                .withOpacity(0.4),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Verdict: ${item.verdict}',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color:
                                    item.vclass == 'bad'
                                        ? AppPalette.bad
                                        : AppPalette.warn,
                              ),
                            ),
                            SizedBox(height: 4),
                            Text(
                              '${item.vt?.malicious ?? 0}/${item.vt?.enginesTotal ?? 0} engine flag',
                              style: TextStyle(fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                      SizedBox(height: 10),
                      ...item.reasons
                          .take(3)
                          .map(
                            (r) => Padding(
                              padding: EdgeInsets.only(bottom: 4),
                              child: Text(
                                '• $r',
                                style: TextStyle(fontSize: 12),
                              ),
                            ),
                          ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(c),
                  child: Text('Tutup'),
                ),
                ElevatedButton(
                  onPressed: () {
                    Navigator.pop(c);
                    final uri = Uri.parse(
                      'https://www.virustotal.com/gui/file/${item.sha256}',
                    );
                    launchUrl(uri, mode: LaunchMode.externalApplication);
                  },
                  child: Text('Buka di VirusTotal'),
                ),
              ],
            ),
      );
    }
  }

  Future<void> _loadKeyAndQuota() async {
    final prefs = await SharedPreferences.getInstance();
    apiKey = prefs.getString('vt_api_key') ?? '';
    await quota.load();
    setState(() {});
  }

  Future<void> _saveKey(String key) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('vt_api_key', key.trim());
    setState(() => apiKey = key.trim());
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('API Key disimpan & persisten'),
          backgroundColor: Colors.green,
        ),
      );
    }
  }

  // === SESSION PERSISTENCE seperti session.json di versi Python ===
  Future<void> _loadSession() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final jsonStr = prefs.getString('vtscan_session');
      if (jsonStr == null) return;
      final List<dynamic> list = jsonDecode(jsonStr);
      List<ScanItem> loaded = [];
      for (var m in list) {
        try {
          final map = m as Map<String, dynamic>;
          final filePath = map['filePath'] as String? ?? '';
          final file = File(filePath);
          final vtMap = map['vt'] as Map<String, dynamic>?;
          VtResult? vt;
          if (vtMap != null) {
            vt = VtResult(
              status: vtMap['status'] ?? 'unknown',
              malicious: vtMap['malicious'] ?? 0,
              suspicious: vtMap['suspicious'] ?? 0,
              undetected: vtMap['undetected'] ?? 0,
              enginesTotal: vtMap['enginesTotal'] ?? 0,
              detail: vtMap['detail'] ?? '',
              permalink: vtMap['permalink'] ?? '',
              popularLabel: vtMap['popularLabel'] ?? '',
              typeDescription: vtMap['typeDescription'],
              signature: vtMap['signature'],
              verifiedPublisher: vtMap['verifiedPublisher'],
            );
          }
          loaded.add(
            ScanItem(
              file: file,
              name: map['name'] ?? 'unknown',
              rel: map['rel'] ?? 'unknown',
              size: map['size'] ?? 0,
              sha256: map['sha256'] ?? '',
              type: map['type'] ?? 'unknown',
              notes: List<String>.from(map['notes'] ?? []),
              entropy: (map['entropy'] ?? 0).toDouble(),
              vt: vt,
              verdict: map['verdict'] ?? '...',
              vclass: map['vclass'] ?? 'meh',
              score: map['score'] ?? 0,
              reasons: List<String>.from(map['reasons'] ?? []),
            ),
          );
        } catch (_) {}
      }
      if (loaded.isNotEmpty) {
        setState(() {
          scannedItems.clear();
          scannedItems.addAll(loaded);
        });
      }
    } catch (_) {}
  }

  Future<void> _saveSession() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final list =
          scannedItems
              .map(
                (e) => {
                  'filePath': e.file.path,
                  'name': e.name,
                  'rel': e.rel,
                  'size': e.size,
                  'sha256': e.sha256,
                  'type': e.type,
                  'notes': e.notes,
                  'entropy': e.entropy,
                  'verdict': e.verdict,
                  'vclass': e.vclass,
                  'score': e.score,
                  'reasons': e.reasons,
                  'vt':
                      e.vt != null
                          ? {
                            'status': e.vt!.status,
                            'malicious': e.vt!.malicious,
                            'suspicious': e.vt!.suspicious,
                            'undetected': e.vt!.undetected,
                            'enginesTotal': e.vt!.enginesTotal,
                            'detail': e.vt!.detail,
                            'permalink': e.vt!.permalink,
                            'popularLabel': e.vt!.popularLabel,
                            'typeDescription': e.vt!.typeDescription,
                            'signature': e.vt!.signature,
                            'verifiedPublisher': e.vt!.verifiedPublisher,
                          }
                          : null,
                },
              )
              .toList();
      await prefs.setString('vtscan_session', jsonEncode(list));
    } catch (_) {}
  }

  Future<void> _clearSession() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('vtscan_session');
    setState(() => scannedItems.clear());
  }

  void _addScannedItems(List<ScanItem> items) {
    setState(() {
      scannedItems.addAll(items);
    });
    _saveSession();
    EventTracker.trackScan(items.length);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _handleBack();
      },
      child: Scaffold(
        appBar: AppBar(
          title: RichText(
            text: TextSpan(
              children: [
                TextSpan(
                  text: 'VT',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurface,
                    fontWeight: FontWeight.bold,
                    fontSize: 22,
                  ),
                ),
                TextSpan(
                  text: 'Scan',
                  style: TextStyle(
                    color: AppPalette.accent,
                    fontWeight: FontWeight.bold,
                    fontSize: 22,
                  ),
                ),
                TextSpan(
                  text: ' Mobile',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurface,
                    fontSize: 16,
                  ),
                ),
              ],
            ),
          ),
          backgroundColor: Theme.of(context).colorScheme.surface,
          centerTitle: false,
          actions: [
            // TOMBOL INFO - buka popup penjelasan tab yang sedang aktif
            IconButton(
              icon: Icon(
                Icons.info_outline_rounded,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
              onPressed: () => showTabInfoPopup(context, tabIndex),
              tooltip: 'Panduan Tab',
            ),
            // TOMBOL TOGGLE DARK / LIGHT MODE
            IconButton(
              icon: Icon(
                ThemeState.isDark
                    ? Icons.wb_sunny_rounded
                    : Icons.nights_stay_rounded,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
              onPressed: () {
                ThemeState.toggle();
                setState(() {});
              },
              tooltip: ThemeState.isDark ? 'Mode Terang' : 'Mode Gelap',
            ),
            Padding(
              padding: EdgeInsets.only(right: 12),
              child: Center(
                child: Container(
                  padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surfaceVariant,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: Theme.of(context).colorScheme.outline,
                    ),
                  ),
                  child: Text(
                    '${scannedItems.length} files',
                    style: TextStyle(
                      fontSize: 11,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        body: IndexedStack(
          index: tabIndex,
          children: [
            ScanTab(
              apiKey: apiKey,
              quota: quota,
              rate: rate,
              cache: cache,
              onScanned: _addScannedItems,
              existingItems: scannedItems,
            ),
            ResultsTab(
              items: scannedItems,
              onClear: _clearSession,
              apiKey: apiKey,
            ),
            GuardTab(
              apiKey: apiKey,
              quota: quota,
              rate: rate,
              cache: cache,
              items: scannedItems,
              nativeGuard: _guardNative,
              onSaveKey: _saveKey,
              onNewThreat: (item) {
                setState(() {
                  // avoid duplicate
                  if (!scannedItems.any((e) => e.file.path == item.file.path)) {
                    scannedItems.add(item);
                  }
                });
                _saveSession();
              },
            ),
            ExplorerTab(key: ValueKey(_explorerKey)),
            AccountTab(
              apiKey: apiKey,
              quota: quota,
              onSave: _saveKey,
              onLogout: widget.onLogout,
            ),
          ],
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: tabIndex,
          onDestinationSelected: (i) {
            if (i == tabIndex) return;
            final tabLabels = ['Scan', 'Results', 'Guard', 'Files', 'Account'];
            EventTracker.trackTab(tabLabels[i] ?? 'tab_$i');
            setState(() {
              _tabHistory.add(i); // simpan tab sebelumnya
              tabIndex = i;
            });
          },
          backgroundColor: Theme.of(context).colorScheme.surface,
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.folder_open_rounded),
              label: 'Scan',
            ),
            NavigationDestination(
              icon: Icon(Icons.list_alt_rounded),
              label: 'Results',
            ),
            NavigationDestination(
              icon: Icon(Icons.shield_rounded),
              label: 'Guard',
            ),
            NavigationDestination(
              icon: Icon(Icons.folder_copy_rounded),
              label: 'Files',
            ),
            NavigationDestination(
              icon: Icon(Icons.person_outline_rounded),
              label: 'Account',
            ),
          ],
        ),
      ),
    );
  }
}

// SCAN TAB
class ScanTab extends StatefulWidget {
  final String apiKey;
  final QuotaTracker quota;
  final RateLimiter rate;
  final VtCacheManager cache;
  final Function(List<ScanItem>) onScanned;
  final List<ScanItem> existingItems;

  ScanTab({
    super.key,
    required this.apiKey,
    required this.quota,
    required this.rate,
    required this.cache,
    required this.onScanned,
    this.existingItems = const [],
  });

  @override
  State<ScanTab> createState() => _ScanTabState();
}

class _ScanTabState extends State<ScanTab> {
  List<ScanItem> pending = [];
  bool isHashing = false;
  bool isLookup = false;
  String stage = 'Siap scan file di HP';
  double progress = 0;
  String logText = '';
  int overall = 0;
  int totalFiles = 0;

  void _log(String t) {
    setState(() => logText = '$t\n$logText');
  }

  Future<void> _pickFiles() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        allowMultiple: true,
        withData: false,
      );
      if (result == null) return;
      Map<String, ScanItem> existingMap = {
        for (var e in widget.existingItems) e.file.path: e,
      };
      List<ScanItem> items = [];
      for (var f in result.files) {
        if (f.path == null) continue;
        final file = File(f.path!);
        final size = await file.length();
        final existing = existingMap[f.path!];
        if (existing != null &&
            existing.size == size &&
            existing.sha256.isNotEmpty) {
          items.add(
            ScanItem(
              file: file,
              name: f.name,
              rel: f.path!,
              size: size,
              sha256: existing.sha256,
              type: existing.type,
              notes: existing.notes,
              entropy: existing.entropy,
              vt:
                  existing.vt?.status == 'quota' ||
                          existing.vt?.status == 'error'
                      ? null
                      : existing.vt,
              verdict:
                  existing.vt?.status == 'quota' ||
                          existing.vt?.status == 'error'
                      ? 'PENDING VT'
                      : existing.verdict,
              vclass: existing.vt?.status == 'quota' ? 'meh' : existing.vclass,
              score: existing.score,
              reasons: existing.reasons,
            ),
          );
        } else {
          items.add(
            ScanItem(file: file, name: f.name, rel: f.path!, size: size),
          );
        }
      }
      setState(() {
        pending = items;
        totalFiles = items.length;
        stage =
            '${items.length} file dipilih, ${items.fold(0, (a, b) => a + b.size)} bytes total (reuse: ${items.where((e) => e.sha256.isNotEmpty).length})';
        progress = 0;
        overall = 0;
      });
      _log(
        'Picked ${items.length} files, total ${humanBytes(items.fold(0, (a, b) => a + b.size))} reuse ${items.where((e) => e.sha256.isNotEmpty).length}',
      );
    } catch (e) {
      _log('Pick error: $e');
    }
  }

  Future<void> _pickFolder() async {
    try {
      // Dialog opsi dulu
      bool recursive = true;
      final opts = await showDialog<Map<String, bool>>(
        context: context,
        builder: (c) {
          bool rec = true;
          bool hidden = false;
          return StatefulBuilder(
            builder: (c, setSt) {
              return AlertDialog(
                backgroundColor: Theme.of(context).colorScheme.surface,
                title: Text('Scan Folder', style: TextStyle(fontSize: 16)),
                content: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Pilih folder (mis: Download). Semua file di dalamnya akan di-list dan di-hash lokal.',
                      style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                    SizedBox(height: 12),
                    CheckboxListTile(
                      value: rec,
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        'Recursive (subfolder)',
                        style: TextStyle(fontSize: 13),
                      ),
                      onChanged: (v) => setSt(() => rec = v ?? true),
                    ),
                    CheckboxListTile(
                      value: hidden,
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        'Include hidden (.nomedia)',
                        style: TextStyle(fontSize: 13),
                      ),
                      onChanged: (v) => setSt(() => hidden = v ?? false),
                    ),
                  ],
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(c),
                    child: Text('Batal'),
                  ),
                  ElevatedButton(
                    onPressed:
                        () => Navigator.pop(c, {
                          'recursive': rec,
                          'hidden': hidden,
                        }),
                    child: Text('Pilih Folder'),
                  ),
                ],
              );
            },
          );
        },
      );
      if (opts == null) return;
      recursive = opts['recursive'] ?? true;
      bool includeHidden = opts['hidden'] ?? false;

      String? dirPath = await FilePicker.platform.getDirectoryPath(
        dialogTitle: 'Pilih folder untuk di-scan',
      );
      if (dirPath == null) {
        _log('Folder pick dibatalkan');
        return;
      }

      setState(() {
        stage = 'Listing folder $dirPath ...';
        progress = 0.1;
      });
      _log('Listing $dirPath recursive=$recursive');

      final dir = Directory(dirPath);
      if (!await dir.exists()) {
        _log('Folder tidak ada: $dirPath');
        return;
      }

      List<ScanItem> items = [];
      int skippedHidden = 0;
      int skippedTooBig = 0;
      const int maxFiles = 500; // safety
      const int maxSize = 2 * 1024 * 1024 * 1024; // 2GB skip

      await for (var entity in dir.list(
        recursive: recursive,
        followLinks: false,
      )) {
        if (entity is File) {
          final p = entity.path;
          final name = p.split('/').last;
          if (!includeHidden && name.startsWith('.')) {
            skippedHidden++;
            continue;
          }
          try {
            final sz = await entity.length();
            if (sz > maxSize) {
              skippedTooBig++;
              continue;
            }
            // skip 0-byte yang tidak penting? tetap masuk tapi log
            items.add(ScanItem(file: entity, name: name, rel: p, size: sz));
            if (items.length >= maxFiles) {
              _log(
                'Batas $maxFiles file tercapai, stop listing (folder terlalu besar)',
              );
              break;
            }
            if (items.length % 50 == 0) {
              setState(
                () => stage = 'Listing... ${items.length} file ditemukan',
              );
            }
          } catch (_) {}
        }
      }

      if (items.isEmpty) {
        setState(
          () =>
              stage =
                  'Folder kosong atau tidak ada file yang bisa diakses di $dirPath',
        );
        _log('No files in $dirPath (hidden skipped: $skippedHidden)');
        if (mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text('Tidak ada file di $dirPath')));
        }
        return;
      }

      items.sort(
        (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
      );

      setState(() {
        pending = items;
        totalFiles = items.length;
        stage =
            '${items.length} file dari folder ${dirPath.split('/').last} • ${humanBytes(items.fold(0, (a, b) => a + b.size))} total (hidden skip: $skippedHidden, too big: $skippedTooBig)';
        progress = 0;
        overall = 0;
      });
      _log(
        'Picked folder $dirPath -> ${items.length} files, ${humanBytes(items.fold(0, (a, b) => a + b.size))}',
      );
    } catch (e) {
      _log('Folder pick error: $e');
      if (mounted)
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Folder error: $e')));
    }
  }

  Future<void> _openStorageBrowser() async {
    try {
      // buka browser internal dengan data scan existing
      final files = await Navigator.push<List<File>>(
        context,
        MaterialPageRoute(
          builder:
              (_) => StorageBrowserScreen(existingItems: widget.existingItems),
        ),
      );
      if (files == null || files.isEmpty) return;
      List<ScanItem> items = [];
      // reuse hash jika sudah pernah di-scan (untuk resume tanpa ulang hash 10GB)
      Map<String, ScanItem> existingMap = {
        for (var e in widget.existingItems) e.file.path: e,
      };
      for (var file in files) {
        try {
          final sz = await file.length();
          final existing = existingMap[file.path];
          if (existing != null &&
              existing.size == sz &&
              existing.sha256.isNotEmpty) {
            // reuse untuk resume quota habis
            items.add(
              ScanItem(
                file: file,
                name: p.basename(file.path),
                rel: file.path,
                size: sz,
                sha256: existing.sha256,
                type: existing.type,
                notes: existing.notes,
                entropy: existing.entropy,
                vt:
                    existing.vt?.status == 'quota' ||
                            existing.vt?.status == 'error'
                        ? null
                        : existing.vt,
                verdict:
                    existing.vt?.status == 'quota' ||
                            existing.vt?.status == 'error'
                        ? 'PENDING VT'
                        : existing.verdict,
                vclass:
                    existing.vt?.status == 'quota' ? 'meh' : existing.vclass,
                score: existing.score,
                reasons: existing.reasons,
              ),
            );
          } else {
            items.add(
              ScanItem(
                file: file,
                name: p.basename(file.path),
                rel: file.path,
                size: sz,
              ),
            );
          }
        } catch (_) {}
      }
      setState(() {
        pending = items;
        totalFiles = items.length;
        stage =
            '${items.length} file dari Storage Browser • ${humanBytes(items.fold(0, (a, b) => a + b.size))} total (reuse hash: ${items.where((e) => e.sha256.isNotEmpty).length})';
        progress = 0;
        overall = 0;
      });
      _log(
        'Browser picked ${items.length} files, reuse ${items.where((e) => e.sha256.isNotEmpty).length} hash',
      );
    } catch (e) {
      _log('Browser error: $e');
    }
  }

  Future<void> _startScan() async {
    if (pending.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Pilih file dulu')));
      return;
    }
    if (widget.apiKey.isEmpty) {
      final confirm = await showDialog<bool>(
        context: context,
        builder:
            (c) => AlertDialog(
              title: Text('No API Key'),
              content: Text(
                'API Key VirusTotal BELUM dipasang. File hanya akan di-hash + heuristik lokal - SEMUA hasil akan ditandai "BELUM DIPERIKSA" (bukan clean). Pasang API Key di Tab Account untuk verifikasi VirusTotal. Tetap lanjut?',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(c, false),
                  child: Text('Batal'),
                ),
                ElevatedButton(
                  onPressed: () => Navigator.pop(c, true),
                  child: Text('Lanjut Tanpa Verifikasi'),
                ),
              ],
            ),
      );
      if (confirm != true) return;
    }

    setState(() {
      isHashing = true;
      isLookup = false;
      stage = 'Phase 1/2: Hashing lokal (tidak upload)';
      progress = 0;
      overall = 0;
    });

    List<ScanItem> hashed = [];
    int doneBytes = 0;
    final totalBytes = pending.fold(0, (a, b) => a + b.size);
    int reused = 0;

    for (int idx = 0; idx < pending.length; idx++) {
      final item = pending[idx];
      // resume: jika sudah ada hash, skip hashing (penting untuk file 10GB yang token habis)
      if (item.sha256.isNotEmpty) {
        setState(() {
          stage =
              '[${idx + 1}/${pending.length}] Reuse hash ${item.name} (${item.sha256.substring(0, 16)}...)';
          progress = 1;
          overall =
              totalBytes > 0
                  ? ((doneBytes + item.size) * 100 ~/ totalBytes)
                  : 100;
        });
        hashed.add(item);
        doneBytes += item.size;
        reused++;
        _log('Reuse hash ${item.name} -> ${item.sha256}');
        continue;
      }
      setState(() {
        stage =
            '[${idx + 1}/${pending.length}] Hashing ${item.name} (${humanBytes(item.size)})';
      });
      try {
        final sha = await hashFileWithProgress(item.file, (read, total) {
          setState(() {
            progress = total > 0 ? read / total : 1;
            overall =
                totalBytes > 0 ? ((doneBytes + read) * 100 ~/ totalBytes) : 100;
          });
        });
        final ident = await identifyFile(item.file);
        final ent = await entropySample(item.file, item.size);
        item.sha256 = sha;
        item.type = ident['type'];
        item.notes = List<String>.from(ident['notes']);
        item.entropy = ent;
        hashed.add(item);
        doneBytes += item.size;
        _log(
          'Hashed ${item.name} -> $sha (${humanBytes(item.size)}) type=${item.type} entropy=$ent',
        );
      } catch (e) {
        item.error = e.toString();
        item.verdict = 'ERROR';
        item.vclass = 'meh';
        _log('Hash error ${item.name}: $e');
        hashed.add(item);
      }
    }

    setState(() {
      isHashing = false;
      progress = 1;
      stage = 'Phase 1 selesai: ${hashed.length} file hashed (reuse ${reused})';
    });

    if (widget.apiKey.isEmpty) {
      // only heuristic fuse without VT
      for (var item in hashed) {
        final vt = VtResult(
          status: 'no_key',
          detail: 'no API key',
          permalink: 'https://www.virustotal.com/gui/file/${item.sha256}',
        );
        item.vt = vt;
        final fused = fuseVerdict(vt, item.notes, item.type, item.entropy);
        item.verdict = fused['verdict'];
        item.vclass = fused['class'];
        item.score = fused['score'];
        item.reasons = List<String>.from(fused['reasons']);
      }
      widget.onScanned(hashed);
      setState(() {
        stage =
            'Selesai TANPA VT - ${hashed.length} file = BELUM DIPERIKSA (pasang API Key di Tab Account)';
        isLookup = false;
      });
      return;
    }

    // Phase 2: VT lookup
    setState(() {
      isLookup = true;
      stage = 'Phase 2/2: VirusTotal lookup (4/min, hash only)';
    });

    for (int i = 0; i < hashed.length; i++) {
      final item = hashed[i];
      if (item.sha256.isEmpty) continue;
      // resume: jika sudah ada VT result valid (bukan quota/error), skip lookup untuk hemat quota
      if (item.vt != null &&
          (item.vt!.status == 'found' || item.vt!.status == 'unknown') &&
          item.verdict != 'PENDING VT') {
        setState(() {
          stage =
              '[${i + 1}/${hashed.length}] Skip VT (cached) ${item.name} -> ${item.verdict}';
          overall = ((i + 1) * 100 ~/ hashed.length);
        });
        _log('Skip VT lookup ${item.name}: already ${item.verdict}');
        continue;
      }
      final nextIn = widget.rate.nextIn();
      if (nextIn > 0.5) {
        setState(
          () =>
              stage =
                  '[${i + 1}/${hashed.length}] Rate limit - next lookup in ${nextIn.toStringAsFixed(0)}s',
        );
      }
      final vt = await vtLookup(
        item.sha256,
        widget.apiKey,
        widget.quota,
        widget.rate,
        widget.cache,
      );
      item.vt = vt;
      final fused = fuseVerdict(vt, item.notes, item.type, item.entropy);
      item.verdict = fused['verdict'];
      item.vclass = fused['class'];
      item.score = fused['score'];
      item.reasons = List<String>.from(fused['reasons']);
      setState(() {
        stage =
            '[${i + 1}/${hashed.length}] ${item.name} -> ${vt.status} ${vt.malicious}/${vt.enginesTotal} ${item.verdict}';
        overall = ((i + 1) * 100 ~/ hashed.length);
      });
      _log(
        'Lookup ${item.name}: ${vt.status} ${vt.malicious}/${vt.enginesTotal} -> ${item.verdict}',
      );
      if (vt.status == 'quota') {
        _log(
          'Quota habis, berhenti. Sisa file disimpan, lanjut besok tanpa ulang hash.',
        );
        break;
      }
    }

    widget.onScanned(hashed);
    setState(() {
      isLookup = false;
      stage = 'Complete - ${hashed.length} file selesai';
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: EdgeInsets.all(16),
      children: [
        // Drop zone like original
        Container(
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceVariant,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: Theme.of(context).colorScheme.outline,
              width: 2,
              style: BorderStyle.solid,
            ),
          ),
          padding: EdgeInsets.all(20),
          child: Column(
            children: [
              Icon(
                Icons.folder_open_rounded,
                size: 48,
                color: AppPalette.accent,
              ),
              SizedBox(height: 10),
              Text(
                'Pick files or folder from your phone',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              SizedBox(height: 6),
              Text(
                'Hashed locally on device — nothing is uploaded, no size limit.\nFile besar 100MB+ juga bisa. Folder Download bisa di-scan langsung.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontSize: 13,
                ),
              ),
              SizedBox(height: 16),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 10,
                runSpacing: 10,
                children: [
                  ElevatedButton.icon(
                    onPressed: _openStorageBrowser,
                    icon: Icon(
                      Icons.folder_open_rounded,
                      size: 18,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                    label: Text(
                      'Browse Storage',
                      style: TextStyle(
                        fontSize: 13,
                        color: Theme.of(context).colorScheme.onSurface,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppPalette.accent,
                      foregroundColor: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                  ElevatedButton.icon(
                    onPressed: (isHashing || isLookup) ? null : _startScan,
                    icon: Icon(
                      Icons.shield_rounded,
                      size: 18,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                    label: Text(
                      'Start Scan',
                      style: TextStyle(
                        fontSize: 13,
                        color: Theme.of(context).colorScheme.onSurface,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.green.shade700,
                      foregroundColor: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                ],
              ),
              SizedBox(height: 8),
              Text(
                'API Key: ${widget.apiKey.isEmpty ? 'BELUM DI-SET (tab API Key)' : 'Terpasang ✓'} • Quota left today: ${widget.quota.snapshot()['day_left']}',
                style: TextStyle(
                  fontSize: 11,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        SizedBox(height: 12),
        // Progress card
        Card(
          color: Theme.of(context).colorScheme.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: Theme.of(context).colorScheme.outline),
          ),
          child: Padding(
            padding: EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  stage,
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                ),
                SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: progress,
                    minHeight: 9,
                    backgroundColor:
                        Theme.of(context).colorScheme.surfaceVariant,
                    valueColor: AlwaysStoppedAnimation(AppPalette.accent),
                  ),
                ),
                SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'File: ${(progress * 100).toStringAsFixed(1)}%',
                      style: TextStyle(
                        fontSize: 11,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        fontFamily: 'monospace',
                      ),
                    ),
                    Text(
                      'Overall: $overall%',
                      style: TextStyle(
                        fontSize: 11,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        fontFamily: 'monospace',
                      ),
                    ),
                  ],
                ),
                SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: overall / 100,
                    minHeight: 5,
                    backgroundColor:
                        Theme.of(context).colorScheme.surfaceVariant,
                    valueColor: AlwaysStoppedAnimation(
                      Theme.of(context).colorScheme.primary,
                    ),
                  ),
                ),
                SizedBox(height: 10),
                Container(
                  height: 120,
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.background,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  padding: EdgeInsets.all(8),
                  child: SingleChildScrollView(
                    child: Text(
                      logText,
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 10.5,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        SizedBox(height: 12),
        if (pending.isNotEmpty)
          Card(
            color: Theme.of(context).colorScheme.surface,
            child: Padding(
              padding: EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        'Pending Files (${pending.length})',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                      Spacer(),
                      if (pending.length > 25)
                        Text(
                          'showing 25/${pending.length}',
                          style: TextStyle(
                            fontSize: 10,
                            color:
                                Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                        ),
                      IconButton(
                        icon: Icon(Icons.clear_all_rounded, size: 18),
                        tooltip: 'Clear pending',
                        onPressed:
                            () => setState(() {
                              pending.clear();
                              stage = 'Pending cleared';
                            }),
                      ),
                    ],
                  ),
                  SizedBox(height: 8),
                  ...pending
                      .take(25)
                      .map(
                        (e) => ListTile(
                          dense: true,
                          visualDensity: VisualDensity.compact,
                          leading: Icon(
                            Icons.insert_drive_file_rounded,
                            size: 20,
                          ),
                          title: Text(
                            e.name,
                            style: TextStyle(fontSize: 13),
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(
                            '${humanBytes(e.size)} • ${e.rel.length > 40 ? '...' + e.rel.substring(e.rel.length - 40) : e.rel}',
                            style: TextStyle(
                              fontSize: 10,
                              color:
                                  Theme.of(
                                    context,
                                  ).colorScheme.onSurfaceVariant,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing:
                              e.sha256.isEmpty
                                  ? Icon(Icons.hourglass_empty, size: 16)
                                  : Icon(
                                    Icons.check_circle,
                                    color: Colors.green,
                                    size: 16,
                                  ),
                        ),
                      ),
                  if (pending.length > 25)
                    Padding(
                      padding: EdgeInsets.only(top: 8),
                      child: Center(
                        child: Text(
                          '+ ${pending.length - 25} file lagi akan di-scan',
                          style: TextStyle(
                            fontSize: 11,
                            color:
                                Theme.of(context).colorScheme.onSurfaceVariant,
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        SizedBox(height: 20),
        Text(
          'Catatan: Versi mobile tidak bisa pakai Microsoft Defender (hanya Windows). Deteksi mengandalkan VT hash lookup + heuristik lokal (magic-byte, double extension, entropy). File tetap READ-ONLY, tidak pernah dihapus.',
          style: TextStyle(
            fontSize: 11,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
            fontStyle: FontStyle.italic,
          ),
        ),
      ],
    );
  }
}

// RESULTS TAB
class ResultsTab extends StatefulWidget {
  final List<ScanItem> items;
  final VoidCallback? onClear;
  final String apiKey;
  ResultsTab({super.key, required this.items, this.onClear, this.apiKey = ''});

  @override
  State<ResultsTab> createState() => _ResultsTabState();
}

class _ResultsTabState extends State<ResultsTab> {
  bool onlyFlagged = false;
  String sortKey = 'score';
  int sortDir = -1;

  Color _classColor(String c) {
    switch (c) {
      case 'bad':
        return AppPalette.bad;
      case 'warn':
        return AppPalette.warn;
      case 'good':
        return AppPalette.good;
      default:
        return AppPalette.mutedStrong;
    }
  }

  @override
  Widget build(BuildContext context) {
    List<ScanItem> rows = widget.items;
    if (onlyFlagged) {
      rows =
          rows.where((r) => r.vclass == 'bad' || r.vclass == 'warn').toList();
    }
    final _origIndex = <ScanItem, int>{};
    for (var i = 0; i < widget.items.length; i++) {
      _origIndex[widget.items[i]] = i;
    }
    rows.sort((a, b) {
      int cmp = 0;
      switch (sortKey) {
        case 'name':
          cmp = a.name.compareTo(b.name);
          break;
        case 'size':
          cmp = a.size.compareTo(b.size);
          break;
        case 'malicious':
          cmp = (a.vt?.malicious ?? 0).compareTo(b.vt?.malicious ?? 0);
          break;
        case 'score':
          cmp = a.score.compareTo(b.score);
          break;
        case 'verdict':
          cmp = a.verdict.compareTo(b.verdict);
          break;
        case 'new':
          cmp = (_origIndex[b] ?? 0).compareTo(_origIndex[a] ?? 0);
          break;
        default:
          cmp = a.score.compareTo(b.score);
      }
      return cmp * sortDir;
    });

    int bad = widget.items.where((r) => r.vclass == 'bad').length;
    int warn = widget.items.where((r) => r.vclass == 'warn').length;
    int unk = widget.items.where((r) => r.vt?.status == 'unknown').length;
    int clean = widget.items.where((r) => r.vclass == 'good').length;

    return ListView(
      padding: EdgeInsets.all(16),
      children: [
        if (widget.apiKey.isEmpty)
          Container(
            margin: EdgeInsets.only(bottom: 12),
            padding: EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppPalette.warn.withOpacity(0.15),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppPalette.warn),
            ),
            child: Row(
              children: [
                Icon(Icons.key_off_rounded, color: AppPalette.warn),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'API Key VirusTotal belum dipasang - semua hasil di bawah hanya hash + heuristik lokal (BELUM DIPERIKSA, bukan clean). Pasang API Key di Tab Account, lalu scan ulang.',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppPalette.warn,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        Card(
          color: Theme.of(context).colorScheme.surface,
          child: Padding(
            padding: EdgeInsets.all(14),
            child: Column(
              children: [
                Wrap(
                  alignment: WrapAlignment.spaceAround,
                  spacing: 12,
                  runSpacing: 8,
                  children: [
                    _stat(
                      'Files',
                      '${widget.items.length}',
                      Theme.of(context).colorScheme.onSurface,
                    ),
                    _stat('Malicious', '$bad', AppPalette.bad),
                    _stat('Suspicious', '$warn', AppPalette.warn),
                    _stat(
                      'Unknown',
                      '$unk',
                      Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                    _stat('Clean', '$clean', AppPalette.good),
                  ],
                ),
                SizedBox(height: 10),
                Row(
                  children: [
                    Row(
                      children: [
                        Transform.scale(
                          scale: 0.9,
                          child: Checkbox(
                            value: onlyFlagged,
                            onChanged:
                                (v) => setState(() => onlyFlagged = v ?? false),
                            materialTapTargetSize:
                                MaterialTapTargetSize.shrinkWrap,
                          ),
                        ),
                        Text('Flagged only', style: TextStyle(fontSize: 12)),
                      ],
                    ),
                    Spacer(),
                    if (widget.items.isNotEmpty && widget.onClear != null)
                      TextButton.icon(
                        onPressed: () async {
                          final ok = await showDialog<bool>(
                            context: context,
                            builder:
                                (_) => AlertDialog(
                                  title: Text('Hapus semua hasil?'),
                                  content: Text(
                                    'Ini akan menghapus session scan lokal.',
                                  ),
                                  actions: [
                                    TextButton(
                                      onPressed:
                                          () => Navigator.pop(context, false),
                                      child: Text('Batal'),
                                    ),
                                    TextButton(
                                      onPressed:
                                          () => Navigator.pop(context, true),
                                      child: Text('Hapus'),
                                    ),
                                  ],
                                ),
                          );
                          if (ok == true) widget.onClear!.call();
                        },
                        icon: Icon(Icons.delete_sweep, size: 16),
                        label: Text('Clear', style: TextStyle(fontSize: 11)),
                        style: TextButton.styleFrom(
                          padding: EdgeInsets.symmetric(horizontal: 8),
                          minimumSize: Size(0, 36),
                        ),
                      ),
                  ],
                ),
                SizedBox(height: 4),
                Row(
                  children: [
                    Spacer(),
                    DropdownButton<String>(
                      value: sortKey,
                      isDense: true,
                      style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(context).colorScheme.onSurface,
                      ),
                      underline: Container(
                        height: 1,
                        color: Theme.of(context).colorScheme.outline,
                      ),
                      items: const [
                        DropdownMenuItem(
                          value: 'score',
                          child: Text(
                            'Sort: Skor',
                            style: TextStyle(fontSize: 12),
                          ),
                        ),
                        DropdownMenuItem(
                          value: 'name',
                          child: Text(
                            'Sort: Nama',
                            style: TextStyle(fontSize: 12),
                          ),
                        ),
                        DropdownMenuItem(
                          value: 'size',
                          child: Text(
                            'Sort: Ukuran',
                            style: TextStyle(fontSize: 12),
                          ),
                        ),
                        DropdownMenuItem(
                          value: 'malicious',
                          child: Text(
                            'Sort: Deteksi VT',
                            style: TextStyle(fontSize: 12),
                          ),
                        ),
                        DropdownMenuItem(
                          value: 'verdict',
                          child: Text(
                            'Sort: Keputusan',
                            style: TextStyle(fontSize: 12),
                          ),
                        ),
                        DropdownMenuItem(
                          value: 'new',
                          child: Text(
                            'Sort: Terbaru',
                            style: TextStyle(fontSize: 12),
                          ),
                        ),
                      ],
                      onChanged: (v) => setState(() => sortKey = v ?? 'score'),
                    ),
                    SizedBox(width: 4),
                    IconButton(
                      onPressed: () => setState(() => sortDir = -sortDir),
                      icon: Icon(
                        sortDir == -1
                            ? Icons.arrow_downward
                            : Icons.arrow_upward,
                        size: 16,
                      ),
                      padding: EdgeInsets.zero,
                      constraints: BoxConstraints(minWidth: 32, minHeight: 32),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        SizedBox(height: 10),
        if (rows.isEmpty)
          Card(
            color: Theme.of(context).colorScheme.surface,
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Center(
                child: Text(
                  'Belum ada hasil. Scan file di tab Scan.',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          )
        else
          ...rows.map(
            (r) => Card(
              color: Theme.of(context).colorScheme.surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(color: Theme.of(context).colorScheme.outline),
              ),
              margin: EdgeInsets.only(bottom: 10),
              child: InkWell(
                onTap:
                    () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => DetailScanScreen(item: r),
                      ),
                    ),
                borderRadius: BorderRadius.circular(12),
                child: Padding(
                  padding: EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              r.name,
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          Container(
                            padding: EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: _classColor(r.vclass).withOpacity(0.15),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              r.verdict,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: _classColor(r.vclass),
                              ),
                            ),
                          ),
                        ],
                      ),
                      SizedBox(height: 4),
                      Row(
                        children: [
                          Text(
                            '${humanBytes(r.size)} • ${r.type.substring(0, min(24, r.type.length))}',
                            style: TextStyle(
                              fontSize: 11,
                              color:
                                  Theme.of(
                                    context,
                                  ).colorScheme.onSurfaceVariant,
                            ),
                          ),
                          Spacer(),
                          if (r.vt != null)
                            Container(
                              padding: EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color:
                                    Theme.of(
                                      context,
                                    ).colorScheme.surfaceVariant,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                r.vt!.status == 'found'
                                    ? '${r.vt!.malicious}/${r.vt!.enginesTotal}'
                                    : r.vt!.status,
                                style: TextStyle(
                                  fontSize: 10,
                                  fontFamily: 'monospace',
                                ),
                              ),
                            ),
                        ],
                      ),
                      if (r.vt?.threat != null) ...[
                        SizedBox(height: 6),
                        Container(
                          padding: EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: Theme.of(context).colorScheme.background,
                            borderRadius: BorderRadius.circular(8),
                            border: Border(
                              left: BorderSide(
                                color: _classColor(r.vclass),
                                width: 4,
                              ),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                r.vt!.threat!.primary.name,
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12,
                                  color: _classColor(r.vclass),
                                ),
                              ),
                              Text(
                                r.vt!.threat!.primary.what,
                                style: TextStyle(
                                  fontSize: 11,
                                  color:
                                      Theme.of(
                                        context,
                                      ).colorScheme.onSurfaceVariant,
                                ),
                              ),
                              SizedBox(height: 4),
                              Text(
                                'Action: ${r.vt!.threat!.primary.advice}',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      if (r.reasons.isNotEmpty) ...[
                        SizedBox(height: 6),
                        Text(
                          r.reasons.take(3).join(' • '),
                          style: TextStyle(
                            fontSize: 10,
                            color:
                                Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                      SizedBox(height: 4),
                      Text(
                        'SHA256: ${r.sha256.isEmpty ? '-' : '${r.sha256.substring(0, 16)}...'}',
                        style: TextStyle(
                          fontSize: 10,
                          fontFamily: 'monospace',
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _stat(String label, String value, Color color) {
    return SizedBox(
      width: 62,
      child: Column(
        children: [
          Text(
            value,
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 18,
              color: color,
            ),
          ),
          SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(
              fontSize: 9,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

// DETAIL SCREEN
class DetailScanScreen extends StatelessWidget {
  final ScanItem item;
  DetailScanScreen({super.key, required this.item});

  void _showInfo(BuildContext context) {
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    Widget infoRow(String label, String desc) {
      return Padding(
        padding: EdgeInsets.only(bottom: 7),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: AppPalette.accent,
              ),
            ),
            SizedBox(height: 2),
            Text(
              desc,
              style: TextStyle(fontSize: 11, color: muted, height: 1.3),
            ),
          ],
        ),
      );
    }

    showDialog(
      context: context,
      builder:
          (c) => AlertDialog(
            backgroundColor: Theme.of(context).colorScheme.surface,
            title: Row(
              children: [
                Icon(Icons.info_outline_rounded, color: AppPalette.accent),
                SizedBox(width: 8),
                Expanded(child: Text('Tentang Detail Scan')),
              ],
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Penjelasan setiap bagian halaman Detail Scan:',
                    style: TextStyle(fontSize: 12, color: muted),
                  ),
                  SizedBox(height: 10),
                  infoRow(
                    'Verdict',
                    'Kesimpulan akhir: LIKELY CLEAN (aman), UNRATED (belum dinilai), SUSPICIOUS (mencurigakan), MALICIOUS (berbahaya), atau BELUM DIPERIKSA (API key belum dipasang).',
                  ),
                  infoRow(
                    'Skor',
                    'Angka risiko gabungan (fusi hasil VirusTotal + heuristik lokal). Makin tinggi = makin berbahaya.',
                  ),
                  infoRow(
                    'Status',
                    'found = file dikenal VirusTotal; unknown = belum pernah dilaporkan; no_key / quota / error = pemeriksaan tidak bisa dilakukan.',
                  ),
                  infoRow(
                    'Detections (X/Y)',
                    'X = jumlah engine antivirus yang menandai file, Y = total engine yang memeriksa. Contoh: 65/73 = sangat berbahaya.',
                  ),
                  infoRow(
                    'Entropy',
                    'Tingkat keacakan isi file (skala 0-8). Nilai tinggi pada file EXE menandakan packed/terenkripsi - sering dipakai malware.',
                  ),
                  infoRow(
                    'SHA256',
                    'Sidik jari unik file, dihitung sepenuhnya lokal. Hanya hash ini yang dikirim ke VirusTotal.',
                  ),
                  infoRow(
                    'Engine Detections',
                    'Daftar antivirus yang menandai file beserta nama ancaman yang dilaporkan (10 teratas).',
                  ),
                  infoRow(
                    'Buka di VirusTotal',
                    'Membuka laporan lengkap file ini di website VirusTotal.',
                  ),
                  SizedBox(height: 8),
                  Text(
                    'Privasi: isi file tidak pernah di-upload - hanya hash-nya yang diperiksa.',
                    style: TextStyle(
                      fontSize: 11,
                      color: AppPalette.good,
                      fontWeight: FontWeight.bold,
                    ),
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

  Color _classColor(String c) {
    switch (c) {
      case 'bad':
        return AppPalette.bad;
      case 'warn':
        return AppPalette.warn;
      case 'good':
        return AppPalette.good;
      default:
        return AppPalette.mutedStrong;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.background,
      appBar: AppBar(
        title: Text(
          'Detail Scan',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        backgroundColor: Theme.of(context).colorScheme.surface,
        actions: [
          IconButton(
            icon: Icon(Icons.info_outline_rounded),
            tooltip: 'Info',
            onPressed: () => _showInfo(context),
          ),
        ],
      ),
      body: ListView(
        padding: EdgeInsets.all(16),
        children: [
          Container(
            padding: EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Theme.of(context).colorScheme.outline),
            ),
            child: Column(
              children: [
                Icon(
                  item.type.startsWith('PE')
                      ? Icons.memory_rounded
                      : item.type.startsWith('ZIP')
                      ? Icons.folder_zip_rounded
                      : Icons.description_rounded,
                  size: 64,
                  color: _classColor(item.vclass),
                ),
                SizedBox(height: 12),
                Container(
                  padding: EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: _classColor(item.vclass).withOpacity(0.15),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: _classColor(item.vclass).withOpacity(0.4),
                    ),
                  ),
                  child: Text(
                    item.verdict,
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: _classColor(item.vclass),
                    ),
                  ),
                ),
                SizedBox(height: 10),
                Text(
                  item.name,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
                SizedBox(height: 6),
                Text(
                  '${humanBytes(item.size)} • ${item.type}',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    fontSize: 12,
                  ),
                ),
                SizedBox(height: 6),
                SelectableText(
                  item.sha256,
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 11,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          SizedBox(height: 12),
          Container(
            padding: EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Theme.of(context).colorScheme.outline),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Informasi File',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                SizedBox(height: 10),
                _row(context, 'Path', item.file.path),
                _divider(context),
                _row(
                  context,
                  'Size',
                  '${item.size} bytes (${humanBytes(item.size)})',
                ),
                _divider(context),
                _row(context, 'Type', item.type),
                _divider(context),
                _row(context, 'Entropy', '${item.entropy} / 8.0'),
                _divider(context),
                _row(context, 'SHA256', item.sha256),
              ],
            ),
          ),
          SizedBox(height: 12),
          if (item.notes.isNotEmpty)
            Container(
              padding: EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: Theme.of(context).colorScheme.outline,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Heuristik Lokal',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  SizedBox(height: 8),
                  ...item.notes.map(
                    (n) => Padding(
                      padding: EdgeInsets.only(bottom: 6),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.warning_amber_rounded,
                            size: 14,
                            color: AppPalette.warn,
                          ),
                          SizedBox(width: 6),
                          Expanded(
                            child: Text(n, style: TextStyle(fontSize: 12)),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          SizedBox(height: 12),
          if (item.vt != null)
            Container(
              padding: EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: Theme.of(context).colorScheme.outline,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'VirusTotal',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  SizedBox(height: 8),
                  _row(context, 'Status', item.vt!.status),
                  _divider(context),
                  _row(
                    context,
                    'Detections',
                    '${item.vt!.malicious}/${item.vt!.enginesTotal}',
                  ),
                  _divider(context),
                  _row(context, 'Detail', item.vt!.detail),
                  if (item.vt!.permalink.isNotEmpty) ...[
                    _divider(context),
                    InkWell(
                      onTap: () {
                        launchUrl(
                          Uri.parse(item.vt!.permalink),
                          mode: LaunchMode.externalApplication,
                        );
                      },
                      child: Text(
                        item.vt!.permalink,
                        style: TextStyle(
                          fontSize: 11,
                          color: AppPalette.accent,
                          decoration: TextDecoration.underline,
                        ),
                      ),
                    ),
                    SizedBox(height: 8),
                    ElevatedButton.icon(
                      onPressed: () {
                        launchUrl(
                          Uri.parse(item.vt!.permalink),
                          mode: LaunchMode.externalApplication,
                        );
                      },
                      icon: Icon(
                        Icons.open_in_new_rounded,
                        color: Colors.white,
                        size: 18,
                      ),
                      label: Text(
                        'Buka di VirusTotal',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppPalette.accent,
                        foregroundColor: Colors.white,
                        padding: EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 8,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                    ),
                  ],
                  if (item.vt!.detections.isNotEmpty) ...[
                    SizedBox(height: 10),
                    Text(
                      'Engine Detections:',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                    ),
                    SizedBox(height: 6),
                    ...item.vt!.detections
                        .take(10)
                        .map(
                          (d) => Padding(
                            padding: EdgeInsets.only(bottom: 4),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    d['engine'] ?? '',
                                    style: TextStyle(fontSize: 11),
                                  ),
                                ),
                                Container(
                                  padding: EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.red.withOpacity(0.15),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    d['result'] ?? '',
                                    style: TextStyle(
                                      fontSize: 10,
                                      color: AppPalette.bad,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                  ],
                ],
              ),
            ),
          SizedBox(height: 12),
          if (item.vt?.threat != null)
            Container(
              padding: EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceVariant,
                borderRadius: BorderRadius.circular(12),
                border: Border(
                  left: BorderSide(color: _classColor(item.vclass), width: 4),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'WHAT THIS IS: ${item.vt!.threat!.primary.name}',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: _classColor(item.vclass),
                    ),
                  ),
                  SizedBox(height: 6),
                  Text(
                    item.vt!.threat!.primary.what,
                    style: TextStyle(fontSize: 13),
                  ),
                  SizedBox(height: 10),
                  Container(
                    padding: EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.surface,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'What to do:',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: _classColor(item.vclass),
                          ),
                        ),
                        SizedBox(height: 4),
                        Text(
                          item.vt!.threat!.primary.advice,
                          style: TextStyle(fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                  if (item.vt!.threat!.family.isNotEmpty) ...[
                    SizedBox(height: 8),
                    Text(
                      'Family: ${item.vt!.threat!.family}',
                      style: TextStyle(
                        fontSize: 11,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          SizedBox(height: 12),
          Container(
            padding: EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Reasons / Fusion',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                SizedBox(height: 8),
                ...item.reasons.map(
                  (r) => Padding(
                    padding: EdgeInsets.only(bottom: 6),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          margin: EdgeInsets.only(top: 5),
                          width: 6,
                          height: 6,
                          decoration: BoxDecoration(
                            color: _classColor(item.vclass),
                            shape: BoxShape.circle,
                          ),
                        ),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(r, style: TextStyle(fontSize: 12)),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          SizedBox(height: 80),
        ],
      ),
    );
  }

  Widget _row(BuildContext context, String label, String value) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 70,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        SizedBox(width: 8),
        Expanded(
          child: SelectableText(
            value,
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }

  Widget _divider(BuildContext context) =>
      Divider(height: 16, color: Theme.of(context).colorScheme.outline);
}

// ================= STORAGE BROWSER (in-app file manager) =================
class StorageBrowserScreen extends StatefulWidget {
  final List<ScanItem> existingItems;
  StorageBrowserScreen({super.key, required this.existingItems});

  @override
  State<StorageBrowserScreen> createState() => _StorageBrowserScreenState();
}

class _StorageBrowserScreenState extends State<StorageBrowserScreen> {
  String currentPath = '/storage/emulated/0';
  List<FileSystemEntity> entities = [];
  bool isLoading = true;
  bool permissionGranted = false;
  Set<String> selectedPaths = {};
  Map<String, ScanItem> scannedMap = {};
  Map<String, Color> folderColorCache = {};
  Map<String, int> folderCountCache = {};
  String? errorMsg;
  String permissionStatusText = 'Checking...';

  final List<Map<String, String>> shortcuts = [
    {'name': 'Internal', 'path': '/storage/emulated/0'},
    {'name': 'Download', 'path': '/storage/emulated/0/Download'},
    {'name': 'Documents', 'path': '/storage/emulated/0/Documents'},
    {'name': 'DCIM', 'path': '/storage/emulated/0/DCIM'},
    {'name': 'Pictures', 'path': '/storage/emulated/0/Pictures'},
    {'name': 'Music', 'path': '/storage/emulated/0/Music'},
    {'name': 'Movies', 'path': '/storage/emulated/0/Movies'},
  ];

  @override
  void initState() {
    super.initState();
    for (var it in widget.existingItems) {
      scannedMap[it.file.path] = it;
      if (it.rel.contains('/')) scannedMap[it.rel] = it;
    }
    _checkAndLoad();
  }

  Future<void> _checkAndLoad() async {
    setState(() {
      isLoading = true;
      errorMsg = null;
      permissionStatusText = 'Memeriksa izin...';
    });
    bool granted = await _requestPermission(showRequest: false);
    setState(() {
      permissionGranted = granted;
      permissionStatusText = granted ? 'Granted' : 'Need permission';
    });
    if (granted) {
      await _loadDir();
    } else {
      setState(() {
        isLoading = false;
      });
    }
  }

  Future<bool> _requestPermission({bool showRequest = true}) async {
    try {
      // Check manage external storage first (for All files access - like ZArchiver)
      var manageStatus = await Permission.manageExternalStorage.status;
      if (manageStatus.isGranted) {
        permissionStatusText = 'All files access granted';
        return true;
      }
      // Check storage (for Android <13)
      var storageStatus = await Permission.storage.status;
      if (storageStatus.isGranted) {
        permissionStatusText = 'Storage granted';
        return true;
      }
      // Check media permissions (Android 13+)
      var photos = await Permission.photos.status;
      var videos = await Permission.videos.status;
      var audio = await Permission.audio.status;
      if (photos.isGranted || videos.isGranted || audio.isGranted) {
        permissionStatusText = 'Media granted (partial)';
        return true; // partial, but allow browsing some folders
      }

      if (!showRequest) return false;

      // Try to request manage external storage (will open settings)
      if (manageStatus.isDenied || manageStatus.isRestricted) {
        var res = await Permission.manageExternalStorage.request();
        if (res.isGranted) return true;
      }
      // Request storage
      if (storageStatus.isDenied) {
        var res = await Permission.storage.request();
        if (res.isGranted) return true;
      }
      // Request media
      await Permission.photos.request();
      await Permission.videos.request();
      await Permission.audio.request();

      // Re-check after requests
      manageStatus = await Permission.manageExternalStorage.status;
      if (manageStatus.isGranted) return true;
      storageStatus = await Permission.storage.status;
      if (storageStatus.isGranted) return true;
      photos = await Permission.photos.status;
      if (photos.isGranted) return true;

      return false;
    } catch (e) {
      // fallback: try to list dir, if success assume granted
      try {
        final testDir = Directory('/storage/emulated/0');
        await testDir.list().take(1).toList();
        return true;
      } catch (_) {
        return false;
      }
    }
  }

  Future<void> _loadDir() async {
    setState(() {
      isLoading = true;
      errorMsg = null;
      entities = [];
      folderColorCache.clear();
      folderCountCache.clear();
    });
    try {
      final dir = Directory(currentPath);
      if (!await dir.exists()) {
        setState(() {
          errorMsg = 'Folder tidak ada: $currentPath';
          isLoading = false;
        });
        return;
      }
      List<FileSystemEntity> list = [];
      try {
        list = await dir.list(followLinks: false).toList();
      } catch (e) {
        // If listing fails due to permission, try to request again
        if (e.toString().contains('Permission denied') ||
            e.toString().contains('Operation not permitted')) {
          setState(() {
            errorMsg = 'Akses ditolak: $e\nCoba beri izin All files access';
            isLoading = false;
            permissionGranted = false;
          });
          return;
        }
        rethrow;
      }
      list.sort((a, b) {
        bool aIsDir = a is Directory;
        bool bIsDir = b is Directory;
        if (aIsDir != bIsDir) return aIsDir ? -1 : 1;
        return p
            .basename(a.path)
            .toLowerCase()
            .compareTo(p.basename(b.path).toLowerCase());
      });
      setState(() {
        entities = list;
        isLoading = false;
      });
      // preload counts and colors
      for (var e in list) {
        if (e is Directory) {
          _getFolderItemCount(e.path).then((cnt) {
            if (mounted) setState(() => folderCountCache[e.path] = cnt);
          });
          _computeFolderColor(e.path).then((c) {
            if (mounted) setState(() => folderColorCache[e.path] = c);
          });
        }
      }
    } catch (e) {
      setState(() {
        errorMsg = 'Gagal akses: $e';
        isLoading = false;
      });
    }
  }

  Future<int> _getFolderItemCount(String folderPath) async {
    try {
      final dir = Directory(folderPath);
      final list = await dir.list(followLinks: false).toList();
      return list.length;
    } catch (_) {
      return 0;
    }
  }

  Color _getFileColor(String filePath) {
    final item = scannedMap[filePath];
    if (item == null) return AppPalette.mutedStrong;
    switch (item.vclass) {
      case 'good':
        return AppPalette.good;
      case 'bad':
        return AppPalette.bad;
      case 'warn':
        return AppPalette.bad;
      default:
        return Theme.of(context).colorScheme.primary;
    }
  }

  Future<Color> _computeFolderColor(String folderPath) async {
    if (folderColorCache.containsKey(folderPath))
      return folderColorCache[folderPath]!;
    try {
      final dir = Directory(folderPath);
      final all = await dir.list(recursive: true, followLinks: false).toList();
      final files = all.whereType<File>().toList();
      if (files.isEmpty) return AppPalette.mutedStrong;
      int scanned = 0;
      bool hasBad = false;
      bool hasUnknown = false;
      for (var f in files) {
        final it = scannedMap[f.path];
        if (it != null) {
          scanned++;
          if (it.vclass == 'bad' || it.vclass == 'warn')
            hasBad = true;
          else if (it.vclass != 'good')
            hasUnknown = true;
        }
      }
      if (hasBad) return AppPalette.bad;
      if (hasUnknown) return Theme.of(context).colorScheme.primary;
      if (scanned == 0) return AppPalette.mutedStrong;
      if (scanned < files.length) return AppPalette.warn;
      return AppPalette.good;
    } catch (_) {
      return AppPalette.mutedStrong;
    }
  }

  void _toggleSelect(String path) {
    setState(() {
      if (selectedPaths.contains(path))
        selectedPaths.remove(path);
      else
        selectedPaths.add(path);
    });
  }

  void _enterFolder(String path) {
    setState(() {
      currentPath = path;
    });
    _loadDir();
  }

  void _goUp() {
    final parent = p.dirname(currentPath);
    if (parent == currentPath) return;
    if (currentPath == '/storage/emulated/0') return;
    setState(() => currentPath = parent);
    _loadDir();
  }

  Future<List<File>> _expandSelectionToFiles() async {
    List<File> result = [];
    for (var path in selectedPaths) {
      final type = FileSystemEntity.typeSync(path);
      if (type == FileSystemEntityType.file) {
        result.add(File(path));
      } else if (type == FileSystemEntityType.directory) {
        try {
          final dir = Directory(path);
          final all =
              await dir.list(recursive: true, followLinks: false).toList();
          for (var e in all) {
            if (e is File) {
              try {
                final sz = await e.length();
                if (sz <= 2 * 1024 * 1024 * 1024) result.add(e);
              } catch (_) {}
            }
          }
        } catch (_) {}
      }
    }
    return result;
  }

  String _formatDate(DateTime dt) {
    return "${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year.toString().substring(2)}";
  }

  @override
  Widget build(BuildContext context) {
    final isSelectionMode = selectedPaths.isNotEmpty;
    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.surfaceVariant,
      appBar: AppBar(
        backgroundColor: Theme.of(context).colorScheme.surfaceVariant,
        leading: IconButton(
          icon: Icon(
            Icons.arrow_back_rounded,
            color: Theme.of(context).colorScheme.onSurface,
          ),
          onPressed:
              () =>
                  currentPath == '/storage/emulated/0'
                      ? Navigator.pop(context)
                      : _goUp(),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Storage Browser',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
            Text(
              currentPath.replaceAll('/storage/emulated/0', 'Internal'),
              style: TextStyle(
                fontSize: 11,
                color: Theme.of(context).colorScheme.onSurface,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
        actions: [
          if (isSelectionMode)
            IconButton(
              icon: Icon(
                Icons.clear_all_rounded,
                color: Theme.of(context).colorScheme.onSurface,
              ),
              onPressed: () => setState(() => selectedPaths.clear()),
            ),
          IconButton(
            icon: Icon(
              Icons.home_rounded,
              color: Theme.of(context).colorScheme.onSurface,
            ),
            onPressed: () {
              setState(() => currentPath = '/storage/emulated/0');
              _loadDir();
            },
          ),
          IconButton(
            icon: Icon(
              Icons.refresh_rounded,
              color: Theme.of(context).colorScheme.onSurface,
            ),
            onPressed: _loadDir,
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            height: 50,
            color: Theme.of(context).colorScheme.surfaceVariant,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: EdgeInsets.symmetric(horizontal: 8, vertical: 8),
              itemCount: shortcuts.length,
              separatorBuilder: (_, __) => SizedBox(width: 8),
              itemBuilder: (c, i) {
                final sc = shortcuts[i];
                final isActive = currentPath == sc['path'];
                return FilterChip(
                  label: Text(
                    sc['name']!,
                    style: TextStyle(
                      fontSize: 12,
                      color:
                          isActive
                              ? Theme.of(context).colorScheme.onSurface
                              : Theme.of(context).colorScheme.onSurface,
                      fontWeight:
                          isActive ? FontWeight.bold : FontWeight.normal,
                    ),
                  ),
                  selected: isActive,
                  onSelected: (_) {
                    setState(() => currentPath = sc['path']!);
                    _loadDir();
                  },
                  backgroundColor: Theme.of(context).colorScheme.surfaceVariant,
                  selectedColor: AppPalette.accent,
                  checkmarkColor: Theme.of(context).colorScheme.onSurface,
                );
              },
            ),
          ),
          Container(
            padding: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            color: Theme.of(context).colorScheme.surfaceVariant,
            child: Row(
              children: [
                _legendDot(
                  context,
                  Theme.of(context).colorScheme.onSurfaceVariant,
                  'Belum',
                ),
                SizedBox(width: 10),
                _legendDot(context, AppPalette.good, 'Aman'),
                SizedBox(width: 10),
                _legendDot(
                  context,
                  Theme.of(context).colorScheme.primary,
                  'Unknown',
                ),
                SizedBox(width: 10),
                _legendDot(context, AppPalette.bad, 'Bahaya'),
                SizedBox(width: 10),
                _legendDot(context, AppPalette.warn, 'Sebagian'),
              ],
            ),
          ),
          if (!permissionGranted)
            Expanded(
              child: Center(
                child: SingleChildScrollView(
                  padding: EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.folder_off_rounded,
                        size: 72,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                      SizedBox(height: 16),
                      Text(
                        'Izin penyimpanan diperlukan',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 18,
                          color: Theme.of(context).colorScheme.onSurface,
                        ),
                      ),
                      SizedBox(height: 12),
                      Text(
                        'VTScan butuh akses file untuk menampilkan penyimpanan HP seperti ZArchiver. File tetap di-hash lokal, tidak di-upload.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onSurface,
                          fontSize: 13,
                        ),
                      ),
                      SizedBox(height: 8),
                      Container(
                        padding: EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.surfaceVariant,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Langkah untuk Android 11+:',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 12,
                                color: Theme.of(context).colorScheme.onSurface,
                              ),
                            ),
                            SizedBox(height: 6),
                            Text(
                              '1. Klik Beri Izin Semua File\n2. Di Settings, aktifkan "Allow all files access" untuk VTScan Mobile\n3. Kembali ke app, klik Refresh',
                              style: TextStyle(
                                fontSize: 11,
                                color: Theme.of(context).colorScheme.onSurface,
                              ),
                            ),
                            SizedBox(height: 8),
                            Text(
                              'Status: $permissionStatusText',
                              style: TextStyle(
                                fontSize: 10,
                                color: AppPalette.warn,
                                fontFamily: 'monospace',
                              ),
                            ),
                          ],
                        ),
                      ),
                      SizedBox(height: 16),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          onPressed: () async {
                            bool granted = await _requestPermission(
                              showRequest: true,
                            );
                            setState(() => permissionGranted = granted);
                            if (granted)
                              _loadDir();
                            else {
                              // open settings
                              await openAppSettings();
                            }
                          },
                          icon: Icon(
                            Icons.lock_open_rounded,
                            color: Theme.of(context).colorScheme.onSurface,
                          ),
                          label: Text(
                            'Beri Izin Semua File',
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.onSurface,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppPalette.accent,
                            padding: EdgeInsets.symmetric(vertical: 14),
                          ),
                        ),
                      ),
                      SizedBox(height: 10),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            await openAppSettings();
                            // after returning, re-check
                            await Future.delayed(Duration(seconds: 1));
                            _checkAndLoad();
                          },
                          icon: Icon(Icons.settings_rounded),
                          label: Text('Buka Settings Manual'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor:
                                Theme.of(context).colorScheme.onSurface,
                          ),
                        ),
                      ),
                      SizedBox(height: 10),
                      TextButton(
                        onPressed: _checkAndLoad,
                        child: Text('Refresh / Coba Lagi'),
                      ),
                      if (errorMsg != null)
                        Padding(
                          padding: EdgeInsets.only(top: 12),
                          child: Text(
                            errorMsg!,
                            style: TextStyle(
                              color: Colors.redAccent,
                              fontSize: 11,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            )
          else if (isLoading)
            Expanded(
              child: Center(
                child: CircularProgressIndicator(color: AppPalette.accent),
              ),
            )
          else if (errorMsg != null)
            Expanded(
              child: Center(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.error_outline,
                        color: Colors.redAccent,
                        size: 48,
                      ),
                      SizedBox(height: 12),
                      Text(
                        errorMsg!,
                        style: TextStyle(color: Colors.redAccent),
                        textAlign: TextAlign.center,
                      ),
                      SizedBox(height: 16),
                      ElevatedButton(onPressed: _loadDir, child: Text('Retry')),
                      SizedBox(height: 8),
                      OutlinedButton(
                        onPressed: _checkAndLoad,
                        child: Text('Cek Izin Lagi'),
                      ),
                    ],
                  ),
                ),
              ),
            )
          else if (entities.isEmpty)
            Expanded(
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.folder_open_rounded,
                      size: 64,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                    SizedBox(height: 12),
                    Text(
                      'Kosong: $currentPath',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurface,
                      ),
                    ),
                    SizedBox(height: 8),
                    Text(
                      'Tidak ada file atau tidak bisa diakses',
                      style: TextStyle(
                        color: Theme.of(
                          context,
                        ).colorScheme.onSurface.withValues(alpha: 0.38),
                        fontSize: 12,
                      ),
                    ),
                    SizedBox(height: 16),
                    ElevatedButton(onPressed: _goUp, child: Text('Naik')),
                  ],
                ),
              ),
            )
          else
            Expanded(
              child: ListView.separated(
                itemCount: entities.length + 1,
                separatorBuilder:
                    (_, __) => Divider(
                      height: 1,
                      color: Theme.of(context).colorScheme.surfaceVariant,
                    ),
                itemBuilder: (c, idx) {
                  if (idx == 0) {
                    if (currentPath == '/storage/emulated/0')
                      return SizedBox.shrink();
                    return ListTile(
                      tileColor: Theme.of(context).colorScheme.surfaceVariant,
                      leading: Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: Theme.of(
                            context,
                          ).colorScheme.primary.withOpacity(0.2),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Icon(
                          Icons.arrow_upward_rounded,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      ),
                      title: Text(
                        '.. (Naik ke parent)',
                        style: TextStyle(
                          fontSize: 14,
                          color: Theme.of(context).colorScheme.onSurface,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      subtitle: Text(
                        p
                            .dirname(currentPath)
                            .replaceAll('/storage/emulated/0', 'Internal'),
                        style: TextStyle(
                          fontSize: 11,
                          color: Theme.of(
                            context,
                          ).colorScheme.onSurface.withValues(alpha: 0.54),
                        ),
                      ),
                      onTap: _goUp,
                    );
                  }
                  final ent = entities[idx - 1];
                  final isDir = ent is Directory;
                  final name = p.basename(ent.path);
                  final isSelected = selectedPaths.contains(ent.path);
                  if (isDir) {
                    final col =
                        folderColorCache[ent.path] ??
                        Theme.of(context).colorScheme.primary;
                    final cnt = folderCountCache[ent.path];
                    return ListTile(
                      tileColor:
                          isSelected
                              ? Theme.of(context).colorScheme.surfaceVariant
                              : Theme.of(context).colorScheme.surfaceVariant,
                      leading: Stack(
                        children: [
                          Container(
                            width: 48,
                            height: 48,
                            decoration: BoxDecoration(
                              color: col.withOpacity(0.15),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Icon(
                              Icons.folder_rounded,
                              color:
                                  col == Theme.of(context).colorScheme.primary
                                      ? Theme.of(context).colorScheme.primary
                                      : col,
                              size: 32,
                            ),
                          ),
                          if (isSelected)
                            Positioned(
                              right: 0,
                              bottom: 0,
                              child: Container(
                                padding: EdgeInsets.all(2),
                                decoration: BoxDecoration(
                                  color: AppPalette.accent,
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(
                                  Icons.check,
                                  size: 12,
                                  color:
                                      Theme.of(context).colorScheme.onSurface,
                                ),
                              ),
                            ),
                        ],
                      ),
                      title: Text(
                        name,
                        style: TextStyle(
                          fontSize: 14,
                          color: Theme.of(context).colorScheme.onSurface,
                          fontWeight:
                              isSelected ? FontWeight.bold : FontWeight.normal,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: FutureBuilder<int>(
                        future: _getFolderItemCount(ent.path),
                        builder: (c, snap) {
                          final count = snap.data;
                          String label;
                          if (count == null)
                            label = '...';
                          else if (count == 0)
                            label = 'Kosong';
                          else
                            label = '$count item';
                          // add color status
                          String statusLabel = '';
                          if (col == AppPalette.bad)
                            statusLabel = ' • Ada bahaya';
                          else if (col == Theme.of(context).colorScheme.primary)
                            statusLabel = ' • Ada unknown';
                          else if (col == AppPalette.warn)
                            statusLabel = ' • Sebagian scan';
                          else if (col == AppPalette.good)
                            statusLabel = ' • Sudah scan';
                          return Text(
                            '$label$statusLabel',
                            style: TextStyle(
                              fontSize: 11,
                              color:
                                  col == Theme.of(context).colorScheme.primary
                                      ? Theme.of(context).colorScheme.onSurface
                                          .withValues(alpha: 0.54)
                                      : col,
                            ),
                          );
                        },
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (cnt != null)
                            Text(
                              '$cnt',
                              style: TextStyle(
                                fontSize: 11,
                                color: Theme.of(
                                  context,
                                ).colorScheme.onSurface.withValues(alpha: 0.38),
                              ),
                            ),
                          SizedBox(width: 8),
                          Icon(
                            isSelected
                                ? Icons.check_circle
                                : Icons.chevron_right_rounded,
                            color:
                                isSelected
                                    ? AppPalette.accent
                                    : Theme.of(context).colorScheme.onSurface
                                        .withValues(alpha: 0.38),
                            size: 20,
                          ),
                        ],
                      ),
                      onTap: () {
                        if (isSelectionMode) {
                          // FIX #3: tekan folder saat selection = masuk folder, bukan ikut terpilih
                          _enterFolder(ent.path);
                        } else
                          _enterFolder(ent.path);
                      },
                      onLongPress: () => _toggleSelect(ent.path),
                    );
                  } else {
                    final col = _getFileColor(ent.path);
                    File file = ent as File;
                    return ListTile(
                      tileColor:
                          isSelected
                              ? Theme.of(context).colorScheme.surfaceVariant
                              : Theme.of(context).colorScheme.surfaceVariant,
                      leading: Stack(
                        children: [
                          Container(
                            width: 48,
                            height: 48,
                            decoration: BoxDecoration(
                              color: col.withOpacity(0.15),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Icon(
                              _getFileIcon(name),
                              color: col,
                              size: 28,
                            ),
                          ),
                          if (isSelected)
                            Positioned(
                              right: 0,
                              bottom: 0,
                              child: Container(
                                padding: EdgeInsets.all(2),
                                decoration: BoxDecoration(
                                  color: AppPalette.accent,
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(
                                  Icons.check,
                                  size: 12,
                                  color:
                                      Theme.of(context).colorScheme.onSurface,
                                ),
                              ),
                            ),
                        ],
                      ),
                      title: Text(
                        name,
                        style: TextStyle(
                          fontSize: 13,
                          color: Theme.of(context).colorScheme.onSurface,
                          fontWeight:
                              isSelected ? FontWeight.bold : FontWeight.normal,
                        ),
                        overflow: TextOverflow.ellipsis,
                        maxLines: 1,
                      ),
                      subtitle: FutureBuilder<FileStat?>(
                        future: () async {
                          try {
                            return await file.stat();
                          } catch (_) {
                            return null;
                          }
                        }(),
                        builder: (c, snap) {
                          final stat = snap.data;
                          final sz = stat?.size ?? 0;
                          final mod = stat?.modified ?? DateTime.now();
                          final item = scannedMap[ent.path];
                          String status =
                              item == null ? 'Belum scan' : item.verdict;
                          return Text(
                            '${_humanBytes(sz)} • ${_formatDate(mod)} • $status',
                            style: TextStyle(fontSize: 10, color: col),
                            overflow: TextOverflow.ellipsis,
                          );
                        },
                      ),
                      trailing: Container(
                        width: 12,
                        height: 12,
                        decoration: BoxDecoration(
                          color: col,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: Theme.of(
                              context,
                            ).colorScheme.onSurface.withValues(alpha: 0.24),
                          ),
                        ),
                      ),
                      onTap: () => _toggleSelect(ent.path),
                      onLongPress: () => _toggleSelect(ent.path),
                    );
                  }
                },
              ),
            ),
          if (isSelectionMode)
            Container(
              padding: EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceVariant,
                border: Border(
                  top: BorderSide(
                    color: Theme.of(context).colorScheme.surfaceVariant,
                  ),
                ),
              ),
              child: SafeArea(
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${selectedPaths.length} terpilih',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: Theme.of(context).colorScheme.onSurface,
                        ),
                      ),
                    ),
                    ElevatedButton.icon(
                      onPressed: () async {
                        final files = await _expandSelectionToFiles();
                        if (files.isEmpty) {
                          if (context.mounted)
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  'Tidak ada file di pilihan (folder kosong?)',
                                ),
                              ),
                            );
                          return;
                        }
                        if (context.mounted) Navigator.pop(context, files);
                      },
                      icon: Icon(
                        Icons.shield_rounded,
                        size: 18,
                        color: Theme.of(context).colorScheme.onSurface,
                      ),
                      label: Text(
                        'Scan ${selectedPaths.length} item',
                        style: TextStyle(
                          fontSize: 13,
                          color: Theme.of(context).colorScheme.onSurface,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.green.shade700,
                        foregroundColor:
                            Theme.of(context).colorScheme.onSurface,
                        padding: EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 12,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  IconData _getFileIcon(String name) {
    final ext = p.extension(name).toLowerCase();
    if (['.jpg', '.jpeg', '.png', '.gif', '.webp'].contains(ext))
      return Icons.image_rounded;
    if (['.mp4', '.mkv', '.avi', '.mov'].contains(ext))
      return Icons.video_file_rounded;
    if (['.mp3', '.m4a', '.wav', '.ogg'].contains(ext))
      return Icons.audio_file_rounded;
    if (['.zip', '.rar', '.7z', '.tar', '.gz'].contains(ext))
      return Icons.folder_zip_rounded;
    if (['.pdf'].contains(ext)) return Icons.picture_as_pdf_rounded;
    if (['.apk'].contains(ext)) return Icons.android_rounded;
    if (['.doc', '.docx', '.txt'].contains(ext))
      return Icons.description_rounded;
    return Icons.insert_drive_file_rounded;
  }

  Widget _legendDot(BuildContext context, Color c, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: c, shape: BoxShape.circle),
        ),
        SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(
            fontSize: 10,
            color: Theme.of(context).colorScheme.onSurface,
          ),
        ),
      ],
    );
  }

  String _humanBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    if (bytes < 1024 * 1024 * 1024)
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }
}

// ================= END STORAGE BROWSER =================

// ================= DOWNLOAD PROTECTION / GUARD =================
class VtUrlResult {
  final String status; // found, unknown, quota, error
  final int malicious;
  final int suspicious;
  final int harmless;
  final int undetected;
  final int total;
  final String detail;
  final String permalink;
  final String? threatLabel;
  VtUrlResult({
    required this.status,
    this.malicious = 0,
    this.suspicious = 0,
    this.harmless = 0,
    this.undetected = 0,
    this.total = 0,
    this.detail = '',
    this.permalink = '',
    this.threatLabel,
  });
}

// VT URL scan - bisa scan URL sebelum file di-download (hash tidak mungkin tanpa file, tapi URL bisa)
Future<VtUrlResult> vtUrlLookup(
  String url,
  String apiKey,
  QuotaTracker quota,
  RateLimiter rate,
) async {
  if (apiKey.isEmpty)
    return VtUrlResult(
      status: 'no_key',
      detail: 'API Key belum dipasang - pasang di Tab Account',
    );
  if (quota.remaining() <= 0) {
    final snap = quota.snapshot();
    return VtUrlResult(
      status: 'quota',
      detail: 'Quota habis ${snap['day_used']}/${snap['day_limit']}',
    );
  }
  await rate.wait();
  try {
    // Step 1: POST url to /urls
    final postUri = Uri.parse('https://www.virustotal.com/api/v3/urls');
    final postRes = await http
        .post(
          postUri,
          headers: {
            'x-apikey': apiKey,
            'content-type': 'application/x-www-form-urlencoded',
          },
          body: {'url': url},
        )
        .timeout(Duration(seconds: 30));

    if (postRes.statusCode == 401)
      return VtUrlResult(status: 'error', detail: 'API key salah (401)');
    if (postRes.statusCode == 429)
      return VtUrlResult(status: 'quota', detail: 'Rate limit 429');
    if (postRes.statusCode != 200) {
      // coba langsung GET dengan base64 url (jika URL sudah pernah di-scan)
      final urlId = base64Url.encode(utf8.encode(url)).replaceAll('=', '');
      final getUri = Uri.parse('https://www.virustotal.com/api/v3/urls/$urlId');
      final getRes = await http
          .get(getUri, headers: {'x-apikey': apiKey})
          .timeout(Duration(seconds: 30));
      if (getRes.statusCode == 200) {
        final data = jsonDecode(getRes.body) as Map<String, dynamic>;
        final attrs = data['data']['attributes'] as Map<String, dynamic>;
        final stats = attrs['last_analysis_stats'] as Map<String, dynamic>;
        return VtUrlResult(
          status: 'found',
          malicious: stats['malicious'] ?? 0,
          suspicious: stats['suspicious'] ?? 0,
          harmless: stats['harmless'] ?? 0,
          undetected: stats['undetected'] ?? 0,
          total:
              (stats['malicious'] ?? 0) +
              (stats['suspicious'] ?? 0) +
              (stats['harmless'] ?? 0) +
              (stats['undetected'] ?? 0),
          detail: 'URL sudah pernah di-scan',
          permalink: 'https://www.virustotal.com/gui/url/${urlId}/detection',
          threatLabel: attrs['last_analysis_results']?.toString(),
        );
      }
      return VtUrlResult(status: 'error', detail: 'HTTP ${postRes.statusCode}');
    }

    final postData = jsonDecode(postRes.body) as Map<String, dynamic>;
    final analysisId = postData['data']['id'] as String? ?? '';
    // Step 2: GET analysis
    await Future.delayed(Duration(seconds: 3));
    final analysisUri = Uri.parse(
      'https://www.virustotal.com/api/v3/analyses/$analysisId',
    );
    final analysisRes = await http
        .get(analysisUri, headers: {'x-apikey': apiKey})
        .timeout(Duration(seconds: 30));
    if (analysisRes.statusCode != 200)
      return VtUrlResult(
        status: 'error',
        detail: 'Analysis HTTP ${analysisRes.statusCode}',
      );

    final aData = jsonDecode(analysisRes.body) as Map<String, dynamic>;
    final aAttrs = aData['data']['attributes'] as Map<String, dynamic>;
    final stats = aAttrs['stats'] as Map<String, dynamic>;
    await quota.consume(1);
    return VtUrlResult(
      status: 'found',
      malicious: stats['malicious'] ?? 0,
      suspicious: stats['suspicious'] ?? 0,
      harmless: stats['harmless'] ?? 0,
      undetected: stats['undetected'] ?? 0,
      total:
          (stats['malicious'] ?? 0) +
          (stats['suspicious'] ?? 0) +
          (stats['harmless'] ?? 0) +
          (stats['undetected'] ?? 0),
      detail: 'URL scan selesai',
      permalink:
          'https://www.virustotal.com/gui/url/${base64Url.encode(utf8.encode(url)).replaceAll('=', '')}/detection',
    );
  } catch (e) {
    return VtUrlResult(status: 'error', detail: 'network: $e');
  }
}

// Guard Service - pantau SELURUH storage: folder populer (Download, WhatsApp, Telegram, dll)
// cepat (tiap 5 detik) + deep scan recursive bergilir ke semua folder internal + SD card
class DownloadGuardService {
  final List<ScanItem> existingItems;
  final Function(ScanItem) onNewThreat;
  final QuotaTracker quota;
  final RateLimiter rate;
  final VtCacheManager cache;
  final String apiKey;
  Timer? timer;
  Timer? deepTimer; // deep scan seluruh storage
  Set<String> knownFiles = {};
  bool isRunning = false;
  bool _deepBusy = false;
  DateTime startTime = DateTime.now();
  int _scanInProgress = 0;
  int _deepBudget = 4000; // max entitas per siklus deep scan (hemat baterai)
  List<String> deepRoots = []; // internal penuh + SD card
  static const _skipDirFragments = [
    '/Android/data',
    '/Android/obb',
    '/.thumbnails',
    '/.cache',
    '/.recycle',
    '/.RecycleBin',
  ];
  static String _prefsKey = 'guard_known_files_v2';

  // folder yang dipantau (seperti ZArchiver bisa akses) - termasuk scoped storage Android 11+
  static const watchedPaths = [
    '/storage/emulated/0/Download',
    '/storage/emulated/0/Documents',
    '/storage/emulated/0/DCIM',
    '/storage/emulated/0/Pictures',
    // legacy WhatsApp
    '/storage/emulated/0/WhatsApp/Media/WhatsApp Documents',
    '/storage/emulated/0/WhatsApp/Media/WhatsApp Images',
    '/storage/emulated/0/WhatsApp/Media/WhatsApp Video',
    '/storage/emulated/0/WhatsApp/Media/WhatsApp Audio',
    // scoped storage Android 11+ (baru)
    '/storage/emulated/0/Android/media/com.whatsapp/WhatsApp/Media/WhatsApp Documents',
    '/storage/emulated/0/Android/media/com.whatsapp/WhatsApp/Media/WhatsApp Images',
    '/storage/emulated/0/Android/media/com.whatsapp/WhatsApp/Media/WhatsApp Video',
    '/storage/emulated/0/Android/media/com.whatsapp/WhatsApp/Media/WhatsApp Documents/Sent',
    '/storage/emulated/0/Android/media/com.whatsapp.w4b/WhatsApp Business/Media/WhatsApp Business Documents',
    '/storage/emulated/0/Android/media/com.whatsapp.w4b/WhatsApp Business/Media/WhatsApp Business Images',
    // Telegram
    '/storage/emulated/0/Telegram/Telegram Documents',
    '/storage/emulated/0/Telegram/Telegram Images',
    '/storage/emulated/0/Telegram/Telegram Video',
    '/storage/emulated/0/Android/media/org.telegram.messenger/Telegram/Telegram Documents',
    '/storage/emulated/0/Download/Telegram',
  ];

  DownloadGuardService({
    required this.existingItems,
    required this.onNewThreat,
    required this.quota,
    required this.rate,
    required this.cache,
    required this.apiKey,
  });

  Future<void> _loadKnown() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final list = prefs.getStringList(_prefsKey);
      if (list != null) {
        knownFiles.addAll(list);
      }
    } catch (_) {}
  }

  Future<void> _saveKnown() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      // simpan max 20000 path (storage penuh bisa punya banyak file)
      final toSave =
          knownFiles.length > 20000
              ? knownFiles.skip(knownFiles.length - 20000).toList()
              : knownFiles.toList();
      await prefs.setStringList(_prefsKey, toSave);
    } catch (_) {}
  }

  Future<void> start() async {
    if (isRunning) return;
    isRunning = true;
    startTime = DateTime.now();
    await _loadKnown();
    // init known files - recursive, tunggu selesai dulu baru mulai timer
    await _scanKnown();
    await _saveKnown();
    timer?.cancel();
    timer = Timer.periodic(Duration(seconds: 5), (_) => _checkNewFiles());
    // deep scan seluruh storage (internal penuh + SD card), bergilir per siklus
    await _computeDeepRoots();
    deepTimer?.cancel();
    deepTimer = Timer.periodic(Duration(seconds: 15), (_) => _deepScan());
  }

  void stop() {
    isRunning = false;
    timer?.cancel();
    deepTimer?.cancel();
  }

  Future<void> _scanKnown() async {
    for (var path in watchedPaths) {
      try {
        final dir = Directory(path);
        if (!await dir.exists()) continue;
        final list =
            await dir.list(recursive: true, followLinks: false).toList();
        for (var e in list) {
          if (e is File) knownFiles.add(e.path);
        }
      } catch (_) {}
    }
  }

  // root untuk deep scan: internal penuh + SD card (dari path_provider)
  Future<void> _computeDeepRoots() async {
    deepRoots = ['/storage/emulated/0'];
    try {
      final dirs = await getExternalStorageDirectories() ?? <Directory>[];
      for (final d in dirs) {
        var path = d.path; // /storage/XXXX-XXXX/Android/data/<pkg>/files
        final idx = path.indexOf('/Android/');
        if (idx > 0) path = path.substring(0, idx);
        if (!deepRoots.contains(path)) {
          try {
            if (await Directory(path).exists()) deepRoots.add(path);
          } catch (_) {}
        }
      }
    } catch (_) {}
  }

  // Deep scan: jalan recursive ke SELURUH isi storage (dengan pruning folder
  // sistem/cache + budget entitas per siklus supaya tidak berat). File lama
  // hanya ditandai known (tanpa VT); file baru diperiksa seperti scan biasa.
  Future<void> _deepScan() async {
    if (!isRunning || _deepBusy) return;
    _deepBusy = true;
    try {
      int visited = 0;
      List<File> newCandidates = [];
      for (final root in deepRoots) {
        final stack = <Directory>[Directory(root)];
        while (stack.isNotEmpty && visited < _deepBudget) {
          final dir = stack.removeLast();
          List<FileSystemEntity> ents;
          try {
            ents = await dir.list().toList();
          } catch (_) {
            continue;
          }
          for (final e in ents) {
            visited++;
            if (visited >= _deepBudget) break;
            final fp = e.path;
            if (e is Directory) {
              if (_skipDirFragments.any((f) => fp.contains(f))) continue;
              stack.add(e);
              continue;
            }
            if (e is! File) continue;
            if (knownFiles.contains(fp)) continue;
            final low = fp.toLowerCase();
            if (low.endsWith('.crdownload') ||
                low.endsWith('.tmp') ||
                low.endsWith('.part') ||
                low.endsWith('.pending') ||
                low.endsWith('.download'))
              continue;
            if (fp.contains('/.thumbnails/') || fp.contains('/.cache/'))
              continue;
            // tandai known supaya tidak diproses berulang
            knownFiles.add(fp);
            try {
              final sz = await e.length();
              if (sz == 0) continue;
              final st = await e.stat();
              // hanya file baru sejak guard dinyalakan
              if (st.modified.isBefore(
                startTime.subtract(Duration(minutes: 5)),
              )) {
                continue;
              }
              final ageNow = DateTime.now().difference(st.modified).inMinutes;
              if (ageNow > 15) continue;
              // tunggu file stabil (belum selesai ditulis)
              await Future.delayed(Duration(milliseconds: 800));
              final sz2 = await e.length();
              if (sz2 != sz) {
                knownFiles.remove(fp); // masih ditulis, coba lagi next cycle
                continue;
              }
              newCandidates.add(e);
            } catch (_) {
              continue;
            }
          }
        }
      }

      if (newCandidates.isNotEmpty) {
        await _saveKnown();
      }
      if (newCandidates.isEmpty) return;
      // batasi max 2 file per cycle biar tidak banjir notifikasi & hemat quota
      if (newCandidates.length > 2) {
        newCandidates = newCandidates.take(2).toList();
      }
      for (var f in newCandidates) {
        await _autoScanFile(f);
        await Future.delayed(Duration(seconds: 1));
      }
    } finally {
      _deepBusy = false;
    }
  }

  Future<void> _checkNewFiles() async {
    if (!isRunning) return;
    if (_scanInProgress > 0) return; // jangan tumpuk
    if (quota.remaining() <= 0) return; // hemat quota

    List<File> newCandidates = [];

    for (var watchPath in watchedPaths) {
      try {
        final dir = Directory(watchPath);
        if (!await dir.exists()) continue;
        final entities =
            await dir.list(recursive: true, followLinks: false).toList();
        for (var ent in entities) {
          if (ent is File) {
            final fp = ent.path;
            if (knownFiles.contains(fp)) continue;
            if (fp.endsWith('.crdownload') ||
                fp.endsWith('.tmp') ||
                fp.endsWith('.part') ||
                fp.endsWith('.pending') ||
                fp.endsWith('.download'))
              continue;
            if (fp.contains('/.thumbnails/') || fp.contains('/.cache/'))
              continue; // skip cache
            // langsung tandai sebagai known biar tidak di-scan berulang - simpan langsung
            knownFiles.add(fp);

            try {
              final sz = await ent.length();
              if (sz == 0) continue;
              final stat = await ent.stat();
              // HANYA scan file yang baru dibuat setelah guard dinyalakan (max 5 menit ke belakang)
              final ageFromStart = stat.modified.isBefore(
                startTime.subtract(Duration(minutes: 5)),
              );
              if (ageFromStart) {
                continue; // file lama, skip scan tapi tetap di known
              }
              // file harus modified dalam 15 menit terakhir
              final ageNow = DateTime.now().difference(stat.modified).inMinutes;
              if (ageNow > 15) continue;

              // tunggu file stabil
              await Future.delayed(Duration(milliseconds: 800));
              final sz2 = await ent.length();
              if (sz != sz2) {
                knownFiles.remove(fp); // masih ditulis, coba lagi next cycle
                continue;
              }
              newCandidates.add(ent);
            } catch (_) {
              continue;
            }
          }
        }
      } catch (_) {}
    }

    if (newCandidates.isNotEmpty) {
      await _saveKnown();
    }

    // batasi max 2 file per cycle biar tidak banjir notifikasi & hemat quota
    if (newCandidates.isEmpty) return;
    if (newCandidates.length > 2) {
      newCandidates = newCandidates.take(2).toList();
    }

    for (var f in newCandidates) {
      await _autoScanFile(f);
      await Future.delayed(Duration(seconds: 1)); // jeda antar scan
    }
  }

  Future<void> _autoScanFile(File file) async {
    if (_scanInProgress >= 1) return;
    _scanInProgress++;
    try {
      final size = await file.length();
      if (size == 0) return;
      // tidak skip file besar - scan semua file baru sekali saja
      final sha = await hashFileWithProgress(file, (_, __) {});
      final ident = await identifyFile(file);
      final ent = await entropySample(file, size);
      final vt =
          apiKey.isEmpty
              ? VtResult(
                status: 'no_key',
                detail: 'API Key belum dipasang - pasang di Tab Account',
              )
              : await vtLookup(sha, apiKey, quota, rate, cache);
      final fused = fuseVerdict(
        vt,
        List<String>.from(ident['notes']),
        ident['type'],
        ent,
      );
      final item = ScanItem(
        file: file,
        name: p.basename(file.path),
        rel: file.path,
        size: size,
        sha256: sha,
        type: ident['type'],
        notes: List<String>.from(ident['notes']),
        entropy: ent,
        vt: vt,
        verdict: fused['verdict'],
        vclass: fused['class'],
        score: fused['score'],
        reasons: List<String>.from(fused['reasons']),
      );
      onNewThreat(item);
    } catch (_) {
    } finally {
      _scanInProgress--;
    }
  }

  Future<void> clearKnown() async {
    knownFiles.clear();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_prefsKey);
    } catch (_) {}
  }
}

// GUARD TAB - UI untuk Download Protection
class GuardTab extends StatefulWidget {
  final String apiKey;
  final QuotaTracker quota;
  final RateLimiter rate;
  final VtCacheManager cache;
  final List<ScanItem> items;
  final Map<String, Object?> nativeGuard;
  final Function(String) onSaveKey;
  final Function(ScanItem) onNewThreat;
  GuardTab({
    super.key,
    required this.apiKey,
    required this.quota,
    required this.rate,
    required this.cache,
    required this.items,
    this.nativeGuard = const {},
    required this.onSaveKey,
    required this.onNewThreat,
  });

  @override
  State<GuardTab> createState() => _GuardTabState();
}

class _GuardTabState extends State<GuardTab> {
  final TextEditingController urlCtrl = TextEditingController();
  VtUrlResult? urlResult;
  bool isUrlScanning = false;
  bool guardEnabled = false;
  bool nativeGuard = false; // true jika native foreground service
  DownloadGuardService? guardService;
  List<ScanItem> autoScanned = [];
  FlutterLocalNotificationsPlugin? notifPlugin;

  static MethodChannel _nativeGuardChannel = MethodChannel('vtguard');

  @override
  void initState() {
    super.initState();
    _initNotif();
    _loadGuardState();
  }

  Future<void> _initNotif() async {
    notifPlugin = FlutterLocalNotificationsPlugin();
    const androidInit = AndroidInitializationSettings('@mipmap/launcher_icon');
    const initSettings = InitializationSettings(android: androidInit);
    await notifPlugin!.initialize(initSettings);
    // request permission Android 13+
    if (Platform.isAndroid) {
      final androidPlugin =
          notifPlugin!
              .resolvePlatformSpecificImplementation<
                AndroidFlutterLocalNotificationsPlugin
              >();
      await androidPlugin?.requestNotificationsPermission();
    }
  }

  Future<void> _loadGuardState() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() => guardEnabled = prefs.getBool('guard_enabled') ?? false);
    if (guardEnabled) {
      // native first — service tetap jalan meski app ditutup; fallback otomatis jika native gagal
      await _toggleGuard(true);
    }
    // cek status native service
    try {
      final status = await _nativeGuardChannel
          .invokeMethod<Map<String, dynamic>>('status');
      if (status != null && mounted) {
        setState(() {
          nativeGuard = (status['state'] as String?) == 'running';
          guardEnabled = nativeGuard;
        });
        if (nativeGuard) {
          // native service sudah jalan
        }
      }
    } catch (_) {}
  }

  Future<void> _toggleGuard(bool v) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('guard_enabled', v);

    if (v) {
      // coba native first
      try {
        final roots = await _getNativeRoots();
        final startRes = await _nativeGuardChannel
            .invokeMethod<Map<String, dynamic>>('start', {
              'roots': roots,
              'apiKey': widget.apiKey,
            });
        if (startRes != null && mounted) {
          setState(() {
            nativeGuard = true;
            guardEnabled = true;
          });
          EventTracker.trackGuard(true);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Guard aktif ✓ — pemantauan jalan selama aplikasi terbuka',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              ),
              backgroundColor: Colors.green,
            ),
          );
          return;
        }
      } catch (_) {
        // fallback ke DownloadGuardService
      }
      // fallback: Dart service (hanya saat app aktif)
      setState(() => guardEnabled = true);
      EventTracker.trackGuard(true);
      await _startGuardFallback();
    } else {
      // stop native atau fallback
      try {
        await _nativeGuardChannel.invokeMethod('stop');
      } catch (_) {}
      setState(() => nativeGuard = false);
      guardService?.stop();
      setState(() => guardEnabled = false);
      EventTracker.trackGuard(false);
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Guard nonaktif')));
      }
    }
  }

  Future<List<String>> _getNativeRoots() async {
    final roots = await _getStorageRoots();
    return roots.values.toList();
  }

  Future<Map<String, String>> _getStorageRoots() async {
    final roots = <String, String>{};
    try {
      if (Platform.isAndroid) {
        // Internal storage
        roots['Internal'] = '/storage/emulated/0';
        // SD card / semua external storage root (path_provider 2.x: tanpa param `all`)
        final dirs = await getExternalStorageDirectories() ?? <Directory>[];
        for (final d in dirs) {
          final path = d.path;
          if (!roots.values.contains(path)) {
            roots[p.basename(path)] = path;
          }
        }
      }
    } catch (_) {}
    return roots;
  }

  Future<void> _startGuardFallback() async {
    guardService?.stop();
    guardService = DownloadGuardService(
      existingItems: widget.items,
      apiKey: widget.apiKey,
      quota: widget.quota,
      rate: widget.rate,
      cache: widget.cache,
      onNewThreat: (item) {
        if (!mounted) return;
        setState(() => autoScanned.insert(0, item));
        _showThreatNotification(item);
        widget.onNewThreat(item);
      },
    );
    await guardService!.start();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Guard aktif (hanya saat app berjalan) — memantau SELURUH storage internal + SD card',
          ),
        ),
      );
    }
  }

  Future<void> _checkNow() async {
    if (nativeGuard) {
      try {
        await _nativeGuardChannel.invokeMethod('checkNow');
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Memeriksa file baru di semua storage...')),
          );
        }
      } catch (_) {}
    } else {
      await guardService?._checkNewFiles();
    }
  }

  Future<void> _resetKnownNative() async {
    if (!nativeGuard) return;
    try {
      await _nativeGuardChannel.invokeMethod('resetKnown');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Known files di-reset di native service')),
        );
      }
    } catch (_) {}
  }

  Future<void> _showThreatNotification(ScanItem item) async {
    if (notifPlugin == null) return;
    Color col;
    String title;
    if (item.vclass == 'bad') {
      col = AppPalette.bad;
      title = '🚨 File Berbahaya Terdeteksi!';
    } else if (item.vclass == 'warn') {
      title =
          item.verdict == 'BELUM DIPERIKSA'
              ? '⚠️ File Belum Diperiksa - pasang API Key dulu'
              : '⚠️ File Mencurigakan!';
      col = AppPalette.warn;
    } else if (item.vclass == 'good') {
      title = '✅ File Aman';
      col = AppPalette.good;
    } else {
      title = '❓ File Unknown';
      col = Theme.of(context).colorScheme.primary;
    }

    // pakai path hash biar notifikasi file yang sama tidak duplikat, ganti yang lama
    final notifId = item.file.path.hashCode & 0x7fffffff; // positive int
    // hanya notif high untuk bad/warn, low untuk clean biar tidak spam
    final isDanger = item.vclass == 'bad' || item.vclass == 'warn';
    final androidDetails = AndroidNotificationDetails(
      'vtscan_guard',
      'Download Protection',
      channelDescription: 'Notifikasi file baru yang di-download',
      importance: isDanger ? Importance.high : Importance.low,
      priority: isDanger ? Priority.high : Priority.low,
      playSound: isDanger,
      enableVibration: isDanger,
    );
    final details = NotificationDetails(android: androidDetails);
    // jika clean dan sudah banyak notif, jangan spam - hanya simpan di list
    if (!isDanger && autoScanned.length > 5) {
      // untuk clean, hanya notif jika belum ada 3 notif clean berturut-turut? skip biar tidak banjir
      // tetap tampilkan tapi dengan id yang sama akan replace
    }
    await notifPlugin!.show(
      notifId,
      title,
      '${item.name} • ${item.verdict} • ${item.vt != null ? '${item.vt!.malicious}/${item.vt!.enginesTotal}' : ''}',
      details,
    );

    if (mounted && (item.vclass == 'bad' || item.vclass == 'warn')) {
      // pop-up dialog jika app sedang terbuka
      showDialog(
        context: context,
        builder:
            (c) => AlertDialog(
              backgroundColor: Theme.of(context).colorScheme.surface,
              title: Row(
                children: [
                  Icon(Icons.warning_rounded, color: col),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      title,
                      style: TextStyle(color: col, fontSize: 16),
                    ),
                  ),
                ],
              ),
              content: SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: 320),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'File: ${item.name}',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                      SizedBox(height: 6),
                      Text(
                        'Path: ${item.file.path}',
                        style: TextStyle(
                          fontSize: 11,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                      SizedBox(height: 8),
                      Container(
                        padding: EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: col.withOpacity(0.15),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: col.withOpacity(0.4)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Verdict: ${item.verdict}',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: col,
                              ),
                            ),
                            SizedBox(height: 4),
                            if (item.vt != null)
                              Text(
                                '${item.vt!.malicious}/${item.vt!.enginesTotal} engine flag',
                                style: TextStyle(fontSize: 12),
                              ),
                            SizedBox(height: 6),
                            ...item.reasons.map(
                              (r) => Padding(
                                padding: EdgeInsets.only(bottom: 4),
                                child: Text(
                                  '• $r',
                                  style: TextStyle(fontSize: 12),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (item.vt?.threat != null) ...[
                        SizedBox(height: 10),
                        Text(
                          'WHAT: ${item.vt!.threat!.primary.what}',
                          style: TextStyle(fontSize: 12),
                        ),
                        SizedBox(height: 6),
                        Text(
                          'Saran: ${item.vt!.threat!.primary.advice}',
                          style: TextStyle(fontSize: 12, color: col),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(c),
                  child: Text('Tetap Lanjutkan'),
                ),
                ElevatedButton(
                  onPressed: () {
                    Navigator.pop(c);
                    final uri = Uri.parse(
                      'https://www.virustotal.com/gui/file/${item.sha256}',
                    );
                    launchUrl(uri, mode: LaunchMode.externalApplication);
                  },
                  child: Text('Buka di VirusTotal'),
                ),
                ElevatedButton(
                  onPressed: () {
                    Navigator.pop(c);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          'Buka file manager untuk hapus manual (READ-ONLY)',
                        ),
                      ),
                    );
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: col,
                    foregroundColor: Colors.white,
                  ),
                  child: Text(
                    'Buka File Manager',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
      );
    }
  }

  Future<void> _scanUrl() async {
    final url = urlCtrl.text.trim();
    if (url.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Masukkan URL dulu')));
      return;
    }
    if (!url.startsWith('http')) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('URL harus diawali http:// atau https://')),
      );
      return;
    }
    setState(() {
      isUrlScanning = true;
      urlResult = null;
    });
    final res = await vtUrlLookup(
      url,
      widget.apiKey,
      widget.quota,
      widget.rate,
    );
    setState(() {
      urlResult = res;
      isUrlScanning = false;
    });
  }

  @override
  void dispose() {
    urlCtrl.dispose();
    guardService?.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: EdgeInsets.all(16),
      children: [
        Container(
          padding: EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color:
                  guardEnabled
                      ? AppPalette.good
                      : Theme.of(context).colorScheme.outline,
              width: 2,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.shield_rounded,
                    color:
                        guardEnabled
                            ? AppPalette.good
                            : Theme.of(context).colorScheme.onSurfaceVariant,
                    size: 28,
                  ),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Download Protection (Real-time Guard)',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                  ),
                  Switch(
                    value: guardEnabled,
                    onChanged: _toggleGuard,
                    activeColor: AppPalette.good,
                  ),
                ],
              ),
              SizedBox(height: 8),
              Text(
                guardEnabled && nativeGuard
                    ? 'Aktif ✓ Memantau storage (internal + SD card) — scan otomatis selama aplikasi berjalan. File baru di-hash & dicek VT.'
                    : guardEnabled
                    ? 'Aktif (hanya saat app berjalan) ✓ Memantau SELURUH storage internal + SD card — folder populer (Download, WhatsApp, Telegram) tiap 5 detik + pemindaian menyeluruh recursive bergilir.'
                    : 'Nonaktif — Aktifkan untuk pantau file baru yang di-download dari WhatsApp, website, dll. Seperti ZArchiver watcher.',
                style: TextStyle(
                  fontSize: 12,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              SizedBox(height: 10),
              if (guardEnabled && nativeGuard) ...[
                Container(
                  padding: EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppPalette.good.withOpacity(0.15),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppPalette.good.withOpacity(0.4)),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.android_rounded,
                        color: AppPalette.good,
                        size: 18,
                      ),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Background Service jalan via MethodChannel',
                          style: TextStyle(
                            fontSize: 11,
                            color:
                                Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                      SizedBox(width: 8),
                      Text(
                        'FT Service',
                        style: TextStyle(
                          fontSize: 10,
                          color: AppPalette.good,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(height: 8),
              ],
              if (guardEnabled)
                Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _checkNow,
                            icon: Icon(Icons.refresh_rounded, size: 16),
                            label: Text(
                              'Cek Sekarang',
                              style: TextStyle(fontSize: 11),
                            ),
                          ),
                        ),
                        SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () {
                              setState(() => autoScanned.clear());
                            },
                            icon: Icon(Icons.clear_all_rounded, size: 16),
                            label: Text(
                              'Clear List',
                              style: TextStyle(fontSize: 11),
                            ),
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed:
                                nativeGuard
                                    ? _resetKnownNative
                                    : () async {
                                      await guardService?.clearKnown();
                                      if (context.mounted)
                                        ScaffoldMessenger.of(
                                          context,
                                        ).showSnackBar(
                                          SnackBar(
                                            content: Text(
                                              'Known files di-reset, file lama akan di-ignore lagi saat Guard nyala berikutnya',
                                            ),
                                          ),
                                        );
                                    },
                            icon: Icon(Icons.restart_alt_rounded, size: 16),
                            label: Text(
                              'Reset Known',
                              style: TextStyle(fontSize: 11),
                            ),
                          ),
                        ),
                        SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () async {
                              await notifPlugin?.cancelAll();
                              if (context.mounted)
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text('Semua notifikasi dihapus'),
                                  ),
                                );
                            },
                            icon: Icon(
                              Icons.notifications_off_rounded,
                              size: 16,
                            ),
                            label: Text(
                              'Hapus Notif',
                              style: TextStyle(fontSize: 11),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
            ],
          ),
        ),
        SizedBox(height: 14),
        Container(
          padding: EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Theme.of(context).colorScheme.outline),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.link_rounded, color: AppPalette.accent, size: 20),
                  SizedBox(width: 8),
                  Text(
                    'Scan URL Sebelum Download',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                  ),
                ],
              ),
              SizedBox(height: 8),
              Text(
                'Tidak bisa scan file yang belum ada di storage via hash (hash butuh file). Tapi bisa scan URL-nya dulu via VirusTotal URL API. Paste link download di bawah, cek apakah URL berbahaya, baru lanjut download.',
                style: TextStyle(
                  fontSize: 11,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              SizedBox(height: 12),
              TextField(
                controller: urlCtrl,
                decoration: InputDecoration(
                  hintText: 'https://example.com/file.apk',
                  hintStyle: TextStyle(
                    fontSize: 12,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                  filled: true,
                  fillColor: Theme.of(context).colorScheme.surfaceVariant,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide(
                      color: Theme.of(context).colorScheme.outline,
                    ),
                  ),
                  prefixIcon: Icon(Icons.language_rounded, size: 18),
                ),
                style: TextStyle(fontSize: 13),
              ),
              SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: isUrlScanning ? null : _scanUrl,
                      icon:
                          isUrlScanning
                              ? SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color:
                                      Theme.of(context).colorScheme.onSurface,
                                ),
                              )
                              : Icon(
                                Icons.search_rounded,
                                size: 18,
                                color: Theme.of(context).colorScheme.onSurface,
                              ),
                      label: Text(
                        isUrlScanning ? 'Scanning...' : 'Scan URL',
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onSurface,
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppPalette.accent,
                        padding: EdgeInsets.symmetric(vertical: 12),
                      ),
                    ),
                  ),
                  SizedBox(width: 8),
                  IconButton(
                    onPressed: () => setState(() => urlCtrl.clear()),
                    icon: Icon(Icons.clear_rounded, size: 18),
                    tooltip: 'Clear',
                  ),
                ],
              ),
              if (urlResult != null) ...[
                SizedBox(height: 12),
                Container(
                  padding: EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color:
                        urlResult!.malicious > 0
                            ? AppPalette.bad.withOpacity(0.15)
                            : urlResult!.status == 'no_key'
                            ? AppPalette.warn.withOpacity(0.15)
                            : urlResult!.status == 'found' &&
                                urlResult!.malicious == 0
                            ? AppPalette.good.withOpacity(0.15)
                            : Theme.of(
                              context,
                            ).colorScheme.onSurfaceVariant.withOpacity(0.15),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color:
                          urlResult!.malicious > 0
                              ? AppPalette.bad
                              : urlResult!.status == 'no_key'
                              ? AppPalette.warn
                              : AppPalette.good,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            urlResult!.malicious > 0
                                ? Icons.dangerous_rounded
                                : urlResult!.status == 'no_key'
                                ? Icons.key_off_rounded
                                : Icons.verified_user_rounded,
                            color:
                                urlResult!.malicious > 0
                                    ? AppPalette.bad
                                    : urlResult!.status == 'no_key'
                                    ? AppPalette.warn
                                    : AppPalette.good,
                          ),
                          SizedBox(width: 8),
                          Text(
                            urlResult!.malicious > 0
                                ? 'URL BERBAHAYA!'
                                : urlResult!.status == 'no_key'
                                ? 'BELUM DIPERIKSA'
                                : 'URL Aman',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color:
                                  urlResult!.malicious > 0
                                      ? AppPalette.bad
                                      : urlResult!.status == 'no_key'
                                      ? AppPalette.warn
                                      : AppPalette.good,
                            ),
                          ),
                          Spacer(),
                          Text(
                            "${urlResult!.status == 'found' ? '${urlResult!.malicious}/${urlResult!.total}' : '-'}",
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontFamily: 'monospace',
                            ),
                          ),
                        ],
                      ),
                      SizedBox(height: 6),
                      Text(
                        'Status: ${urlResult!.status} • ${urlResult!.detail}',
                        style: TextStyle(
                          fontSize: 11,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                      if (urlResult!.permalink.isNotEmpty) ...[
                        SizedBox(height: 6),
                        SelectableText(
                          urlResult!.permalink,
                          style: TextStyle(
                            fontSize: 10,
                            color: AppPalette.accent,
                          ),
                        ),
                      ],
                      SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed:
                                  () => setState(() {
                                    urlResult = null;
                                    urlCtrl.clear();
                                  }),
                              child: Text(
                                'Batalkan Download',
                                style: TextStyle(fontSize: 12),
                              ),
                            ),
                          ),
                          SizedBox(width: 8),
                          Expanded(
                            child: ElevatedButton(
                              onPressed:
                                  urlResult!.malicious > 0
                                      ? () async {
                                        final ok = await showDialog<bool>(
                                          context: context,
                                          builder:
                                              (c) => AlertDialog(
                                                backgroundColor:
                                                    Theme.of(
                                                      context,
                                                    ).colorScheme.surface,
                                                title: Text('Tetap lanjutkan?'),
                                                content: Text(
                                                  'URL terdeteksi ${urlResult!.malicious} engine flag sebagai berbahaya. Tetap lanjut download?',
                                                ),
                                                actions: [
                                                  TextButton(
                                                    onPressed:
                                                        () => Navigator.pop(
                                                          c,
                                                          false,
                                                        ),
                                                    child: Text('Batal'),
                                                  ),
                                                  ElevatedButton(
                                                    onPressed:
                                                        () => Navigator.pop(
                                                          c,
                                                          true,
                                                        ),
                                                    child: Text('Tetap Lanjut'),
                                                  ),
                                                ],
                                              ),
                                        );
                                        if (ok == true && context.mounted) {
                                          ScaffoldMessenger.of(
                                            context,
                                          ).showSnackBar(
                                            SnackBar(
                                              content: Text(
                                                'Lanjutkan download di browser, file akan di-scan setelah selesai oleh Guard',
                                              ),
                                            ),
                                          );
                                        }
                                      }
                                      : () {
                                        ScaffoldMessenger.of(
                                          context,
                                        ).showSnackBar(
                                          SnackBar(
                                            content: Text(
                                              'URL aman, silakan download. Guard akan auto-scan setelah selesai',
                                            ),
                                          ),
                                        );
                                      },
                              style: ElevatedButton.styleFrom(
                                backgroundColor:
                                    urlResult!.malicious > 0
                                        ? AppPalette.warn
                                        : AppPalette.good,
                              ),
                              child: Text(
                                urlResult!.malicious > 0
                                    ? 'Tetap Lanjutkan'
                                    : 'Lanjutkan Download',
                                style: TextStyle(
                                  fontSize: 12,
                                  color:
                                      Theme.of(context).colorScheme.onSurface,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        SizedBox(height: 14),
        if (autoScanned.isNotEmpty)
          Container(
            padding: EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Theme.of(context).colorScheme.outline),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Auto-Scanned (Guard)',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                SizedBox(height: 8),
                ...autoScanned
                    .take(5)
                    .map(
                      (e) => ListTile(
                        dense: true,
                        leading: Icon(
                          Icons.insert_drive_file_rounded,
                          color:
                              e.vclass == 'bad'
                                  ? AppPalette.bad
                                  : e.vclass == 'good'
                                  ? AppPalette.good
                                  : Theme.of(context).colorScheme.primary,
                          size: 20,
                        ),
                        title: Text(
                          e.name,
                          style: TextStyle(fontSize: 12),
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          '${e.verdict} • ${e.vt?.malicious ?? 0}/${e.vt?.enginesTotal ?? 0}',
                          style: TextStyle(
                            fontSize: 10,
                            color:
                                Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                        ),
                        trailing: Text(
                          humanBytes(e.size),
                          style: TextStyle(
                            fontSize: 10,
                            color:
                                Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ),
              ],
            ),
          ),
        SizedBox(height: 14),
        Container(
          padding: EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceVariant,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: Theme.of(context).colorScheme.outline),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.info_outline_rounded,
                    size: 16,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                  SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Kenapa tidak bisa 100% block sebelum download?',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],
              ),
              SizedBox(height: 6),
              Text(
                '• Android batasi app tidak bisa intercept download app lain tanpa root / VPN / Accessibility\n• Hash butuh file content, file yang belum di-download tidak punya hash\n• Solusi feasible: Scan URL dulu via VT URL API (sebelum download) + Watcher folder Download/WhatsApp (setelah download, langsung pop-up)\n• VTScan tetap READ-ONLY, tidak auto-hapus, hanya warning + saran hapus manual\n• Untuk full real-time seperti antivirus komersial butuh system app / device admin',
                style: TextStyle(
                  fontSize: 11,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        SizedBox(height: 20),
      ],
    );
  }
}
// ================= END GUARD =================

// ================= FILE EXPLORER TAB - WINDOWS LIKE =================
class ExplorerTab extends StatefulWidget {
  ExplorerTab({super.key});

  @override
  State<ExplorerTab> createState() => _ExplorerTabState();
}

class _ExplorerTabState extends State<ExplorerTab> {
  String currentPath = '/storage/emulated/0';
  List<FileSystemEntity> allItems = [];
  List<FileSystemEntity> filteredItems = [];
  bool loading = true;
  Set<String> selectedPaths = {};
  bool selectionMode = false;
  List<String> clipboardPaths = [];
  bool isCut = false; // true = cut/move, false = copy
  String sortBy = 'name'; // name, date, size, type
  bool sortAsc = true;
  String searchQuery = '';
  final TextEditingController searchCtrl = TextEditingController();
  List<String> history = ['/storage/emulated/0'];

  @override
  void initState() {
    super.initState();
    _loadDir(currentPath);
  }

  Future<void> _loadDir(String path) async {
    setState(() {
      loading = true;
      currentPath = path;
    });
    try {
      final dir = Directory(path);
      if (!await dir.exists()) {
        setState(() {
          loading = false;
        });
        return;
      }
      final list = await dir.list(followLinks: false).toList();
      // filter hidden? show all but sort
      allItems = list;
      _applyFilterAndSort();
      if (!history.contains(path)) history.add(path);
      if (history.length > 20) history.removeAt(0);
    } catch (e) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Gagal buka folder: $e')));
    }
    setState(() {
      loading = false;
    });
  }

  void _applyFilterAndSort() {
    List<FileSystemEntity> items = List.from(allItems);
    // search
    if (searchQuery.isNotEmpty) {
      items =
          items
              .where(
                (e) => p
                    .basename(e.path)
                    .toLowerCase()
                    .contains(searchQuery.toLowerCase()),
              )
              .toList();
    }
    // sort
    items.sort((a, b) {
      final aIsDir = a is Directory;
      final bIsDir = b is Directory;
      // folders first
      if (aIsDir && !bIsDir) return -1;
      if (!aIsDir && bIsDir) return 1;

      int cmp = 0;
      if (sortBy == 'name') {
        cmp = p
            .basename(a.path)
            .toLowerCase()
            .compareTo(p.basename(b.path).toLowerCase());
      } else if (sortBy == 'date') {
        try {
          final aStat = a.statSync();
          final bStat = b.statSync();
          cmp = aStat.modified.compareTo(bStat.modified);
        } catch (_) {
          cmp = 0;
        }
      } else if (sortBy == 'size') {
        try {
          final aSize = a is File ? a.lengthSync() : 0;
          final bSize = b is File ? b.lengthSync() : 0;
          cmp = aSize.compareTo(bSize);
        } catch (_) {
          cmp = 0;
        }
      } else if (sortBy == 'type') {
        cmp = p.extension(a.path).compareTo(p.extension(b.path));
      }
      return sortAsc ? cmp : -cmp;
    });
    filteredItems = items;
  }

  void _navigateTo(String path) {
    _loadDir(path);
  }

  void _goUp() {
    if (currentPath == '/storage/emulated/0' || currentPath == '/') return;
    final parent = p.dirname(currentPath);
    _loadDir(parent);
  }

  void _toggleSelect(String path) {
    setState(() {
      if (selectedPaths.contains(path)) {
        selectedPaths.remove(path);
        if (selectedPaths.isEmpty) selectionMode = false;
      } else {
        selectedPaths.add(path);
        selectionMode = true;
      }
    });
  }

  void _selectAll() {
    setState(() {
      if (selectedPaths.length == filteredItems.length) {
        selectedPaths.clear();
        selectionMode = false;
      } else {
        selectedPaths = filteredItems.map((e) => e.path).toSet();
        selectionMode = true;
      }
    });
  }

  Future<void> _createFolder() async {
    final ctrl = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder:
          (c) => AlertDialog(
            backgroundColor: Theme.of(context).colorScheme.surface,
            title: Text('Buat Folder Baru'),
            content: TextField(
              controller: ctrl,
              autofocus: true,
              decoration: InputDecoration(
                hintText: 'Nama folder, misal: Matkul_Semester_5',
                filled: true,
                fillColor: Theme.of(context).colorScheme.surfaceVariant,
                border: OutlineInputBorder(),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c),
                child: Text('Batal'),
              ),
              ElevatedButton(
                onPressed: () => Navigator.pop(c, ctrl.text.trim()),
                child: Text('Buat'),
              ),
            ],
          ),
    );
    if (name == null || name.isEmpty) return;
    if (name.contains('/') || name.contains('\\')) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Nama folder tidak boleh mengandung / atau \\')),
      );
      return;
    }
    try {
      final newDir = Directory(p.join(currentPath, name));
      if (await newDir.exists()) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Folder sudah ada!')));
        return;
      }
      await newDir.create();
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Folder $name dibuat')));
      _loadDir(currentPath);
    } catch (e) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Gagal buat folder: $e')));
    }
  }

  Future<void> _renameSingle() async {
    if (selectedPaths.length != 1) return;
    final oldPath = selectedPaths.first;
    final oldName = p.basename(oldPath);
    final ctrl = TextEditingController(text: oldName);
    final newName = await showDialog<String>(
      context: context,
      builder:
          (c) => AlertDialog(
            backgroundColor: Theme.of(context).colorScheme.surface,
            title: Text('Ganti Nama'),
            content: TextField(
              controller: ctrl,
              autofocus: true,
              decoration: InputDecoration(
                filled: true,
                fillColor: Theme.of(context).colorScheme.surfaceVariant,
                border: OutlineInputBorder(),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c),
                child: Text('Batal'),
              ),
              ElevatedButton(
                onPressed: () => Navigator.pop(c, ctrl.text.trim()),
                child: Text('Simpan'),
              ),
            ],
          ),
    );
    if (newName == null || newName.isEmpty || newName == oldName) return;
    try {
      final newPath = p.join(p.dirname(oldPath), newName);
      if (oldPath == newPath) return;
      if (File(oldPath).existsSync()) {
        await File(oldPath).rename(newPath);
      } else if (Directory(oldPath).existsSync()) {
        await Directory(oldPath).rename(newPath);
      }
      setState(() {
        selectedPaths.clear();
        selectionMode = false;
      });
      _loadDir(currentPath);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Diganti menjadi $newName')));
    } catch (e) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Gagal rename: $e')));
    }
  }

  Future<void> _deleteSelected() async {
    if (selectedPaths.isEmpty) return;
    final ok = await showDialog<bool>(
      context: context,
      builder:
          (c) => AlertDialog(
            backgroundColor: Theme.of(context).colorScheme.surface,
            title: Text('Hapus File/Folder?'),
            content: Text(
              'Hapus ${selectedPaths.length} item? File yang dihapus masuk ke Sampah? (Android tidak ada recycle bin, akan hapus permanen)',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c, false),
                child: Text('Batal'),
              ),
              ElevatedButton(
                onPressed: () => Navigator.pop(c, true),
                style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
                child: Text(
                  'Hapus',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
              ),
            ],
          ),
    );
    if (ok != true) return;
    int success = 0;
    int fail = 0;
    for (var path in selectedPaths.toList()) {
      try {
        if (File(path).existsSync()) {
          await File(path).delete();
          success++;
        } else if (Directory(path).existsSync()) {
          await Directory(path).delete(recursive: true);
          success++;
        }
      } catch (_) {
        fail++;
      }
    }
    setState(() {
      selectedPaths.clear();
      selectionMode = false;
    });
    _loadDir(currentPath);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Hapus: $success berhasil, $fail gagal')),
    );
  }

  void _copySelected() {
    if (selectedPaths.isEmpty) return;
    setState(() {
      clipboardPaths = selectedPaths.toList();
      isCut = false;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          '${clipboardPaths.length} item disalin ke clipboard (Copy)',
        ),
      ),
    );
  }

  void _cutSelected() {
    if (selectedPaths.isEmpty) return;
    setState(() {
      clipboardPaths = selectedPaths.toList();
      isCut = true;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          '${clipboardPaths.length} item disalin ke clipboard (Cut/Move)',
        ),
      ),
    );
  }

  Future<void> _pasteClipboard() async {
    if (clipboardPaths.isEmpty) return;
    int success = 0;
    int fail = 0;
    for (var src in clipboardPaths) {
      try {
        final name = p.basename(src);
        final dest = p.join(currentPath, name);
        if (src == dest) continue; // same folder
        if (File(src).existsSync()) {
          if (isCut) {
            // move
            await File(src).rename(dest);
          } else {
            await File(src).copy(dest);
          }
          success++;
        } else if (Directory(src).existsSync()) {
          if (isCut) {
            await Directory(src).rename(dest);
          } else {
            // copy dir recursive
            await _copyDirectory(Directory(src), Directory(dest));
          }
          success++;
        }
      } catch (e) {
        fail++;
      }
    }
    if (isCut) {
      setState(() {
        clipboardPaths.clear();
      });
    }
    setState(() {
      selectedPaths.clear();
      selectionMode = false;
    });
    _loadDir(currentPath);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Paste: $success berhasil, $fail gagal ${isCut ? '(Move)' : '(Copy)'}',
        ),
      ),
    );
  }

  Future<void> _copyDirectory(Directory src, Directory dest) async {
    await dest.create(recursive: true);
    await for (var entity in src.list(recursive: false)) {
      final newPath = p.join(dest.path, p.basename(entity.path));
      if (entity is File) {
        await entity.copy(newPath);
      } else if (entity is Directory) {
        await _copyDirectory(entity, Directory(newPath));
      }
    }
  }

  Future<void> _compressSelected() async {
    if (selectedPaths.isEmpty) return;
    final ctrl = TextEditingController(
      text: 'Arsip_${DateFormat('yyyyMMdd_HHmm').format(DateTime.now())}.zip',
    );
    final zipName = await showDialog<String>(
      context: context,
      builder:
          (c) => AlertDialog(
            backgroundColor: Theme.of(context).colorScheme.surface,
            title: Text('Compress ke ZIP'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Compress ${selectedPaths.length} item? Cocok untuk file kuliah lama biar hemat 118GB/128GB',
                  style: TextStyle(
                    fontSize: 11,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                SizedBox(height: 10),
                TextField(
                  controller: ctrl,
                  decoration: InputDecoration(
                    hintText: 'nama_file.zip',
                    filled: true,
                    fillColor: Theme.of(context).colorScheme.surfaceVariant,
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c),
                child: Text('Batal'),
              ),
              ElevatedButton(
                onPressed: () => Navigator.pop(c, ctrl.text.trim()),
                child: Text('Compress'),
              ),
            ],
          ),
    );
    if (zipName == null || zipName.isEmpty) return;
    final zipPath = p.join(
      currentPath,
      zipName.endsWith('.zip') ? zipName : '$zipName.zip',
    );
    try {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Compressing...')));
      final encoder = ZipFileEncoder();
      encoder.create(zipPath);
      for (var src in selectedPaths) {
        if (File(src).existsSync()) {
          encoder.addFile(File(src));
        } else if (Directory(src).existsSync()) {
          encoder.addDirectory(Directory(src));
        }
      }
      encoder.close();
      final zipFile = File(zipPath);
      final size = await zipFile.length();
      setState(() {
        selectedPaths.clear();
        selectionMode = false;
      });
      _loadDir(currentPath);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Berhasil compress ke $zipName (${_humanBytes(size)})'),
        ),
      );
    } catch (e) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Gagal compress: $e')));
    }
  }

  Future<void> _extractSelected() async {
    if (selectedPaths.length != 1) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Pilih 1 file ZIP untuk extract')));
      return;
    }
    final zipPath = selectedPaths.first;
    if (!zipPath.toLowerCase().endsWith('.zip')) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Hanya file .zip yang bisa di-extract')),
      );
      return;
    }
    final folderName = p.basenameWithoutExtension(zipPath);
    final ctrl = TextEditingController(text: folderName);
    final destName = await showDialog<String>(
      context: context,
      builder:
          (c) => AlertDialog(
            backgroundColor: Theme.of(context).colorScheme.surface,
            title: Text('Extract ZIP'),
            content: TextField(
              controller: ctrl,
              decoration: InputDecoration(
                hintText: 'Nama folder hasil extract',
                filled: true,
                fillColor: Theme.of(context).colorScheme.surfaceVariant,
                border: OutlineInputBorder(),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c),
                child: Text('Batal'),
              ),
              ElevatedButton(
                onPressed: () => Navigator.pop(c, ctrl.text.trim()),
                child: Text('Extract'),
              ),
            ],
          ),
    );
    if (destName == null || destName.isEmpty) return;
    final destPath = p.join(currentPath, destName);
    try {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Extracting...')));
      final bytes = await File(zipPath).readAsBytes();
      final archive = ZipDecoder().decodeBytes(bytes);
      for (var file in archive) {
        final filename = file.name;
        final filePath = p.join(destPath, filename);
        if (file.isFile) {
          final outFile = File(filePath);
          await outFile.create(recursive: true);
          await outFile.writeAsBytes(file.content as List<int>);
        } else {
          await Directory(filePath).create(recursive: true);
        }
      }
      setState(() {
        selectedPaths.clear();
        selectionMode = false;
      });
      _loadDir(currentPath);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Berhasil extract ke $destName')));
    } catch (e) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Gagal extract: $e')));
    }
  }

  String _humanBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    if (bytes < 1024 * 1024 * 1024)
      return '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB';
    return '${(bytes / 1024 / 1024 / 1024).toStringAsFixed(2)} GB';
  }

  IconData _iconFor(String path, bool isDir) {
    if (isDir) return Icons.folder_rounded;
    final ext = p.extension(path).toLowerCase();
    if (['.jpg', '.jpeg', '.png', '.gif', '.webp', '.bmp'].contains(ext))
      return Icons.image_rounded;
    if (['.mp4', '.mkv', '.avi', '.mov', '.3gp'].contains(ext))
      return Icons.videocam_rounded;
    if (['.mp3', '.wav', '.m4a', '.flac', '.ogg'].contains(ext))
      return Icons.audio_file_rounded;
    if (['.pdf'].contains(ext)) return Icons.picture_as_pdf_rounded;
    if (['.doc', '.docx'].contains(ext)) return Icons.description_rounded;
    if (['.ppt', '.pptx'].contains(ext)) return Icons.slideshow_rounded;
    if (['.xls', '.xlsx'].contains(ext)) return Icons.table_chart_rounded;
    if (['.zip', '.rar', '.7z', '.tar', '.gz'].contains(ext))
      return Icons.archive_rounded;
    if (['.apk'].contains(ext)) return Icons.android_rounded;
    if (['.txt', '.log'].contains(ext)) return Icons.text_snippet_rounded;
    return Icons.insert_drive_file_rounded;
  }

  Color _colorFor(BuildContext context, String path, bool isDir) {
    if (isDir)
      return Theme.of(context).colorScheme.primary; // orange like ZArchiver
    final ext = p.extension(path).toLowerCase();
    if (ext == '.pdf') return AppPalette.bad;
    if (['.doc', '.docx'].contains(ext)) return AppPalette.accent;
    if (['.ppt', '.pptx'].contains(ext)) return AppPalette.warn;
    if (['.xls', '.xlsx'].contains(ext)) return AppPalette.good;
    if (ext == '.apk') return Theme.of(context).colorScheme.primary;
    if (['.zip', '.rar', '.7z'].contains(ext))
      return Theme.of(context).colorScheme.primary;
    return Theme.of(context).colorScheme.onSurfaceVariant;
  }

  @override
  void dispose() {
    searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.background,
      appBar: AppBar(
        backgroundColor: Theme.of(context).colorScheme.surface,
        title:
            selectionMode
                ? Text('${selectedPaths.length} terpilih')
                : Text(
                  p.basename(currentPath).isEmpty
                      ? 'Penyimpanan Internal'
                      : p.basename(currentPath),
                  style: TextStyle(fontSize: 16),
                ),
        leading:
            selectionMode
                ? IconButton(
                  icon: Icon(Icons.close_rounded),
                  onPressed:
                      () => setState(() {
                        selectedPaths.clear();
                        selectionMode = false;
                      }),
                )
                : (currentPath != '/storage/emulated/0'
                    ? IconButton(
                      icon: Icon(Icons.arrow_back_rounded),
                      onPressed: _goUp,
                    )
                    : null),
        actions:
            selectionMode
                ? [
                  if (selectedPaths.length == 1)
                    IconButton(
                      icon: Icon(Icons.drive_file_rename_outline_rounded),
                      onPressed: _renameSingle,
                      tooltip: 'Rename',
                    ),
                  IconButton(
                    icon: Icon(Icons.copy_rounded),
                    onPressed: _copySelected,
                    tooltip: 'Copy',
                  ),
                  IconButton(
                    icon: Icon(Icons.cut_rounded),
                    onPressed: _cutSelected,
                    tooltip: 'Cut/Move',
                  ),
                  IconButton(
                    icon: Icon(Icons.delete_rounded),
                    onPressed: _deleteSelected,
                    tooltip: 'Delete',
                  ),
                ]
                : [
                  IconButton(
                    icon: Icon(Icons.create_new_folder_rounded),
                    onPressed: _createFolder,
                    tooltip: 'Buat Folder Baru',
                  ),
                  PopupMenuButton<String>(
                    onSelected: (v) {
                      if (v == 'name' ||
                          v == 'date' ||
                          v == 'size' ||
                          v == 'type') {
                        setState(() {
                          if (sortBy == v)
                            sortAsc = !sortAsc;
                          else {
                            sortBy = v;
                            sortAsc = true;
                          }
                          _applyFilterAndSort();
                        });
                      } else if (v == 'select_all') {
                        _selectAll();
                      }
                    },
                    itemBuilder:
                        (c) => [
                          PopupMenuItem(
                            value: 'name',
                            child: Text('Sort by Nama'),
                          ),
                          PopupMenuItem(
                            value: 'date',
                            child: Text('Sort by Tanggal'),
                          ),
                          PopupMenuItem(
                            value: 'size',
                            child: Text('Sort by Ukuran'),
                          ),
                          PopupMenuItem(
                            value: 'type',
                            child: Text('Sort by Tipe'),
                          ),
                          PopupMenuDivider(),
                          PopupMenuItem(
                            value: 'select_all',
                            child: Text('Pilih Semua'),
                          ),
                        ],
                  ),
                ],
      ),
      body: Column(
        children: [
          // Breadcrumb & Storage info like Windows Explorer
          Container(
            padding: EdgeInsets.all(10),
            color: Theme.of(context).colorScheme.surface,
            child: Column(
              children: [
                // Path breadcrumb scrollable
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      ActionChip(
                        avatar: Icon(Icons.storage_rounded, size: 16),
                        label: Text('Internal', style: TextStyle(fontSize: 11)),
                        onPressed: () => _loadDir('/storage/emulated/0'),
                      ),
                      ..._buildBreadcrumbChips(),
                    ],
                  ),
                ),
                SizedBox(height: 8),
                // Search bar
                TextField(
                  controller: searchCtrl,
                  onChanged: (v) {
                    setState(() {
                      searchQuery = v;
                      _applyFilterAndSort();
                    });
                  },
                  decoration: InputDecoration(
                    hintText:
                        'Cari di ${p.basename(currentPath)}... (seperti Windows Explorer)',
                    hintStyle: TextStyle(
                      fontSize: 12,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                    prefixIcon: Icon(Icons.search_rounded, size: 18),
                    suffixIcon:
                        searchQuery.isNotEmpty
                            ? IconButton(
                              icon: Icon(Icons.clear_rounded, size: 18),
                              onPressed: () {
                                searchCtrl.clear();
                                setState(() {
                                  searchQuery = '';
                                  _applyFilterAndSort();
                                });
                              },
                            )
                            : null,
                    filled: true,
                    fillColor: Theme.of(context).colorScheme.surfaceVariant,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: BorderSide(
                        color: Theme.of(context).colorScheme.outline,
                      ),
                    ),
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                  ),
                  style: TextStyle(fontSize: 13),
                ),
                SizedBox(height: 8),
                // Info bar like Windows status bar
                Row(
                  children: [
                    Text(
                      '${filteredItems.length} item',
                      style: TextStyle(
                        fontSize: 11,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                    Spacer(),
                    if (clipboardPaths.isNotEmpty)
                      Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: AppPalette.accent.withOpacity(0.2),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          '${clipboardPaths.length} di clipboard (${isCut ? 'Cut' : 'Copy'})',
                          style: TextStyle(
                            fontSize: 10,
                            color: AppPalette.accent,
                          ),
                        ),
                      ),
                    SizedBox(width: 8),
                    Text(
                      'Sort: $sortBy ${sortAsc ? '↑' : '↓'}',
                      style: TextStyle(
                        fontSize: 10,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          // File list
          Expanded(
            child:
                loading
                    ? Center(child: CircularProgressIndicator())
                    : filteredItems.isEmpty
                    ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.folder_open_rounded,
                            size: 48,
                            color: Theme.of(context).colorScheme.outline,
                          ),
                          SizedBox(height: 8),
                          Text(
                            'Folder kosong',
                            style: TextStyle(
                              color:
                                  Theme.of(
                                    context,
                                  ).colorScheme.onSurfaceVariant,
                            ),
                          ),
                          Text(
                            currentPath,
                            style: TextStyle(
                              fontSize: 10,
                              color:
                                  Theme.of(
                                    context,
                                  ).colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    )
                    : ListView.builder(
                      itemCount: filteredItems.length,
                      itemBuilder: (c, i) {
                        final ent = filteredItems[i];
                        final isDir = ent is Directory;
                        final name = p.basename(ent.path);
                        final isSelected = selectedPaths.contains(ent.path);
                        FileStat? stat;
                        int size = 0;
                        DateTime? mod;
                        try {
                          stat = ent.statSync();
                          mod = stat.modified;
                          if (ent is File) size = stat.size;
                        } catch (_) {}
                        return ListTile(
                          dense: true,
                          selected: isSelected,
                          selectedTileColor: AppPalette.accent.withOpacity(
                            0.15,
                          ),
                          leading: Stack(
                            children: [
                              Icon(
                                _iconFor(ent.path, isDir),
                                color: _colorFor(context, ent.path, isDir),
                                size: 32,
                              ),
                              if (isSelected)
                                Positioned(
                                  right: 0,
                                  bottom: 0,
                                  child: Container(
                                    decoration: BoxDecoration(
                                      color: AppPalette.accent,
                                      shape: BoxShape.circle,
                                    ),
                                    child: Icon(
                                      Icons.check_rounded,
                                      size: 12,
                                      color:
                                          Theme.of(
                                            context,
                                          ).colorScheme.onSurface,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          title: Text(
                            name,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight:
                                  isDir ? FontWeight.bold : FontWeight.normal,
                              color:
                                  isSelected
                                      ? AppPalette.accent
                                      : Theme.of(context).colorScheme.onSurface,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Row(
                            children: [
                              if (!isDir)
                                Text(
                                  _humanBytes(size),
                                  style: TextStyle(
                                    fontSize: 10,
                                    color:
                                        Theme.of(
                                          context,
                                        ).colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              if (!isDir && mod != null)
                                Text(
                                  ' • ',
                                  style: TextStyle(
                                    fontSize: 10,
                                    color:
                                        Theme.of(
                                          context,
                                        ).colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              if (mod != null)
                                Expanded(
                                  child: Text(
                                    DateFormat('dd MMM HH:mm').format(mod),
                                    style: TextStyle(
                                      fontSize: 10,
                                      color:
                                          Theme.of(
                                            context,
                                          ).colorScheme.onSurfaceVariant,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              if (isDir)
                                FutureBuilder<int>(
                                  future: _countItems(ent.path),
                                  builder:
                                      (c, snap) => Text(
                                        snap.hasData
                                            ? '${snap.data} item'
                                            : '...',
                                        style: TextStyle(
                                          fontSize: 10,
                                          color:
                                              Theme.of(
                                                context,
                                              ).colorScheme.onSurfaceVariant,
                                        ),
                                      ),
                                ),
                            ],
                          ),
                          trailing:
                              selectionMode
                                  ? Checkbox(
                                    value: isSelected,
                                    onChanged: (_) => _toggleSelect(ent.path),
                                  )
                                  : PopupMenuButton<String>(
                                    onSelected: (v) {
                                      setState(() {
                                        selectedPaths = {ent.path};
                                        selectionMode = true;
                                      });
                                      if (v == 'rename')
                                        _renameSingle();
                                      else if (v == 'delete')
                                        _deleteSelected();
                                      else if (v == 'copy')
                                        _copySelected();
                                      else if (v == 'cut')
                                        _cutSelected();
                                      else if (v == 'compress')
                                        _compressSelected();
                                      else if (v == 'extract')
                                        _extractSelected();
                                      else if (v == 'details')
                                        _showDetails(ent);
                                    },
                                    itemBuilder:
                                        (c) => [
                                          PopupMenuItem(
                                            value: 'rename',
                                            child: Text('Rename'),
                                          ),
                                          PopupMenuItem(
                                            value: 'copy',
                                            child: Text('Copy'),
                                          ),
                                          PopupMenuItem(
                                            value: 'cut',
                                            child: Text('Cut/Move'),
                                          ),
                                          PopupMenuItem(
                                            value: 'delete',
                                            child: Text('Delete'),
                                          ),
                                          PopupMenuDivider(),
                                          PopupMenuItem(
                                            value: 'compress',
                                            child: Text('Compress to ZIP'),
                                          ),
                                          if (ent.path.toLowerCase().endsWith(
                                            '.zip',
                                          ))
                                            PopupMenuItem(
                                              value: 'extract',
                                              child: Text('Extract ZIP'),
                                            ),
                                          PopupMenuItem(
                                            value: 'details',
                                            child: Text('Details'),
                                          ),
                                        ],
                                  ),
                          onTap: () {
                            if (selectionMode) {
                              // FIX #3: saat ada item terpilih, tekan folder = NAVIGASI masuk, bukan ikut terpilih
                              if (isDir) {
                                _navigateTo(ent.path);
                              } else {
                                _toggleSelect(ent.path);
                              }
                            } else {
                              if (isDir) {
                                _navigateTo(ent.path);
                              } else {
                                // show file options
                                _showFileOptions(ent);
                              }
                            }
                          },
                          onLongPress: () => _toggleSelect(ent.path),
                        );
                      },
                    ),
          ),
          // Bottom action bar for clipboard paste & selection actions
          if (clipboardPaths.isNotEmpty)
            Container(
              padding: EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
                border: Border(
                  top: BorderSide(color: Theme.of(context).colorScheme.outline),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${clipboardPaths.length} item siap di-paste ke ${p.basename(currentPath)}',
                      style: TextStyle(
                        fontSize: 11,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  SizedBox(width: 8),
                  ElevatedButton.icon(
                    onPressed: _pasteClipboard,
                    icon: Icon(
                      isCut ? Icons.cut_rounded : Icons.content_paste_rounded,
                      size: 16,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                    label: Text(
                      isCut ? 'Move Here' : 'Paste Here',
                      style: TextStyle(
                        fontSize: 11,
                        color: Theme.of(context).colorScheme.onSurface,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppPalette.accent,
                      padding: EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                    ),
                  ),
                  SizedBox(width: 8),
                  IconButton(
                    icon: Icon(Icons.clear_rounded, size: 18),
                    onPressed: () => setState(() => clipboardPaths.clear()),
                    tooltip: 'Clear clipboard',
                  ),
                ],
              ),
            ),
          if (selectionMode)
            Container(
              padding: EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceVariant,
                border: Border(
                  top: BorderSide(color: Theme.of(context).colorScheme.outline),
                ),
              ),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _actionChip(Icons.copy_rounded, 'Copy', _copySelected),
                    _actionChip(Icons.cut_rounded, 'Cut', _cutSelected),
                    _actionChip(
                      Icons.delete_rounded,
                      'Delete',
                      _deleteSelected,
                    ),
                    _actionChip(
                      Icons.archive_rounded,
                      'ZIP',
                      _compressSelected,
                    ),
                    if (selectedPaths.length == 1 &&
                        selectedPaths.first.toLowerCase().endsWith('.zip'))
                      _actionChip(
                        Icons.unarchive_rounded,
                        'Extract',
                        _extractSelected,
                      ),
                    if (selectedPaths.length == 1)
                      _actionChip(
                        Icons.drive_file_rename_outline_rounded,
                        'Rename',
                        _renameSingle,
                      ),
                    _actionChip(Icons.select_all_rounded, 'All', _selectAll),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  List<Widget> _buildBreadcrumbChips() {
    final parts =
        currentPath
            .replaceFirst('/storage/emulated/0', '')
            .split('/')
            .where((e) => e.isNotEmpty)
            .toList();
    List<Widget> chips = [];
    String accum = '/storage/emulated/0';
    for (var part in parts) {
      accum = p.join(accum, part);
      final path = accum;
      chips.add(
        Padding(
          padding: EdgeInsets.only(right: 4),
          child: ActionChip(
            label: Text(part, style: TextStyle(fontSize: 11)),
            onPressed: () => _loadDir(path),
          ),
        ),
      );
    }
    return chips;
  }

  Widget _actionChip(IconData icon, String label, VoidCallback onTap) {
    return Padding(
      padding: EdgeInsets.only(right: 6),
      child: ActionChip(
        avatar: Icon(icon, size: 14),
        label: Text(label, style: TextStyle(fontSize: 11)),
        onPressed: onTap,
      ),
    );
  }

  Future<int> _countItems(String dirPath) async {
    try {
      final dir = Directory(dirPath);
      final list = await dir.list().toList();
      return list.length;
    } catch (_) {
      return 0;
    }
  }

  void _showFileOptions(FileSystemEntity ent) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Theme.of(context).colorScheme.surface,
      builder:
          (c) => Padding(
            padding: EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  p.basename(ent.path),
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                SizedBox(height: 4),
                Text(
                  ent.path,
                  style: TextStyle(
                    fontSize: 11,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: () {
                          Navigator.pop(c);
                          setState(() {
                            selectedPaths = {ent.path};
                            selectionMode = true;
                          });
                          _copySelected();
                        },
                        icon: Icon(Icons.copy_rounded, size: 16),
                        label: Text('Copy'),
                      ),
                    ),
                    SizedBox(width: 8),
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: () {
                          Navigator.pop(c);
                          setState(() {
                            selectedPaths = {ent.path};
                            selectionMode = true;
                          });
                          _cutSelected();
                        },
                        icon: Icon(Icons.cut_rounded, size: 16),
                        label: Text('Move'),
                      ),
                    ),
                  ],
                ),
                SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () {
                          Navigator.pop(c);
                          setState(() {
                            selectedPaths = {ent.path};
                            selectionMode = true;
                          });
                          _compressSelected();
                        },
                        icon: Icon(Icons.archive_rounded, size: 16),
                        label: Text('Compress'),
                      ),
                    ),
                    SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () {
                          Navigator.pop(c);
                          setState(() {
                            selectedPaths = {ent.path};
                            selectionMode = true;
                          });
                          _deleteSelected();
                        },
                        icon: Icon(
                          Icons.delete_rounded,
                          size: 16,
                          color: Colors.red,
                        ),
                        label: Text(
                          'Delete',
                          style: TextStyle(color: Colors.red),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
    );
  }

  void _showDetails(FileSystemEntity ent) {
    try {
      final stat = ent.statSync();
      showDialog(
        context: context,
        builder:
            (c) => AlertDialog(
              backgroundColor: Theme.of(context).colorScheme.surface,
              title: Text(p.basename(ent.path)),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _detailRow(context, 'Path', ent.path),
                  _detailRow(
                    context,
                    'Type',
                    ent is Directory
                        ? 'Folder'
                        : 'File (${p.extension(ent.path)})',
                  ),
                  _detailRow(
                    context,
                    'Size',
                    ent is File
                        ? _humanBytes(stat.size)
                        : '${_countItems(ent.path)} items',
                  ),
                  _detailRow(
                    context,
                    'Modified',
                    DateFormat('dd MMM yyyy HH:mm').format(stat.modified),
                  ),
                  _detailRow(
                    context,
                    'Accessed',
                    DateFormat('dd MMM yyyy HH:mm').format(stat.accessed),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(c),
                  child: Text('Tutup'),
                ),
              ],
            ),
      );
    } catch (e) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Gagal baca details: $e')));
    }
  }

  Widget _detailRow(BuildContext context, String label, String value) {
    return Padding(
      padding: EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.bold,
            ),
          ),
          SizedBox(height: 2),
          SelectableText(value, style: TextStyle(fontSize: 12)),
        ],
      ),
    );
  }
}
// ================= END FILE EXPLORER =================
