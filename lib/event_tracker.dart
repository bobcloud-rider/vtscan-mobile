import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:firebase_auth/firebase_auth.dart';

// ============================================================
// EventTracker - pelacakan metadata penggunaan HANYA
//
// PRIVASI: yang dikirim ke Firestore HANYA metadata usage:
//   type, userId, version, device, os, ts, (extra)
// TIDAK PERNAH mengirim: path file, nama file, SHA-256,
// URL yang di-scan, atau API key.
// ============================================================

class EventTracker {
  static const String _collection = 'usage_events';
  static String get appVersion => '1.0.0';

  /// Kirim event usage ke Firestore. Tidak pernah gagalkan app jika
  /// Firebase tidak tersedia - error diabaikan secara silent.
  static Future<void> track(String type, [Map<String, dynamic>? extra]) async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      final deviceInfo = await DeviceInfoPlugin().androidInfo;
      final data = <String, dynamic>{
        'type': type,
        'userId': user?.uid ?? 'anonymous',
        'version': appVersion,
        'device': deviceInfo.model ?? 'unknown',
        'os': Platform.operatingSystem,
        'ts': FieldValue.serverTimestamp(),
      };
      if (extra != null) data.addAll(extra);
      await FirebaseFirestore.instance.collection(_collection).add(data);
    } catch (_) {
      // silent fail - pelacakan tidak boleh ganggu app
    }
  }

  /// Event: tab dibuka
  static Future<void> trackTab(String tab) => track('tab_open', {'tab': tab});

  /// Event: scan selesai (jumlah file hanya, tidak ada nama/path)
  static Future<void> trackScan(int count) =>
      track('scan_complete', {'count': count});

  /// Event: guard di-toggle
  static Future<void> trackGuard(bool on) =>
      track(on ? 'guard_on' : 'guard_off');
}
