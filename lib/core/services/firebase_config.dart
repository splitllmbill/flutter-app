import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import '../constants/constants.dart';

/// Public per-platform Firebase app settings. No service-account key belongs here.
FirebaseOptions firebaseOptions() {
  final platform = kIsWeb ? 'WEB' : defaultTargetPlatform == TargetPlatform.iOS ? 'IOS' : 'ANDROID';
  String requireValue(String key) {
    final value = AppConstants.firebaseValue(key);
    if (value.isEmpty || value.startsWith('YOUR_')) throw StateError('Configure $key before starting SplitLLM.');
    return value;
  }
  return FirebaseOptions(
    apiKey: AppConstants.firebaseValue('FIREBASE_${platform}_API_KEY').isNotEmpty
        ? AppConstants.firebaseValue('FIREBASE_${platform}_API_KEY')
        : requireValue('FIREBASE_API_KEY'),
    appId: requireValue('FIREBASE_${platform}_APP_ID'),
    messagingSenderId: requireValue('FIREBASE_MESSAGING_SENDER_ID'),
    projectId: requireValue('FIREBASE_PROJECT_ID'),
    authDomain: AppConstants.firebaseValue('FIREBASE_AUTH_DOMAIN'),
    storageBucket: AppConstants.firebaseValue('FIREBASE_STORAGE_BUCKET'),
    iosBundleId: platform == 'IOS' ? 'com.splitllm.app' : null,
  );
}
