# Android internal-test launch checklist

Updated 28 December 2026. Target: internal testing this week. A checked source
item means implemented in this branch, not deployed or accepted on a device.

## Prepared in source

- [x] Signed Play AAB workflow: `.github/workflows/play-internal.yml`.
- [x] Release builds fail when signing is missing; debug signing requires an
      explicit APK-only opt-in. AABs cannot use the debug fallback.
- [x] Target/compile SDK floor API 36; version 1.0.2+2, build code overridable.
- [x] Public no-login `/delete-account` instructions and corrected Data safety draft.
- [x] Cloudflare backend deployment/cron source; old provider scripts/CI removed.
- [x] Web remains on Cloudflare Pages; no website rewrite is needed.
- [x] Telegram webhook/container hosting prepared, disabled pending API/linking.
- [x] Invite/group-membership code is already on upstream main; the old
      August note about uncommitted work is obsolete.

## Must pass before uploading the internal build

- [ ] Review and merge the release and API migration branches after CI passes.
- [ ] Cloudflare Workers Paid available; provision API Worker/container secrets.
- [ ] Deploy API; verify `/ready` on `https://api.splitllm.com` with Mongo connected.
- [ ] Validate existing data, expense writes, scheduled reminders and recurring
      postings on Cloudflare. Follow backend `cloudflare/README.md`.
- [ ] Set Flutter repo variables API_BASE_URL, Firebase client settings from `.env.example`;
      rebuild Pages and Android using the verified Cloudflare URL.
- [ ] Create/reuse and privately back up an upload key; configure four GitHub
      signing secrets in `PLAY_CONSOLE.md`. Confirm unused version code.
- [ ] Run signed AAB workflow; verify output signature and effective target SDK.
- [ ] Firebase Google/Email providers, authorized web domains and Android
      signing fingerprints configured; confirm selected project/app IDs match.
- [ ] Set FIREBASE_PROJECT_ID and FIREBASE_SERVICE_ACCOUNT_KEY on the API.
      Test full auth/application deletion, including provider-failure handling.
- [ ] Import/validate existing auth users with preserved UIDs before cutover;
      prove that existing Mongo groups/balances/roles resolve to the same user.
- [ ] Verify email provider credentials AND DB-backed emailEnabled/provider
      settings. Confirm a real invite and reset email arrive.
- [ ] Verify text/receipt AI credentials and DB flags; do not promise a scan
      feature that is disabled in production.
- [ ] Validate support@splitllm.com receives mail and handles deletion requests.
- [ ] Physical Android smoke test: install/start/auth, core expense splits,
      camera, UPI handoff, invites, group claim, keyboard and large fonts.
- [ ] Complete Play Console account setup and internal tester list; upload AAB
      and share opt-in link using `PLAY_CONSOLE.md`.
- [ ] Repeat auth/camera/UPI smoke tests on the actual Play-signed install.

## Before closed testing / public rollout

- [ ] Public privacy/terms/delete-account URLs load in an unauthenticated browser.
- [ ] Screenshots (at least two phones), feature graphic 1024×500 and listing.
- [ ] Demo reviewer account plus invite-gate instructions.
- [ ] Complete app-access, content rating, audience, ads, Data safety and any
      applicable financial-feature declarations. Recheck actual data flows.
- [ ] Ensure privacy processor list matches the deployed hosting/AI/email setup.
- [ ] Set `/version` to a real Play update URL; avoid blocking testers on a URL
      unavailable to their account/track.
- [ ] Native invite links currently open web. Disclose this limitation; App Links
      can follow without changing Firebase native auth handling.
- [ ] Crash reporting and support process for tester feedback.
- [ ] If required by the developer account: closed test with 12 continuously
      opted-in testers for 14 days, then apply for production access. Internal
      testing does not count. Verify eligibility in the actual Console.

## Hosting retirement

- [ ] After Cloudflare acceptance and rebuilt-client verification, delete the
      old cloud app/images/schedules, revoke its service credentials and remove
      its GitHub secret. Confirm billing has stopped. Source removal is not
      cloud-resource deletion; do not retire the live host before cutover passes.
- [ ] Check repo variables, Telegram webhook and installed older APKs for old URLs.

## Deferred / independent

- PayPal: backend-only, mocked verification; mobile UI and live sandbox checks
  are missing. Excluded from the first Android test.
- Telegram: missing `/api/bot/*` backend contracts, verified account linking and
  durable write idempotency. Cloudflare hosting alone does not make it usable.
- iOS: Apple program enrollment, signing, TestFlight and store assets.
- Database/auth migration to Cloudflare is not part of hosting migration;
  MongoDB Atlas and Firebase Auth remain. OpenRouter and mail remain external providers.
