# Android Release Code Optimisation (R8) Specification

**Feature Branch**: `004-android-r8-optimization`
**Created**: 2026-10-26
**Status**: Done — R8 on (`enableMinifyInReleaseBuilds`, `app.config.js:134`), released in prod2 and working. The on/off staging comparison (TC-1…10) was not recorded. (status updated 2026-12-03)
**Priority**: High
**Input**: User description: "Android vitals overview — 1 issue needs attention: DEX code optimisation is below our threshold. Improve your percentages in the following categories: Obfuscation (2%). Percentages under 25% in any category of your app may impact your visibility and publishing capabilities on Google Play. To prevent this, optimise your app by the deadline. Memory usage — Bad behaviour. Release name: 134 (1.0.25). Analize, po to atskirai specifikacija."

---

## 1. Primary User Story

As the **app publisher**, I want **every Android release of City Mission to ship with optimised, shrunk and obfuscated code**, so that **Google Play keeps the app visible and does not restrict publishing**, while players keep exactly the same functionality and crash reports stay readable for the team.

As a **player on Android**, I want **the optimised app to behave exactly like the previous release**: sign-in, purchases, camera, location, missions and over-the-air updates all keep working.

---

## 2. Details

**Problem:** Google Play Android vitals reports for release 134 (1.0.25) that DEX code optimisation is below the threshold, with the **Obfuscation** category at **2%**. Any category under 25% may reduce the app's store visibility and publishing capabilities after the deadline shown in Play Console.

**Root cause (verified in code, 2026-10-26):**
- The Android project is not committed; EAS regenerates it from the app configuration on every build. Therefore the only effective place to change Android build behaviour is the app configuration (`city-alert/app.config.js`), not the local `android/` folder (which is stale: package `lt.denislav`, versionCode 1).
- `city-alert/app.config.js` configures the build-properties plugin for iOS only. No Android option is set, so release code minification defaults to **off** (`android/app/build.gradle` template: `enableMinifyInReleaseBuilds ... ?: false`).
- Result: release 134 was built with no code shrinking, optimisation or obfuscation. The 2% is most likely library code that is distributed pre-obfuscated (assumption, not verifiable without the built artefact).
- `city-alert/eas.json` (production profile) already lists the obfuscation mapping file as a build artefact, so optimisation was apparently intended but never turned on.

**Library rules checked:** None of the native library rule files shipped in `node_modules` contain a directive that disables obfuscation. Libraries delivered as pre-built Maven packages (RevenueCat `purchases-hybrid-common` 17.31.0, Google Sign-In) could not be inspected locally and must be checked from the build output (FR-006).

**Requirement Conflicts:** Requirement conflict check completed. No conflicts found against `city-mission-hub/specs/001-003` and workspace `specs/001-009` (2026-10-26). No existing spec defines Android build optimisation or crash-symbol handling.

---

## 3. Workflow

**Business Workflow:**
- Step 1: The app configuration enables code optimisation and unused-resource removal for all Android release builds (staging APK and production AAB). Development builds are unchanged.
- Step 2: The Sentry build integration uploads the obfuscation mapping for each release build, so native crashes in Sentry show readable class and method names.
- Step 3: A staging release build is produced and smoke-tested on a physical Android device across all native flows (TC-1 to TC-10).
- Step 4: The build output is checked to confirm that no library disables obfuscation (FR-006).
- Step 5: A production build is uploaded to the Play **internal testing** track; a license tester verifies purchase and restore (TC-3).
- Step 6: Production rollout starts as a **staged rollout at 20%**, then **100%** if stability holds (FR-009).
- Step 7: After the release is live, Android vitals is checked to confirm Obfuscation (and all other optimisation categories) are at or above 25%.

**Test Cases / Acceptance Scenarios:**
- **TC-1:** App launch - Given a fresh install of the optimised staging build, when the app is opened
    - then the splash screen, home map and mission list load without a crash
    - and bundled mission content and images are shown
    {Source: AI/Specify, ID: N/A}
- **TC-2:** Google Sign-In - Given the optimised build, when the user signs in with Google
    - then sign-in completes and the user profile is shown
    - and signing out and signing in again works
    {Source: User, ID: Q-scope}
- **TC-3:** Purchase and restore - Given the optimised build on the internal testing track and a Play license tester account, when the tester opens the paywall, buys a subscription and later restores purchases on a reinstall
    - then products and prices are listed
    - and the purchase completes and unlocks premium content
    - and restore re-grants the entitlement
    {Source: Clarification R2, ID: Q2.2}
- **TC-4:** Photo task - Given a photo task, when the user takes a photo with the camera, and separately picks one from the gallery
    - then the photo is uploaded and a validation result is returned
    {Source: User, ID: Q-scope}
- **TC-5:** Location - Given location permission is granted, when the user moves during a mission
    - then the user's position updates on the map and task proximity detection works
    {Source: User, ID: Q-scope}
- **TC-6:** Over-the-air update check - Given an update is published to the build's channel and runtime, when the app is relaunched
    - then the update is downloaded and applied without a crash
    {Source: User, ID: Q-scope}
- **TC-7:** Share - Given a finished mission or result screen, when the user taps share
    - then the system share sheet opens with the expected content
    {Source: User, ID: Q-scope}
- **TC-8:** Embedded web content - Given a task or screen that shows web content (e.g. video), when it is opened
    - then the content loads and plays
    {Source: User, ID: Q-scope}
- **TC-9:** Audio - Given a task with audio, when audio is played
    - then it plays, pauses and stops correctly
    {Source: User, ID: Q-scope}
- **TC-10:** Readable native crash in Sentry - Given the optimised build, when a test native crash is triggered
    - then the crash appears in Sentry with readable (deobfuscated) class and method names
    - and JavaScript errors continue to appear with readable stack traces as before
    {Source: Clarification R1, ID: Q1.1}
- **TC-11:** Play Console optimisation metric - Given the optimised release is live, when Android vitals is reviewed
    - then the DEX optimisation warning is gone and every category is at or above 25%
    {Source: Play Console, ID: Android vitals}
- **TC-12:** Play Console crash readability - Given a crash or ANR reported in Play Console for the optimised release
    - then its stack trace is shown deobfuscated
    {Source: AI/Specify, ID: N/A}

**Edge Cases:**
- What happens if a library uses code that the optimiser removes or renames? The affected flow fails in smoke testing. The fix is a targeted keep rule for that library only, added only when a test shows breakage (FR-004). Turning optimisation off is not an acceptable fix.
- What happens if a pre-built library disables obfuscation for the whole app? Obfuscation would remain low even with optimisation on. FR-006 catches this before release; the source library must be identified and the issue resolved before rollout.
- What if the Sentry token is missing in a build? The build must still succeed; only the mapping upload is skipped, and this is visible in build logs (FR-005).
- What happens to over-the-air updates published for 134? The new build has a new native version, so updates targeting 134 do not apply to it. This is expected; future updates must target the new runtime.
- What if a resource is accessed dynamically by name and is removed by resource shrinking? It shows up as a missing image or icon or a crash in smoke testing. It is fixed by explicitly keeping that resource.
- What if the staged rollout shows worse stability than 134? The rollout is halted per FR-009, and the issue is fixed in a new build.

---

## 4. Requirements

**Requirement Documents:**
- **Play Console:** Android vitals overview, release 134 (1.0.25), "DEX code optimisation is below our threshold — Obfuscation (2%)" (provided by user, 2026-10-26)
- **Analysis:** Root-cause analysis in this conversation, summarised in Section 2

**Functional Requirements:**
- **FR-001**: All Android release builds (staging and production) MUST be built with code shrinking, optimisation and obfuscation enabled. {Source: Play Console, ID: Android vitals}
- **FR-002**: All Android release builds MUST remove unused Android resources. {Source: Clarification R1, ID: Q1.2}
- **FR-003**: The change MUST be made in the app configuration that EAS uses to generate the Android project, so it applies to every cloud build without manual edits. {Source: AI/Specify, ID: N/A}
- **FR-004**: Additional keep rules MUST be added only for a specific, observed breakage and MUST be scoped to the affected library. {Source: User, ID: scope-2}
- **FR-005**: Each Android release build MUST upload its obfuscation mapping to Sentry so native crashes are readable. A missing token MUST NOT fail the build. {Source: Clarification R1, ID: Q1.1}
- **FR-006**: Before production rollout, the effective optimiser configuration of the build MUST be checked and MUST NOT contain a directive that disables obfuscation. {Source: User, ID: scope-5}
- **FR-007**: The optimisation ships in release 157 (1.0.57) together with JS-only changes (fonts, small fixes; no native dependency change since production 154). To keep regressions attributable, a staging build without optimisation is checked first, then a staging build with optimisation from the same code plus the config change; both MUST pass TC-1 to TC-10, and production 154 (installed next to the staging app) is the reference for native flows. A failure seen only in the optimised build is attributed to optimisation. {Source: Clarification 2026-11-13; supersedes R3 Q3.1}
- **FR-008**: The production build MUST be verified on the Play internal testing track before production, including purchase and restore by a license tester. {Source: Clarification R1/R2, ID: Q1.4, Q2.2}
- **FR-009**: Production rollout MUST start at 20% and expand to 100% only if user-perceived crash rate and ANR rate of the new release are not worse than release 134. Otherwise the rollout MUST be halted. {Source: Clarification R1, ID: Q1.4}
- **FR-010**: Development builds MUST remain unoptimised so local debugging is unaffected. {Source: AI/Specify, ID: N/A}

**Feature-Specific Non-Functional Requirements (NFRs):**
- **NFR-001**: Every DEX optimisation category in Play Console (including Obfuscation) MUST be at or above 25% for the new release.
- **NFR-002**: Native crashes in Play Console and Sentry MUST be readable (deobfuscated) for 100% of optimised releases.
- **NFR-003**: Download size of the new release MUST NOT be larger than release 134.
- **NFR-004**: Crash-free user rate and ANR rate of the new release MUST NOT be worse than release 134 over the staged-rollout observation period.

**Out of Scope:**
- **Android vitals "Memory usage — Bad behaviour"** - Separate issue. Optimisation may reduce memory slightly, but it is not the expected fix. It requires Play Console detail data (affected devices, percentiles, low-memory kills) before analysis. To be handled as a separate spec.
- **iOS build changes** - The Play Console warning applies only to Android.
- ~~**Other pending app changes** - Excluded so that any regression can be attributed to the optimisation change.~~ Superseded 2026-11-05: ships in prod2; attribution via two staging builds (FR-007).
- **Migrating away from generated Android project** - Not needed; the configuration approach covers the requirement.

**Clarifications:**
- 2026-10-26 Q: Include Sentry upload of the obfuscation mapping? → A: Yes; the Sentry auth token is already configured for EAS builds.
- 2026-10-26 Q: Enable unused-resource removal together with code optimisation? → A: Yes, both together.
- 2026-10-26 Q: Which release carries the change? → A: A separate release; currently in analysis only. Version number to be decided at release time.
- 2026-10-26 Q: Rollout and rollback approach? → A: Internal testing track → staged rollout 20% → 100%.
- 2026-10-26 Q: How to test purchase and restore with the optimised build? → A: Internal testing track with a Play license tester account.
- 2026-11-05 Q: Ship separately (FR-007) or in the prod2 release? → A: In prod2, because that release already forces race-code players to update (spec 011) and a second native release would mean another update cycle. Attribution via two staging builds (with / without optimisation) from the same commit. FR-007 updated; the "Other pending app changes" out-of-scope item no longer applies.
- 2026-11-13 Q: Ship with release 157 (fonts and small JS fixes, prod is 154) and how to attribute? → A: Yes, with 157. First a staging build without optimisation (checks the staging release build itself: keys, sign-in, maps), then a staging build with it; production 154 on the same phone is the reference. Dev builds cannot show R8 problems (debug variant, FR-010).
- 2026-11-13 Implementation: `app.config.js` `expo-build-properties` android `enableMinifyInReleaseBuilds` + `enableShrinkResourcesInReleaseBuilds` (gradle properties confirmed with `expo config --type introspect`); `@sentry/react-native` `experimental_android.enableAndroidGradlePlugin` with `autoUploadProguardMapping` only when `SENTRY_AUTH_TOKEN` is set (FR-005), native symbol upload off. Test `city-alert/__tests__/unit/appConfig.test.ts`. No keep rules added (FR-004).

---

## 5. Deferred Decisions

- **Item:** Release version name (e.g. 1.0.26) - **Rationale:** Feature is in analysis; release scheduling is separate - **Resolution phase:** Implementation
- **Item:** Staged-rollout observation period before expanding from 20% to 100% - **Rationale:** Depends on daily active Android users needed for meaningful vitals data - **Resolution phase:** Planning
- **Item:** Play Console deadline date for the optimisation threshold - **Rationale:** Shown only in Play Console; not provided in the pasted overview - **Resolution phase:** Planning (determines priority and schedule)

---

## 6. Definition of Done

- FR-001 to FR-010 implemented and verified
- TC-1 to TC-10 pass on the optimised staging and internal-testing builds
- FR-006 configuration check performed and result recorded
- TC-11 and TC-12 confirmed in Play Console after release
- Staged rollout completed to 100% per FR-009
- Edge cases above handled where they occur
- Project documentation updated: the Android build-optimisation setting and the Sentry mapping upload are noted in the mobile documentation and changelog

---

## 10. Integration Context

**External Systems:**
- **Google Play Console:** distribution and Android vitals
  - **Business purpose:** Keeps store visibility and publishing capabilities
  - **Data exchange:** App bundle with embedded obfuscation mapping; vitals metrics back to the team
  - **Timing:** On every production upload; metrics after rollout
- **Sentry:** crash and error reporting
  - **Business purpose:** Readable native crash reports for the team
  - **Data exchange:** Obfuscation mapping uploaded per release build
  - **Timing:** During every Android release build
- **EAS Build:** cloud builds that generate the Android project from app configuration
  - **Business purpose:** Single source of build behaviour for all release builds
  - **Timing:** Every staging and production build
- **RevenueCat / Google Play Billing:** subscriptions
  - **Business purpose:** Purchases must keep working after optimisation (highest revenue risk)
  - **Timing:** Verified on the internal testing track (TC-3)

**Integration Constraints:**
- Sentry upload depends on the existing build token. Absence must degrade gracefully (FR-005).

---

## 11. Feature-Specific Constraints

**FC-1:** Generated Android project
- **Description:** Android native files are regenerated on each cloud build; manual edits under `city-alert/android/` are lost.
- **Impact:** All changes must go through app configuration and config plugins.

**FC-2:** Over-the-air update runtime
- **Description:** Runtime version follows the native version; the new build cannot receive updates targeted at 134.
- **Impact:** Updates published after the release must target the new runtime; 134 users keep receiving 134-runtime updates until they upgrade.

### Feature-Specific Assumptions

**FA-1:** The 2% obfuscation comes from pre-obfuscated library code.
- Validation: After enabling optimisation, Play Console shows Obfuscation at or above 25% (TC-11).

**FA-2:** Play Console deobfuscates crashes automatically using the mapping embedded in the app bundle, so no separate manual upload is needed.
- Validation: TC-12. If not deobfuscated, upload the mapping manually per release and add that step to the release process.

**FA-3:** The Sentry auth token is available in EAS for staging and production builds.
- Validation: Build log of the staging build shows a successful mapping upload (TC-10).

---

## 12. References

**Project Context:**
- Constitution: `city-alert-ai/.ai_project_memory/constitution.md`
- Frontend constitution: `city-alert-ai/.ai_project_memory/constitution-frontend.md`
- Architecture: `city-alert-ai/.ai_project_memory/architecture.md` (Deployment: Mobile via EAS Build)

**Code Evidence (verified 2026-10-26):**
- `city-alert/app.config.js:1-2`: version `1.0.25`, versionCode `134`
- `city-alert/app.config.js:93-102`: build-properties plugin configured for iOS only
- `city-alert/app.config.js:123-130`: Sentry plugin configuration (no Android mapping upload options)
- `city-alert/android/app/build.gradle:69`: release minification defaults to `false`
- `city-alert/eas.json:40`: production profile lists the mapping file as a build artefact
- `city-alert/.gitignore:45`: `/android` is not committed

**Related Specifications:**
- `city-mission-hub/specs/011-security-hardening-race-code` — prod2 release scope (FR-A08, FR-A09); backlog items 15–16.
- Memory-usage follow-up to be specified separately.

**External References:**
- Android app optimisation (R8): https://developer.android.com/topic/performance/app-optimization/enable-app-optimization
