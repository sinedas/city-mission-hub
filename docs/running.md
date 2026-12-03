# Running things locally

What may run on the current machine is decided by its rules in [CLAUDE.md](../.claude/CLAUDE.md) (restricted by default: nothing that talks to our backend or GCP).

## Mobile app (`city-alert`)

Day to day:

```
npx expo start --dev-client
```

Metro serves the JS to a **development build** already installed on the phone or emulator. Expo Go does not work (`@react-native-google-signin` needs native code).

**With a log file Claude can read** (run in `city-alert/`):

```
npx expo start --dev-client 2>&1 | tee metro.log
```

Windows PowerShell: `npx expo start --dev-client 2>&1 | Tee-Object -FilePath metro.log` (cmd has no `tee`).

The terminal stays yours; `metro.log` gets the same output, including the app's `console` / `getLogger` lines (DEBUG and up in a dev build). Then ask Claude to read `city-alert/metro.log`. Native crashes and native module logs are not in it (`adb logcat` / iOS device log). `metro.log` is not in `.gitignore`: don't commit it.

A new development build is needed only when native code changes (new native module or Expo plugin, `app.config` native settings, e.g. spec 017 `modules/app-memory`):
- local: `npx expo run:android` (or `run:ios`);
- or EAS: `eas build --profile development --platform android`; pushing to `reactmap` builds one in CI.

The app talks to the production backend and live content (`url.json` from `stage`), so it does not run on a restricted machine.

Other builds: staging APK `eas build --platform android --profile staging`; OTA and store builds in [deployment](deployment.md). Android emulator and Logcat: `city-alert/docs/NOTES.md`.

## Storybook (`city-alert`)

`npm run storybook` → http://localhost:6006. Screens are agreed here first, then wired into the app.
