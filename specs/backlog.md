# Backlog

One line per spec. Not done at the top, by priority; done at the bottom. Details and the current state are in each spec's `Status` line. (updated 2026-12-08)

## Not done

| Priority | # | Spec | What is left |
|----------|---|------|--------------|
| High | [011](011-security-hardening-race-code/spec.md) | Security hardening, race code | Backend security live. Left: website success page text (27), ops checks 6–7 (owner); S4 later |
| Medium | [014](014-post-game-feedback-mail/spec.md) | Post-game feedback mail | Device / e2e check (status line last updated 2026-11-25, may be out of date) |
| Medium | [024](024-purchase-flow-rehearsal/spec.md) | Purchase flow rehearsal | Spec only; waits for the owner's answers (§7) |
| Medium | [021](021-prod2-follow-ups/spec.md) | prod2 follow-ups | Open list of fixes, ideas and device checks |
| Medium | [013](013-mission-localization-pl-ru/spec.md) | Mission localization PL / RU | Wizard PL / RU still locked; website PL / RU built, not committed |
| Low | [015](015-mission-start-prefetch/spec.md) | Mission start prefetch | §3.1 parallel cache check, §7 |
| Low | [020](020-pentagram-timepointer-task/spec.md) | Pentagram timepointer task | Text and image ready; mission not chosen |
| Medium | [022](022-circle-mode-choice/spec.md) | Circle mode choice (Ramus / Ekstremalus) | Draft, design B chosen; open questions §7 |

## Done

| # | Spec |
|---|------|
| [023](023-backend-integration-test-infra/spec.md) | Backend integration test infrastructure (2026-12-08) |
| [017](017-memory-metrics/spec.md) | Memory and load metrics |
| [010](010-workspace-live-game-state/spec.md) | Workspace live game state (start location, pause, started task) |
| [009](009-image-transformation-scaling/spec.md) | Image transformation scaling: new Gemini model in prod (stage 2 Cloud Tasks not started, platform audit item 24) |
| [018](018-platform-audit/audit.md) | Platform audit (open findings stay in its §2 list; next: quick fixes 2, 6, 8, 10; 13b iOS 27 SDK before April 2027) |
| [016](016-missions-map/research.md) | Missions map |
| [019](019-ai-kit-audit/audit.md) | AI-kit audit → this hub |
| [012](012-google-signin-problem/spec.md) | Google sign-in problem |
| [008](008-content-hosting-pages/spec.md) | Content hosting on Cloudflare Pages |
| [007](007-app-update/research.md) | App update (merged into 011) |
| [006](006-mission-cover-loading/research.md) | Mission cover loading |
| [005](005-native-maps/research.md) | Native maps, task and story screens (leftovers → 021) |
| [004](004-android-r8-optimization/spec.md) | Android R8 (obfuscation) |
| [003](003-smooth-user-location/research.md) | Smooth user location on the map |
| [002](002-persist-current-mission-only/research.md) | Persist only the current mission |
| [001](001-fixed-task-ring/spec.md) | Fixed task ring |

## Not in any spec (old loose notes, kept so nothing is lost)

- Workspace: missing matchmaker photos should not be removed.
- Website: new screenshots in the tutorial and main page; rewrite the shrinking-circle sentences (e.g. Vadovas).
- Website, after spec 022 ships: description and FAQ per mission with a mode choice (Ona, Tuskulėnai, Kaunas), by hand.
- Content: Kaunas fixed circle + images; maybe Kaunas free for a week; preview images; Žvėrynas paid; Biržai.
- App: small fonts on some screens + text-size audit findings (2026-11-12); logout change test; separate dev-client apps (iOS, Android); rules for new screens; mission start screen check on a device; slow first route map after install (read ⚡ Timings on a release build); photo-checked message redesign (variant B, decided 2026-12-01, not built).
- Backend: sending e-mails (unclear what was meant).
- Tooling: Node 20 → 24 in the build CI of web, workspace, data.
