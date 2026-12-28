import 'package:flutter/foundation.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:google_sign_in/google_sign_in.dart';
import '../constants/constants.dart';

class AppUser {
  final String uid;
  final String email;
  final String? displayName;
  AppUser({required this.uid, required this.email, this.displayName});
  factory AppUser.fromFirebaseUser(User user) => AppUser(
    uid: user.uid, email: user.email ?? '', displayName: user.displayName,
  );
}

class SignUpResult {
  final bool requiresEmailConfirmation;
  const SignUpResult({required this.requiresEmailConfirmation});
}

/// Firebase Authentication: email/password, Google and QR custom-token login.
class AuthService {
  static Future<void>? _googleInitialization;
  bool get _initialized => Firebase.apps.isNotEmpty;
  FirebaseAuth get _auth => FirebaseAuth.instance;

  Stream<AppUser?> get authStateChanges => !_initialized
      ? Stream.value(null)
      : _auth.idTokenChanges().map((user) => user != null && user.emailVerified
          ? AppUser.fromFirebaseUser(user) : null);

  AppUser? get currentUser {
    if (!_initialized) return null;
    final user = _auth.currentUser;
    return user != null && user.emailVerified ? AppUser.fromFirebaseUser(user) : null;
  }
  bool get isLoggedIn => currentUser != null;

  Future<String?> getIdToken({bool forceRefresh = false}) async {
    if (currentUser == null) return null;
    return _auth.currentUser!.getIdToken(forceRefresh);
  }

  Future<UserCredential> signInWithEmail({required String email, required String password}) async {
    final result = await _auth.signInWithEmailAndPassword(email: email, password: password);
    if (result.user?.emailVerified != true) {
      try {
        await result.user?.sendEmailVerification();
      } finally {
        await _auth.signOut();
      }
      throw FirebaseAuthException(code: 'email-not-verified',
          message: 'Open the verification email before signing in.');
    }
    return result;
  }

  Future<SignUpResult> signUpWithEmail({required String email,
      required String password, String? displayName}) async {
    final result = await _auth.createUserWithEmailAndPassword(email: email, password: password);
    try {
      if (displayName != null) await result.user!.updateDisplayName(displayName);
      await result.user!.sendEmailVerification();
    } finally {
      await _auth.signOut();
    }
    return const SignUpResult(requiresEmailConfirmation: true);
  }

  Future<bool> signInWithGoogle() async {
    if (kIsWeb) {
      final provider = GoogleAuthProvider()..setCustomParameters({'prompt': 'select_account'});
      try {
        await _auth.signInWithPopup(provider);
        return true;
      } on FirebaseAuthException catch (error) {
        if (error.code == 'popup-closed-by-user' || error.code == 'cancelled-popup-request') return false;
        rethrow;
      }
    }
    final clientId = AppConstants.googleWebClientId;
    if (clientId.isEmpty) throw StateError('Configure GOOGLE_WEB_CLIENT_ID for Google sign-in.');
    _googleInitialization ??= GoogleSignIn.instance.initialize(
      serverClientId: clientId,
      clientId: defaultTargetPlatform == TargetPlatform.iOS ? AppConstants.googleIosClientId : null,
    );
    await _googleInitialization;
    try {
      final account = await GoogleSignIn.instance.authenticate();
      final credential = GoogleAuthProvider.credential(idToken: account.authentication.idToken);
      await _auth.signInWithCredential(credential);
      return true;
    } on GoogleSignInException catch (error) {
      if (error.code == GoogleSignInExceptionCode.canceled) return false;
      rethrow;
    }
  }

  Future<UserCredential> verifyDeviceToken(String customToken) =>
      _auth.signInWithCustomToken(customToken);

  Future<void> sendPasswordResetEmail(String email) => _auth.sendPasswordResetEmail(email: email);
  Future<void> updatePassword(String password) async => _auth.currentUser!.updatePassword(password);
  Future<void> updateDisplayName(String name) async {
    await _auth.currentUser!.updateDisplayName(name);
    await _auth.currentUser!.getIdToken(true);
  }
  Future<void> signOut() async {
    await _auth.signOut();
    if (!kIsWeb && _googleInitialization != null) {
      await GoogleSignIn.instance.signOut();
    }
  }
}
