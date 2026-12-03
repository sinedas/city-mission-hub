# Google Sign-In: Cancel Reported as Error, Sign-Out Keeps Google Account

**Feature Branch**: `012-google-signin-problem`
**Created**: 2026-11-08
**Status**: Done — released in prod2: cancel handled as `{ type: 'cancelled' }` (`hooks/useGoogleAuth.ts:215`), sign-out also signs out of Google (`revokeAccess` + `signOut`, `:303`, `:312`). The unit tests were written but never run. (status updated 2026-12-03)
**Priority**: Medium
**Input**: Sentry issue 90634786 ("ID token not received from Google Sign-In", app 1.0.54 build 154, Android 11, OnePlus 8 Pro), see [signing_problem.log](./signing_problem.log). Follow-up: "after signing in once with an account, the next sign-in happens without asking; sometimes I want to test with another user."

Platform scope: Android only. iOS uses Apple Sign-In and does not configure Google Sign-In (`hooks/useGoogleAuth.ts` configure effect).

---

## 1. User Stories

As a **player on Android**, when I **close the Google account picker**, I want **the app to treat it as a normal cancel**, so that **nothing breaks and no error is recorded**.

As a **player on Android**, after I **sign out**, I want **the next sign-in to ask which Google account to use**, so that **I (or someone else on the same phone) can pick a different account**.

As a **player deleting my account**, I want **the app to drop its Google access as well**, so that **nothing remains linked to the deleted account on the device**.

As the **developer**, I want **Sentry to show only real sign-in failures**, so that **actual problems are not hidden among user cancels**.

---

## 2. Problem 1: Cancel Reported as "ID token not received"

**Verified cause (2026-11-08):**

| Step | Behaviour | Source |
|------|-----------|--------|
| 1 | Library `@react-native-google-signin/google-signin` is 16.1.1. Since v13, `GoogleSignin.signIn()` does not throw on cancel. The native `SIGN_IN_CANCELLED` rejection is turned into a resolved `{ type: 'cancelled', data: null }` | `node_modules/@react-native-google-signin/google-signin/src/signIn/GoogleSignin.ts#signIn()`, `src/translateNativeRejection.ts#translateCancellationError()`, `src/constants.ts#cancelledResult` |
| 2 | Our code reads `userInfo.data?.idToken` without checking `type`. On cancel `data` is `null`, so `idToken` is `undefined` | `city-alert/hooks/useGoogleAuth.ts#signInWithGoogle()` |
| 3 | The `!idToken` branch logs an error and sends `captureMessage('ID token not received from Google Sign-In', 'error', { auth_status: 'no_id_token' })` and returns `error: 'Failed to get ID token from Google'` | same |
| 4 | The `catch` branch for `statusCodes.SIGN_IN_CANCELLED` is no longer reached by `signIn()` | same |

**Evidence in the Sentry event:** breadcrumbs show `SignInHubActivity` (Google account picker) opening, the app returning to `MainActivity`, and no sign-in after that. Real Android failures (`DEVELOPER_ERROR` 10, network 7, etc.) are rejected by native code (`RNGoogleSigninModule.java#handleSignInTaskResult()`) and would arrive in `catch` with `auth_status: exception`, not `no_id_token`. A successful sign-in always carries `idToken` because `webClientId` is configured.

**User impact:** none visible. The callers (`app/index.tsx`, `app/challenges/index.tsx`, `app/challenge/[id].tsx`, `app/subscription.tsx`) compare `error` with `'User cancelled'`. The wrong error string only triggers an extra local `log.error`.

**Monitoring impact:** every cancel becomes a Sentry error, which hides a real `no_id_token` case.

## 3. Problem 2: Sign-Out Does Not Sign Out of Google

**Verified cause (2026-11-08):**

| Step | Behaviour | Source |
|------|-----------|--------|
| 1 | The "Sign out" button calls `onSignOut`, which runs `useAuthStore.logout()` only | `city-alert/app/challenges/index.tsx` (`UserInfoDrawer` `onSignOut`), `city-alert/store/useAuthStore.ts#logout()` |
| 2 | `logout()` clears our JWT and user, but `GoogleSignin.signOut()` / `revokeAccess()` are not called anywhere in the app | `grep -rn "signOut\|revokeAccess" city-alert/{app,hooks,store,services,utils}` |
| 3 | The Google client on the device keeps the last signed-in account. The next `GoogleSignin.signIn()` returns that account straight away without showing the account picker | Google Sign-In for Android behaviour (`GoogleSignIn.getLastSignedInAccount` stays set) |
| 4 | Account deletion has the same gap: after `deleteAccount()` succeeds only `logout()` runs | `city-alert/app/challenges/index.tsx` (`onDeleteAccount`) |

**Impact:** a signed-out player cannot pick another Google account without clearing app data. On a shared phone the next person is silently signed in as the previous player. Testing with several accounts is blocked.

---

## 4. Requirements

### Functional

| ID | Requirement |
|----|-------------|
| FR-001 | When `GoogleSignin.signIn()` resolves with `type === 'cancelled'`, `signInWithGoogle()` returns `{ success: false, error: 'User cancelled' }`, logs at `info`, and sends nothing to Sentry |
| FR-002 | When `signIn()` resolves with `type === 'success'` but without `idToken`, the existing `no_id_token` error and Sentry message stay as they are (real anomaly) |
| FR-003 | `useGoogleAuth()` exposes `signOutFromGoogle({ revoke?: boolean })`. On Android with the Google module available it calls `GoogleSignin.signOut()`, or `GoogleSignin.revokeAccess()` when `revoke` is true |
| FR-004 | If `revokeAccess()` fails, `signOutFromGoogle` falls back to `signOut()` so the account picker still appears next time |
| FR-005 | `signOutFromGoogle` never throws and never blocks our own sign-out. Failures are logged at `warn` and not sent to Sentry (a missing Google session is a normal case) |
| FR-006 | `signOutFromGoogle` does nothing on iOS, in Expo Go / mock auth, and when the Google module is not available |
| FR-007 | "Sign out" in the user drawer calls `signOutFromGoogle()` before `logout()` |
| FR-008 | After a successful account deletion the app calls `signOutFromGoogle({ revoke: true })` before `logout()` |

### Out of scope

- OUT-OF-SCOPE: migrating to the Credential Manager API (`GoogleOneTapSignIn`) - Reason: the classic API works and is what this release ships - Will be addressed in: separate spec if Google deprecates the classic flow.
- OUT-OF-SCOPE: an "account picker every time" option without signing out - Reason: signing out properly covers the testing need - Will be addressed in: not planned.
- OUT-OF-SCOPE: players already signed out on old builds - Reason: their Google session stays until they sign in and out again on the fixed build (or clear app data) - Will be addressed in: no action needed.

---

## 5. Acceptance Criteria

| ID | Given / When / Then | Covered by |
|----|---------------------|------------|
| AC-001 | Given Android, when the user closes the Google account picker, then no Sentry event is sent and the result is `'User cancelled'` | `__tests__/unit/hooks/useGoogleAuth.test.tsx` |
| AC-002 | Given a success response without `idToken`, then the `no_id_token` Sentry message is still sent | same |
| AC-003 | Given a success response with `idToken`, then `/v1/auth/google` is called and the auth store is filled | same |
| AC-004 | `signOutFromGoogle()` calls `GoogleSignin.signOut()` on Android | same |
| AC-005 | `signOutFromGoogle({ revoke: true })` calls `revokeAccess()`, and falls back to `signOut()` if it fails | same |
| AC-006 | `signOutFromGoogle()` resolves (does not throw) when the native call fails | same |
| AC-007 | `signOutFromGoogle()` does nothing on iOS | same |
| AC-008 | Manual (device): sign in with account A, sign out, tap sign in → account picker is shown; choose account B → signed in as B | manual |
| AC-009 | Manual (device): delete account → tap sign in → account picker is shown | manual |

---

## 6. Changed Files

| File | Change |
|------|--------|
| `city-alert/hooks/useGoogleAuth.ts` | Handle `cancelled` response; add `signOutFromGoogle` |
| `city-alert/app/challenges/index.tsx` | Call `signOutFromGoogle` on sign-out and after account deletion |
| `city-alert/__tests__/unit/hooks/useGoogleAuth.test.tsx` | New unit tests for FR-001 to FR-006 |
