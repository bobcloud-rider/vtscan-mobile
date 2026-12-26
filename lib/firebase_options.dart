import 'dart:io';
import 'package:firebase_core/firebase_core.dart';

// ============================================================
// Firebase options - diisi manual dari google-services.json
// Project: vtscan-mobile
// ============================================================

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (Platform.isAndroid) {
      return android;
    }
    throw UnsupportedError('Platform tidak didukung');
  }

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyDIscXaZ8Pp2Xmvc0YDCmaCOzDrXXnPSWk',
    appId: '1:684513717622:android:5ab2b5428bb8e8bfc4de57',
    projectId: 'vtscan-mobile',
    messagingSenderId: '684513717622',
    storageBucket: 'vtscan-mobile.firebasestorage.app',
  );
}
