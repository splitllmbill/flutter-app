# Deferred Google sign-in and Supabase setup

Google sign-in is scaffolded in the Flutter authentication service, but it is
not shipped yet: the login screen currently has `_enableGoogleSignIn = false`.
Complete this checklist before enabling the button.

## Cost

Basic Google sign-in using only `openid`, `email`, and `profile` does not require
a paid Google Cloud account or a billing account. Supabase also supports social
OAuth on its Free plan (subject to that plan's current limits). Costs can arise
if the project later enables billable Google APIs, requests restricted scopes
that require additional assessment, or exceeds the selected Supabase plan.

## 1. Prepare the public app pages

- Make `https://splitllm.com` publicly reachable.
- Make `https://splitllm.com/privacy` and `https://splitllm.com/terms` publicly
  reachable and ensure the content matches the app.
- Keep `support@splitllm.com` working.
- Be ready to verify ownership of `splitllm.com` if Google requests it.

## 2. Configure Google Auth Platform

1. Create or select a Google Cloud project. Billing is not needed for this
   basic OAuth-only setup.
2. In **Google Auth Platform -> Branding**, set the app name to SplitLLM,
   provide the support email, homepage, privacy-policy URL, terms URL, and add
   `splitllm.com` as an authorized domain.
3. Set the audience to **External**. Keep the app in testing and add test users
   while validating it; publish it when production-ready.
4. Request only the basic OpenID Connect scopes: `openid`, `email`, `profile`.
5. Create an OAuth client of type **Web application** for Supabase.
6. Add this Google authorized redirect URI:

   ```text
   https://jolggtuiatbxrjomfbxl.supabase.co/auth/v1/callback
   ```

7. Add the production web origin `https://splitllm.com` under authorized
   JavaScript origins. Add a local web origin only if it is required for the
   local test workflow.
8. Copy the Google Client ID and Client Secret. Never put the secret in Flutter.

Google's basic sign-in scopes are non-sensitive, so sensitive/restricted-scope
verification is not expected for this configuration. Google may still require
the normal branding, domain, audience, and publishing setup.

Official references: [Google Auth Platform overview](https://support.google.com/cloud/answer/15548748),
[OpenID Connect](https://developers.google.com/identity/openid-connect/openid-connect),
and [OAuth verification](https://support.google.com/cloud/answer/13463073).

## 3. Configure Supabase Auth

In the Supabase dashboard for the SplitLLM project:

1. Open **Authentication -> Providers -> Google**.
2. Enable Google and paste the Google Client ID and Client Secret.
3. Open **Authentication -> URL Configuration**.
4. Set the Site URL to `https://splitllm.com`.
5. Add the redirect URLs used by the app:

   ```text
   https://splitllm.com/login
   com.splitllm.app://login-callback
   ```

6. Add the exact local development callback URL(s) used during testing. Avoid a
   broad production wildcard when exact URLs are known.

Official references: [Supabase Google login](https://supabase.com/docs/guides/auth/social-login/auth-google),
[redirect URLs](https://supabase.com/docs/guides/auth/redirect-urls), and
[pricing](https://supabase.com/pricing).

## Dashboard versus CLI

The repository does not currently contain `supabase/config.toml`, and the
Supabase CLI was not installed when this note was written. The dashboard is the
shortest one-time setup path.

Supabase Auth settings can later be managed as configuration-as-code by
installing the CLI, running `supabase init`, linking the project, declaring the
auth/provider settings in `supabase/config.toml`, and using `supabase config
push`. Keep the Google secret in a supported environment-variable substitution,
not in Git. Google Cloud's OAuth client and consent/branding setup is still a
separate Google-side task; it is normally simplest to do that in Google Cloud
Console.

## 4. Finish and test the app integration

- Preserve a pending invite code before leaving the app for Google and redeem
  it after the OAuth callback. This handoff is not yet implemented.
- Change `_enableGoogleSignIn` in `login_screen.dart` only after provider setup
  is complete.
- Test a new account, existing account, invited signup, cancelled consent, and
  duplicate-email/account-linking behavior.
- Test both web and `com.splitllm.app://login-callback` on Android and iOS.
- Confirm the backend creates or finds the application user after the Supabase
  session is established.
