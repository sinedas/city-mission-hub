# Quickstart: Verify "Persist Only the Current Mission"

**Feature**: 002-persist-current-mission-only. These are the manual device checks from the spec's Definition of Done. Automated coverage is described in [research.md R9](./research.md).

## Setup

- Android device. Development build (`npx expo start`) for steps 1–2, release-like build for step 7.
- Logger at DEBUG for `GameStore` (shows the size log and the restore messages).
- The app has synced at least once (mission list visible).

## Checks

1. **Size log, no game (TC-2, TC-10).** Open the mission list. The log shows `Saved game-store: N KB` with N small (no mission tasks).
2. **Size log, in game (TC-1, NFR-001).** Start any mission and walk or wait for GPS updates. Each save logs ≈ one mission's size (expected ≤ ~60 KB, vs ~360 KB before). Write down the value for the PR.
3. **Mid-game restart, online (TC-3).** In a geo mission, complete one task and leave one started. Kill the app from recents and reopen it. Expected:
   - the map shows the same task markers and statuses;
   - the circle is unchanged;
   - the distances and dead zones behave as before;
   - the blue dot moves again (GPS resumed).
4. **Mid-game restart, offline (TC-4).** Repeat step 3 in airplane mode. Same result.
5. **Other missions after the resumed game (TC-6, TC-8).** Still offline after step 4, end the game (finish or give up) and open the mission list. Expected:
   - all missions are listed, with no "Nėra prieinamų iššūkių" flash;
   - open another mission and start it;
   - open game history and race screens: mission titles are shown.
6. **Mission list on a normal start (TC-7).** With no game in progress, kill and reopen the app (online and offline). The empty-missions message never appears.
7. **Upgrade mid-game (TC-9).** Install the current production build and start a mission. Install the new build over it and reopen. The game resumes as in step 3. The next size log is small.
8. **Missing copy (FR-009, optional, dev only).** Mid-game, clear the `cached_challenges` key, e.g. with a temporary dev action or the React Native debugger: `AsyncStorage.removeItem('cached_challenges')`. Kill and reopen. Expected:
   - the game resumes;
   - the log shows the "sync copy missing" warning;
   - after the game ends, the mission list shows the loading state, then the list (online).

## Pass criteria

All checks behave as described, with no new errors in the log.
