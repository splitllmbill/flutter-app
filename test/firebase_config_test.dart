import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:splitllm/core/services/auth_service.dart';
import 'package:splitllm/core/services/firebase_config.dart';

void main() {
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  test('Android uses the registered Android Firebase app, not the web app ID', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    dotenv.testLoad(fileInput: '''
FIREBASE_API_KEY=public-test-api-key
FIREBASE_PROJECT_ID=splitllm-test
FIREBASE_MESSAGING_SENDER_ID=1234
FIREBASE_WEB_APP_ID=1:1234:web:test
FIREBASE_ANDROID_APP_ID=1:1234:android:test
''');
    final options = firebaseOptions();
    expect(options.projectId, 'splitllm-test');
    expect(options.appId, '1:1234:android:test');
  });

  test('incomplete Firebase settings fail with the missing public key name', () {
    dotenv.testLoad(fileInput: '');
    expect(firebaseOptions, throwsA(isA<StateError>()));
  });

  test('a widget test without a Firebase app remains signed out', () {
    final auth = AuthService();
    expect(auth.currentUser, isNull);
    expect(auth.isLoggedIn, isFalse);
  });
}
