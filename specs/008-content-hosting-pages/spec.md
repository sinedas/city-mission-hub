# Content Hosting on Cloudflare Pages Specification

**Feature Branch**: `008-content-hosting-pages` (spec folder only; city-alert-data work happens on its existing `stage` branch)
**Created**: 2026-11-03
**Status**: Done — content and media served from Cloudflare Pages (`url.json` `baseUrl` / `mediaBaseUrl`), live since 2026-11-06. Open: the content tests do not block the Pages deploy (Cloudflare dashboard setting). FC-1 (`url.json` outside the deploy gate): builds with spec 029 (1.0.67 / 167, prod2 d8f19a3) read `v1/url.json` from Pages, published in the same deploy as the content (guarded by the tests only once the open setting above is fixed); older builds read the GitHub copy. (status updated 2026-12-13)
**Priority**: High
**Input**: User description: "Move city-alert-data content hosting (mission JSON + media) from jsDelivr to Cloudflare Pages (free plan) as it is, without changing the file structure, so that older app versions are not put at risk. Failing content tests must block a deploy. The switch and the rollback are one `url.json` change each. No app code change."

---

## 1. Primary User Story

As a **player**, I want every picture and sound of the mission I play to load, so that no task shows up without its image just because the content host refused the file.

As the **content maintainer**, I want content I push to reach players only when the content tests pass, and I want to switch hosting (and switch back) with one change, so that a broken push or a bad host never reaches players unnoticed.

## 2. Details

**Problem:** Mission media is served from jsDelivr (`https://cdn.jsdelivr.net/gh/sinedas/city-alert-data@stage`, set as `mediaBaseUrl` in `url.json`). jsDelivr does not serve GitHub branches over 50 MB; `stage` is 137 MB. Files not already in jsDelivr's edge cache get `403 Package size exceeded the configured limit of 50 MB`, and that 403 is cached too. Measured 2026-11-03: 9 of 61 bernardinu_burtininkas files returned 403. The app's remote fallback uses the same host, nothing retries and nothing is reported, so players see tasks without pictures (first task of tuskulenai / soviets3; restarting the mission happened to fix it). Mission JSON comes from raw.githubusercontent, which GitHub rate-limits for unauthenticated requests since May 2025.

**Decision:** Cloudflare Pages has no total-size limit on the free plan (20,000 files and 25 MiB per file; the content is 1,112 files, the largest 1.4 MB) and serves unlimited static traffic for free, so the content moves **as it is**. The earlier idea to restructure the media first (shared wizard folder, unused media removed, ~67 MB) is dropped from this feature: it was only needed for the jsDelivr limit, and changing paths would put older app versions (bundled tasks and caches with old paths) at risk. Paths stay identical on both hosts, which also makes the rollback trivial.

**Requirement Conflicts:** Requirement conflict check completed – no conflicts found (checked against specs 001–007 and `specs/main` on 2026-11-03). Related: `006-mission-cover-loading/research.md` measured jsDelivr on 2026-10-27 on a cache hit, before the limit was understood; `007-app-update` adds fields to `url.json`, which stays on `stage` (see FR-007).

## 3. Workflow

**Business Workflow:**
- Step 1: A Cloudflare Pages project is connected to the repository with `stage` as the production branch. Every push runs the content tests; only a passing build is published, and only the `v1` content is published.
- Step 2: Before the switch, every file the live missions reference is checked on the new host.
- Step 3: At a quiet time (evening, no races scheduled in the next hours), `url.json` on `stage` is changed so both content addresses point to the new host. Nothing else changes: no file moves, no version bumps.
- Step 4: Both platforms are checked on a phone across all live missions. If anything that loaded before the switch is now missing, the `url.json` change is reverted.
- Step 5: From now on content is pushed to `stage` as before; each push is tested and, when it passes, published to the new host.

**Test Cases / Acceptance Scenarios:**
- **TC-1:** Published content matches `stage` – Given a successful deploy of `stage`, when `missions.json`, every task file and every media file referenced by a live mission are requested from the new host
    - then every request returns the file (HTTP 200) with the same content as in `stage`
    - and nothing outside `v1` (scripts, tests, dependencies, root config files, `url.json`) is reachable on the new host
    {Source: AI/Specify, ID: N/A}
- **TC-2:** Failing tests block a deploy – Given a commit on a non-production branch that makes a content test fail, when it is pushed
    - then the build for that branch fails and no deployment is published for it
    - and the production deployment keeps serving the previous content
    {Source: User, ID: Q-deploy-gate}
- **TC-3:** Audio – Given the new host, when every audio file referenced by a live mission and present in the repository is requested
    - then all return HTTP 200 (the three known missing files, see Edge Cases, are excluded)
    {Source: AI/Specify, ID: N/A}
- **TC-4:** Switch on Android and iPhone – Given `url.json` on `stage` points to the new host and a phone with the app's content cache cleared (or a fresh install), when the mission list, every live mission's start screen and 1–2 wizard missions played through several tasks with pictures and sound are opened on Android and on iPhone
    - then every cover, start picture, task picture and sound that loaded before the switch loads
    {Source: User, ID: Q-device-check}
- **TC-5:** Older app version – Given `url.json` points to the new host and an app version older than the current one with cached content, when a mission is opened
    - then pictures and sounds load, without any re-download caused by changed paths
    {Source: AI/Specify, ID: N/A}
- **TC-6:** Rollback – Given the switch is done, when the `url.json` commit is reverted
    - then the app reads files from the old addresses again, and the same relative paths exist on both hosts
    {Source: AI/Specify, ID: N/A}
- **TC-7:** CI on `stage` – Given a push to `stage`, when the GitHub workflow runs
    - then the content tests run and a failure sends the existing failure email
    - and an unformatted data file only shows a warning in the run and does not fail it
    {Source: User, ID: Q-ci-format}

**Edge Cases:**
- A player is mid-mission at the switch? Paths are unchanged, so nothing is lost; the switch still happens at a quiet time.
- `url.json` cannot be fetched (timeout, no network)? The app keeps its built-in address (`stage` on raw.githubusercontent) and its bundled tasks; `stage` still has those files.
- The new host is down or serves wrong content after the switch? Revert the `url.json` commit; players get the old addresses on their next sync.
- A file over 25 MiB or more than 20,000 files? The deploy fails and the previous deployment stays live; the maintainer gets the deploy-failure email.
- Three known missing audio files (`elfas.wav` for birzu_burtininkas, `gnome.wav` for bernardinai_wizard_en and kaunas_wizard_en) never loaded before either; they are not part of this feature.
- A push to `stage` that only changes `url.json`? It triggers a deploy too (tests run, `v1` is unchanged); harmless.

---

## 4. Requirements

**Requirement Documents:**
- Session record: `city-alert/docs/ai/agent-work-files/2026-11-03-session-log.md` (root cause, measurements, decisions)

**Functional Requirements:**
- **FR-001**: The content host MUST publish the `v1` content of the `stage` branch only, with the repository's file structure unchanged; nothing else in the repository may be reachable through it. {Source: AI/Specify, ID: N/A}
- **FR-002**: A push MUST be published only when all content tests pass; a failed build MUST leave the previous deployment live. {Source: User, ID: Q-deploy-gate}
- **FR-003**: The content MUST be served at the same relative paths as in the repository (`/v1/...`), so the app needs no change and older app versions keep working. {Source: AI/Specify, ID: N/A}
- **FR-004**: Before the switch, every file referenced by a live mission MUST be verified on the new host (TC-1, TC-3). {Source: User, ID: Q-verify}
- **FR-005**: The switch MUST be a single change in `url.json` on `stage`: `baseUrl` and `mediaBaseUrl` set to the new host. No file is moved and no mission version is bumped. {Source: User, ID: Q-switch}
- **FR-006**: The rollback MUST be reverting that single change. {Source: User, ID: Q-switch}
- **FR-007**: `url.json` MUST stay on `stage` (the app reads it from raw.githubusercontent); later `url.json` changes, including 007-app-update fields, are checked by hand (FC-1). {Source: AI/Specify, ID: N/A}
- **FR-008**: The GitHub content workflow MUST run on `stage`, with the data format check reported as a warning only. {Source: User, ID: Q-ci-format}
- **FR-009**: The maintainer MUST receive an email when a deploy fails. {Source: User, ID: Q-assumptions}
- **FR-010**: The switch MUST happen at a quiet time: in the evening, with no race scheduled in the next hours. {Source: User, ID: Q-switch-time}

**Feature-Specific Non-Functional Requirements (NFRs):**
- **NFR-001**: Hosting MUST stay on the free plan: content within 20,000 files and 25 MiB per file, deploys within 500 builds per month (currently 40–60 commits per month).
- **NFR-002**: A file requested for the first time (no edge cache) MUST be served from the host's own storage, not fetched from GitHub, so first requests are as reliable as repeated ones.
- **NFR-003**: Content published by a deploy MUST be visible to new requests as soon as the deploy finishes (no multi-hour cache delay as with jsDelivr branch aliases).

**Out of Scope:**
- **Media restructure** (`scripts/restructure-media.js`: shared wizard folder, unused media removed, version bumps) – not needed once the host has no 50 MB limit; changes paths and affects older app versions – may be revisited as a separate feature (see Deferred Decisions).
- **Formatting existing data files** (`npm run format`) – independent of hosting; the CI check only warns.
- **Mission content loading screen, download queue, retries** – separate feature; the jank during mission start is not caused by the host.
- **PostHog `media_download_failed` / `task_image_failed` events** – proposed earlier, not approved.
- **Zip packaging of mission media** – decided against (same size, worse partial failure, native dependency).
- **Custom subdomain** – later (see Deferred Decisions).
- **Missing audio files** – pre-existing content gap, separate fix.
- **Rewriting git history to shrink the repository** – would break `stage` as fallback.

**Clarifications:**

*Round 1 (2026-11-03)*
- Q: Serve from a custom subdomain or `<project>.pages.dev`? → A: `pages.dev` for now; the subdomain can be set up later.
- Q: What has to be checked on a phone to call it done? → A: Android and iPhone, all live missions (mission list covers, each start screen, 1–2 wizard missions played through several tasks with pictures and sound).

*Round 2 (2026-11-03)*
- Q: Accept assumptions – "quiet time" = evening with no race scheduled in the next hours; rollback if any picture or sound that loaded before is missing, plus a Cloudflare email on failed deploys? → A: Accepted.

*Revision (2026-11-03)*
- Q: Restructure the media first, or only migrate? → A: Only migrate, as it is: safer for older app versions; the restructure is no longer part of this feature.

*Earlier in the session (2026-11-03)*
- Q: Free plan enough? → A: Yes (limits above).
- Q: Should failing tests stop the deploy? → A: Yes, requested by the user.
- Q: CI format check blocking or warning? → A: Warning only.

---

## 5. Deferred Decisions

- **Item:** Custom subdomain (e.g. `content.citymission.lt`) in front of Pages – **Rationale:** not needed to fix the bug; keeps the switch small – **Resolution phase:** later, before the app's built-in address changes.
- **Item:** Changing the app's built-in `DEFAULT_BASE_URL` away from raw.githubusercontent `stage` – **Rationale:** must point to the subdomain, not to `pages.dev`, so the address in released apps does not depend on the host; `url.json` must then also be published by the new host – **Resolution phase:** app release after the subdomain exists.
- **Item:** Media restructure and clean-up (`scripts/restructure-media.js`) – **Rationale:** saves repository size and repeated downloads of shared wizard files, but changes paths and needs version bumps and a device check; no longer urgent after the migration – **Resolution phase:** separate feature, after the migration has run stably.
- **Item:** Retiring `stage` as the app's fallback – **Rationale:** needed as long as released apps read it – **Resolution phase:** after the built-in address has changed and old app versions are gone.

---

## 6. Definition of Done

- FR-001 to FR-010 implemented and verified
- TC-1 to TC-7 pass (TC-2 run once on a throwaway branch)
- Edge cases above handled as described
- Device check (TC-4) done on Android and iPhone after the switch
- Session log and project memory updated with the live host address

---

## 10. Integration Context

**External Systems:**
- **Cloudflare Pages (free plan):** static hosting and CDN for `v1` content
  - **Business purpose:** reliable delivery of mission JSON and media regardless of repository size
  - **Data exchange:** reads the repository from GitHub on every push, publishes `v1`
  - **Timing:** on every push to `stage` (production) and other branches (preview)
- **GitHub (sinedas/city-alert-data):** source of truth for content; `stage` keeps serving `url.json` via raw.githubusercontent
- **City Mission app (city-alert):** reads `url.json` from `stage`, then content from `baseUrl` / `mediaBaseUrl` under `/v1/...`; unchanged

**Integration Constraints:**
- Build settings: production branch `stage`, build command `npm install && npm test && mkdir -p public && cp -R v1 public/`, output directory `public`, environment `SKIP_DEPENDENCY_INSTALL=1` and `NODE_VERSION=20`. The content tests need no network and no app repository.
- Preview deployments of other branches are publicly reachable; only public content may be pushed to any branch.

---

## 11. Feature-Specific Constraints

**FC-1:** `url.json` is not protected by the deploy gate
- **Description:** `url.json` lives on `stage` and is read directly by the app; the content tests do not guard it, and it is not published by Pages.
- **Impact:** the switch commit (and any later `url.json` change, including 007-app-update fields) must be checked by hand for valid JSON and correct addresses.

### Feature-Specific Assumptions

**FA-1:** The content passes the tests as it is
- Validation: the same Vitest suite already runs on `stage` in GitHub Actions; the build command runs it unchanged (`npm test`).

**FA-2:** The old and the new host serve identical relative paths
- Validation: Pages publishes `v1` as `/v1/...`, the same layout as the repository (checked by TC-1).

---

## 12. References

**Project Context:**
- Constitution: `.ai_project_memory/constitution.md`
- Architecture: `.ai_project_memory/architecture.md`
- Session record: `city-alert/docs/ai/agent-work-files/2026-11-03-session-log.md`

**Related Specifications:**
- `specs/006-mission-cover-loading/research.md` – cover loading, earlier jsDelivr measurement
- `specs/007-app-update/research.md` – new `url.json` fields (edited on `stage`)
- `specs/005-native-maps/backlog.md` – missing task images item

**External References:**
- Cloudflare Pages limits: https://developers.cloudflare.com/pages/platform/limits
- GitHub unauthenticated rate limits discussion: https://github.com/orgs/community/discussions/159123
