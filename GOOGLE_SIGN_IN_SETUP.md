# Firebase Google sign-in setup

SplitLLM follows the client/server pattern in `sivab193/movies-tracker`, adapted
for Flutter web and Android. Use a dedicated SplitLLM Firebase project. No
reference-app credentials or users are copied.

1. Enable **Google** and **Email/Password** in Firebase Authentication. Set the
   support email. Register a web app and Android app (`com.splitllm.app`).
2. Add splitllm.com, www.splitllm.com and splitllm.pages.dev to authorized domains.
   Web uses Firebase Google popup sign-in with the project's authDomain.
3. Register debug, upload and Play app-signing SHA-1/SHA-256 fingerprints on the
   Android Firebase app. The certificate Play uses is the one internal testers
   receive; an upload-key fingerprint alone does not cover it.
4. Set Flutter GitHub public variables, also listed in `.env.example`:
   FIREBASE_API_KEY (web), FIREBASE_ANDROID_API_KEY (Android),
   FIREBASE_PROJECT_ID, FIREBASE_AUTH_DOMAIN,
   FIREBASE_MESSAGING_SENDER_ID, FIREBASE_WEB_APP_ID, FIREBASE_ANDROID_APP_ID,
   optional FIREBASE_STORAGE_BUCKET, and GOOGLE_WEB_CLIENT_ID. Native Google
   sign-in uses the Web OAuth client ID as serverClientId. Do not use an Android
   OAuth client ID for that value. No Google client secret ships in the app.
5. Set backend FIREBASE_PROJECT_ID and the private FIREBASE_SERVICE_ACCOUNT_KEY
   Worker secret. The backend verifies Firebase ID tokens; client settings are
   public and the Admin key stays server-side.
6. Test Google login from both the hosted website and the Play-installed app;
   test cancellation, email/password verification and password reset as well.

Firebase options are passed explicitly from the bundled public `.env`, so the
Android build does not require google-services.json or its Gradle plugin.
The signed AAB/web workflows fail when required public configuration is absent.
PR build validation can use compile-only placeholders; that does not test login.

Existing users must retain their original auth UIDs in Firebase before cutover.
See the backend `FIREBASE_SETUP.md` and UID-preserving import helper. Do not
merge live accounts automatically by email. QR/device login is preserved;
the former six-digit email OTP choice is removed.

For deferred iOS, configure FIREBASE_IOS_APP_ID and GOOGLE_IOS_CLIENT_ID and set
Xcode GOOGLE_REVERSED_CLIENT_ID for the Info.plist callback URL scheme.

Reference: https://firebase.google.com/docs/auth/flutter/federated-auth

Use the Android API key from the registered Android app config if it differs
from the web key. The per-platform key overrides the shared key.
