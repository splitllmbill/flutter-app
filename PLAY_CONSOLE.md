# First internal Play test

Prepared 28 December 2026. Internal testing is the goal this week. This guide
does not claim a Play Console upload, live Cloudflare cutover or device test.

## Before Play Console

1. Deploy and accept the Cloudflare API (`backend/cloudflare/README.md`).
   Set Flutter repository variable `API_BASE_URL=https://api.splitllm.com`.
   Set public Firebase client variables from `.env.example` and
   `GOOGLE_SIGN_IN_SETUP.md`; Admin credentials belong only on the API.
2. Create an upload keystore with `keytool` (example command in
   `android/key.properties.example`). Use a password manager for its passwords;
   back up the key off-machine. Reuse any established upload key if one exists.
3. In GitHub → Settings → Secrets and variables → Actions, add:
   `ANDROID_UPLOAD_KEYSTORE_BASE64` (base64 bytes of the JKS),
   `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_PASSWORD`, `ANDROID_KEY_ALIAS`.
   Use the `play-internal` environment for tighter control if desired.
   Do not share key material in issues, PRs or chat.
4. Run Actions → **Build signed Play internal bundle** on the release branch,
   with an unused build number higher than all previous Play uploads. Default
   is 2; source version is 1.0.2. Download its `.aab` artifact. The workflow
   checks config, API readiness, Flutter analysis/tests and bundle signing.

## Play Console actions

1. Finish developer account identity/contact/device verification requested by
   your account. Create **SplitLLM**, default language English, app, free.
   Confirm package `com.splitllm.app` and enable Play App Signing on upload.
2. Test and release → Testing → **Internal testing** → Create release.
   Upload `app-release.aab`. Resolve Console errors; confirm the manifest
   targets API 36 or higher. Internal tests support up to 100 testers.
3. Add release notes describing the core group/expense test scope and known
   limitations (invite links open web; PayPal and bot not part of this test).
4. Add tester email addresses or a Google Group. Save/review the release and
   roll it out to internal testing. Share the opt-in link; testers must use
   an allowed Google account. Confirm installation from Play, not an old APK.
5. In App integrity, copy **app-signing** SHA-1/SHA-256 fingerprints. Configure
   the Firebase Android app and Google OAuth with the Play signing certificate
   as well as your local upload/debug certificate. Test Google sign-in from the Play install.
6. Provide an active demo account/invite instructions anywhere reviewer access
   is requested. Complete whatever app setup/content declarations the Console
   requires; full public listing setup is needed before closed/public rollout.

Prepare the next track in parallel: screenshots, feature graphic, privacy URL
`https://splitllm.com/privacy`, support email, content rating, target audience,
ads declaration, app access, financial-features declaration as applicable,
Data safety and deletion URL `https://splitllm.com/delete-account`.
The store draft is a starting point; verify every answer against live features.

## Tester acceptance

- [ ] Clean Play install/start; login, logout, Google sign-in and password reset.
- [ ] Invite/new signup; group join and placeholder claim preserve balances.
- [ ] Create/edit/delete expenses; unequal/equal split totals and rounding.
- [ ] Receipt camera and text parsing; inspect before saving.
- [ ] UPI app handoff; pending settlement and creditor confirmation.
- [ ] Personal expenses, import and recurring expense smoke checks.
- [ ] Small Android screen, keyboard, back button and large system font.
- [ ] Delete a disposable account; verify Firebase and personal data removal.
- [ ] Verify privacy/deletion pages and receipt of a support/deletion email.

Debug-signed sideload installs may need uninstalling before a Play-signed app
can install. This removes local app state, so use disposable test accounts.

## Closed test / production

For personal accounts created after 13 November 2023: at least 12 testers
continuously opted in to CLOSED testing for 14 days, then apply for production
access. Internal testing does not count. Check the account's actual Console
requirements; do not promise a production date before its eligibility is known.

References:
- https://support.google.com/googleplay/android-developer/answer/9845334
- https://support.google.com/googleplay/android-developer/answer/14151465
- https://support.google.com/googleplay/android-developer/answer/11926878

For a pre-merge signed AAB, the existing **Build Android APK** workflow also
supports build_type=appbundle on the release branch and restores the same
upload key. It builds without contacting the API; this does not establish
backend readiness or authorize publishing to testers.

## Configuration completed on 28 December 2026

- [x] Firebase project `splitllm-4a722` web/Android config verified; Google and
  email/password providers enabled and authorized domains checked.
- [x] Public Android/web configuration synchronized to GitHub Actions variables.
- [x] Upload key generated, encrypted signing secrets added to GitHub Actions,
  and its SHA-1/SHA-256 certificates registered in Firebase.
- [x] Backend Firebase Admin credentials configured locally and verified against
  Google APIs without connecting to MongoDB.
- [ ] Back up the upload keystore and passwords off-machine.
- [ ] Deploy/accept the API and run real-device tests after database access is
  authorized. No MongoDB connections or modifications are part of this setup.
- [ ] Register the separate Play app-signing certificate after Play enrollment.

Private local signing material is gitignored. Never commit it or attach it to a PR.
