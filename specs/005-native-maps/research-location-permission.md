# Location permission: refused, "allow once", approximate

**Date**: 2026-11-06. Code reading; OS behaviour per Apple / Google docs, not checked on a device.

## Before (2026-11-05)

All requests went through `services/location.ts#ensureForegroundPermission()`: ask only when
not granted. `canAskAgain` was never read and the app never opened the settings.

| Player chose | System lets the app ask again | App behaviour |
|---|---|---|
| "Only this time" (Android) / "Allow Once" (iOS) | Yes, after the app was in the background a while | Re-asked on return (`hooks/useLocationOnForeground.ts` restarts the watch, which requests) |
| Refuse, first time (Android) | Yes (`canAskAgain`) | Re-asked on the next mission open / "I'm here" / return |
| Refuse twice (Android) / Refuse (iOS) | **No**, settings only | Request returned `denied` at once, nothing said |
| Approximate (Android 12+) / Precise off (iOS) | Granted, km-wide fixes | Not recognised |

Problems:

1. **Task start stuck**: with no location `TaskStartScreen#getBlocker()` fell through to
   "Nustatoma jūsų vieta…" with no "I'm here" — forever.
2. **Mission start let the player in**: "Vieta nenustatyta – ar esate lauke?" (reads like a GPS
   problem) and the start was allowed ("allowing mission start by default").
3. In the game: `startWatch()` only `console.warn`ed; no dot, no reason.
4. Approximate location not recognised: "GPS accuracy poor" + "I'm here" returns the same coarse fix.
5. First request right at app launch, before the player knows why (UX, not changed).
6. No analytics on the permission.

## Decision (product owner, 2026-11-06)

A geo mission without the permission is not worth starting: block it and offer the fix — the
system dialog again while it can be shown, otherwise the app settings.

## Done (2026-11-06)

- `utils/locationPermission.ts#toLocationPermissionState()`: `granted` / `approximate`
  (Android `coarse`) / `canAsk` / `blocked`. iOS reports no reduced accuracy through expo-location.
- `services/location.ts`: every check / request publishes the state
  (`store/useLocationPermissionStore.ts`, PostHog `location_permission_state` on change);
  `checkLocationPermission()`, `requestLocationPermission()`.
- `hooks/useLocationPermission.ts`: check on mount and on return to the foreground (from the
  settings); `fixPermission()` = system dialog (`canAsk`) or `Linking.openSettings()`;
  `onGranted` when it becomes granted.
- Mission start (`app/challenge/[id].tsx`, `MissionStartScreen`): location kind
  `noPermission`; the status line explains, the main button becomes "Leisti naudoti vietą" /
  "Atidaryti nustatymus", start is blocked. Granted after all → distance measured again.
  Resuming a game and "Įvesti kodą" are unchanged.
- Task start (`TaskStartScreen`): note + the same fix button instead of endless "Nustatoma…";
  granted → GPS watch restarted.

## Open

- Map banner during the game when the permission is gone (backlog 43).
- iOS precise-location off cannot be detected through expo-location; fixes of ~1–3 km show
  "GPS accuracy poor". A native check (`accuracyAuthorization`) would need a module.
- ~~Ask the first time on the mission start screen with a short explanation instead of at app launch.~~ Rejected 2026-12-03 (user): location is core to the game, the app asks at start.
