# Mobile app TODOs

Everything outstanding between here and a **Google Play** launch, plus the
iOS/App Store work that is **deferred pending funding**.

Companion docs: `DISTRIBUTION.md` (how builds ship), `STORE_LISTING.md` (listing
copy, data-safety answers, asset specs). This file is the running checklist;
those two are the reference material.

Status legend: **[blocker]** must be done to publish · **[should]** do before
public rollout · **[later]** post-launch.

---

## 1. Carried over from the invites work (2026-08-04)

- [ ] **[blocker] Land the invite/membership branch.** Both repos (`backend/`,
      `flutter-app/`) have the friend picker, name-only placeholder members,
      group join links and placeholder-claiming uncommitted on `main`. Backend
      114 tests / Flutter 39 tests green, 0 analyzer errors. Nothing ships until
      this is committed, pushed and deployed — the app and API changed together
      (new `/db/join/*` and `/db/event/{id}/invite` routes), so a partial deploy
      breaks the invite flow.
- [ ] **[should] Wire invite links as native deep links.** `/join/<code>` and
      `/i/<code>` currently open the **web** app even on a phone that has the
      app installed. Fixing it means Android App Links (`assetlinks.json` on
      splitllm.com + an `https` intent-filter) and iOS Universal Links
      (`apple-app-site-association` + associated domains).
      **Careful:** `flutter_deeplinking_enabled` is deliberately `false` in
      `AndroidManifest.xml` because `supabase_flutter`/`app_links` owns the
      `com.splitllm.app://` scheme for OAuth and password-reset callbacks.
      Turning Flutter's deep linking on naively will make the router and
      Supabase fight over those URLs. The fix is to handle `https` links through
      the same `app_links` listener Supabase already uses, and route them
      manually — not to flip the flag.

---

## 2. Signing & build — Play blockers

- [ ] **[blocker] Create the upload keystore.** `android/key.properties` does
      not exist, so release builds fall back to the **debug** key
      (`android/app/build.gradle.kts` picks the debug config when the file is
      missing). Play rejects debug-signed uploads. Copy
      `android/key.properties.example`, generate a keystore, and **back it up
      off-machine** — losing it means losing the ability to update the app
      (unless enrolled in Play App Signing, which is worth enabling at first
      upload).
- [ ] **[blocker] Build an AAB, not an APK:** `flutter build appbundle --release`.
      The APK path in `DISTRIBUTION.md` is for direct/GitHub-release installs.
- [ ] **[blocker] Bump `version:` in `pubspec.yaml`** for every upload (still at
      `1.0.0+1`). Play rejects a build number it has already seen.
- [ ] **[should] Confirm the target SDK meets Play's current minimum.** The
      build inherits `flutter.targetSdkVersion`, so it moves with the Flutter
      toolchain rather than being pinned — check what the installed SDK actually
      resolves to against Play's requirement for new apps before uploading.

---

## 3. Backend & infrastructure — must be live before launch

- [ ] **[blocker] Turn on transactional email in production.** `ibm/secrets.env`
      has `ZEPTOMAIL_ENABLED=false` and no `ZEPTOMAIL_TOKEN`, so invite,
      settle-up and card-reminder mail is composed, logged, and never sent.
      Invite-by-email is now a headline path into a group — shipping with it
      silently dead is worse than not having it. Requires editing
      `ibm/secrets.env` and running `./ibm/deploy.sh` (CI cannot, by design).
- [ ] **[blocker] `https://splitllm.com/privacy` and `/terms` must resolve.**
      Play requires a reachable privacy-policy URL, and `STORE_LISTING.md` names
      both. They are public routes in the web app, so this is a DNS/deploy task,
      not a code one.
- [ ] **[blocker] Supabase → Auth → URL Configuration:** add
      `com.splitllm.app://login-callback` and `com.splitllm.app://reset-password`.
      Password reset and OAuth are broken on device without them.
- [ ] **[blocker] Set `SUPABASE_SERVICE_ROLE_KEY` on the API** so "Delete
      Account" also removes the auth record. Play's data-deletion declaration
      says deletion is complete; without this key it isn't.
- [ ] **[should] Verify the `/version` update endpoint points at a real
      download URL** before the first release, so the in-app "update available"
      prompt doesn't send users to a 404. See `DISTRIBUTION.md` §1.

---

## 4. Store listing — Play

- [ ] **[blocker] Demo account for reviewers.** Signup is invite-gated, so a
      reviewer cannot self-register. Two options now that group links exist:
      create a demo user and put its credentials in the testing instructions
      (simplest), **or** hand them a long-lived invite link — but a link is
      revocable and rotates, so the account is safer. Note the invite gate
      explicitly in the review notes either way.
- [ ] **[blocker] Screenshots + feature graphic.** Feature graphic 1024×500;
      at least 2 phone screenshots at 9:16. Suggested flow in `STORE_LISTING.md`:
      dashboard → receipt scan → split editor → settle-up QR → friends balances.
      Worth adding a **group invite link** shot now that it exists.
- [ ] **[blocker] Data safety form** — answers are already drafted in
      `STORE_LISTING.md`; they just need entering. Re-check the "users can
      interact" question: group join links mean people can now be invited by
      link, not only by code.
- [ ] **[blocker] Account-deletion URL** for the Play form:
      `https://splitllm.com/user-account`, plus the support email.
- [ ] **[should] Content rating questionnaire** (IARC) — expect Everyone/4+.
- [ ] **[should] Start on the internal testing track**, promote
      internal → closed → production. Fastest review, and the first upload is
      where signing surprises surface.

---

## 5. Pre-launch quality pass

- [ ] **[should] Test the whole invite flow on a real device**, signed out:
      open a group link → sign up → land back on the group → claim a placeholder
      → verify the balances transferred. This path is new and crosses auth,
      routing and a destructive merge.
- [ ] **[should] Test on a physical Android device**, not just web/emulator —
      receipt camera capture, UPI hand-off to a payment app, and the QR screens
      all behave differently on device.
- [ ] **[should] Check the app against a small screen and large system font.**
      The member list and join screen are new layouts.
- [ ] **[later] Crash reporting.** There is none. Sentry or Crashlytics before
      a public rollout means the first bad release is visible rather than
      inferred from support email.
- [ ] **[later] Shorebird code push** (`DISTRIBUTION.md` §3) — lets a Dart-only
      fix reach installed apps without a store round-trip. Free tier covers a
      small userbase. Worth setting up *before* the release it would rescue.
- [ ] **[later] Play's native in-app update prompt** (`in_app_update` package)
      as a complement to the built-in `/version` check.

---

## 6. iOS / App Store — **deferred pending funding**

Blocked on the **Apple Developer Program, $99/yr**. Nothing here is a code
problem; the app already builds for iOS and the plist keys are in place
(`ITSAppUsesNonExemptEncryption`, camera and photo-library usage strings).

Deferred until funded:

- [ ] Apple Developer Program enrolment ($99/yr) — gates everything below.
- [ ] TestFlight distribution and external tester invites.
- [ ] App Store listing: 6.9" iPhone screenshots (mandatory), 13" iPad set if
      iPad is enabled, subtitle and keywords (drafted in `STORE_LISTING.md`).
- [ ] Privacy nutrition labels (same answers as Play's data safety).
- [ ] iOS Universal Links for invite links (§1) — same associated-domains work.
- [ ] Confirm the `com.splitllm.app` bundle id is actually available; the
      placeholder may be taken.
- [ ] `shorebird release ios` if code push is adopted.

**Free in the meantime:** on-device testing via personal-Apple-ID signing in
Xcode (unique bundle id, 7-day expiry, max 3 sideloaded apps), and the iOS
Simulator — which needs **full Xcode plus an iOS runtime**; this machine
currently has Command Line Tools only.
