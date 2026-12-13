# Platform Audit (2026-12-02)

**Scope**: city-alert (mobile), city-alert-backend, city-alert-web, city-alert-manager, city-alert-workspace, city-alert-data, city-alert-tools, city-alert-ai, cross-repo workflow.
**Method**: read-only, local static tools only (tsc, eslint, offline unit tests, git, grep). No backend / GCP calls, workspace not run. One slip: `npx expo install --check` contacted Expo's public version API once.
**Benchmark**: current enterprise practice for a small product team — secure by default, every deploy gated by tests, reproducible releases, observability, documented contracts.
**Status**: Done 2026-12-08: the audit is complete (re-checked 2026-12-03 and 2026-12-08). The §2 list stays as the backlog of findings; each item is fixed in its own change or spec and ticked here. Originally: findings only, nothing changed. Headline claims marked ✔ were re-checked by hand; others come from the per-area audits and carry their evidence.

**Re-check 2026-12-03** (code read again, nothing fixed in code yet):
- Still open as written: 2 (fallback secrets in `jwtAuth.ts:8`, `server.js:27`, `apiKeyAuth.js:4`; `deploy.sh` still there), 3 (deploy runs only tsc), 4 (`photoController.ts:111` read-check-write), 5 (token in AsyncStorage, `useAuthStore.ts:72`, prod2 and reactmap), 6 (`sampleRate: isProduction ? 0.5`), 7 (submit only on a manual iOS production run), 8 (no SIGTERM handler), 10 (`city-alert/.env` tracked, 15 `.rej`), 11 (web / workspace deploys without `needs:`, Node 20), 12 (client sends the prompt).
- Changed: **1** done another way — specs and project docs moved to `city-mission-hub` (private remote); 009 logs not carried over; `city-alert-ai` stays a local archive with only the generic kit. **Docs drift (3.2, 3.4)** fixed — hub `docs/conventions.md`, `deployment.md`, `environments.md` replace the constitutions, checked against code; manager documented as a local server; pentagram spec renumbered 020. **19**: 31 migration files now (29–31 uncommitted in the backend working tree).
- New, not in the list above: the backend deploy still fails without the Paysera variables / secret although Paysera is off (`deploy-prod.yml` checks, see `docs/deployment.md`); prod2 release gaps in `specs/005-native-maps/prod2-gaps.md`.

**Re-check 2026-12-08** (after spec 011 S3 / 25 / 26 / 5 and spec 023 went live):
- Done: **3**: unit + integration tests run in `deploy-prod.yml` before the deploy, and a failure stops it (spec 023). `archiveServiceReview` is fixed, and every migration is applied to an empty database on each run.
- Answered: **open question 2**: failed-attempt limits are live (`middleware/failedAttemptLimits.ts`: race lookup 404 / 400, workspace 401 / 403).
- Changed: **summary "open photo endpoints"**: game and race photos now need the owner / participant (011), and other players' game IDs are no longer returned. **12** is still open for `/v1/photo/validate/*`: no JWT, and the client sends the prompt (`photoController.ts:55`). **19**: migrations 01–31 are committed and applied on prod. A broken migration now fails CI, but there is still no tracking table. **10**: 4 `.rej` left (was 15). **25**: dropping `X-User-Id` was deferred by the owner (device ID cannot be guessed; PostHog / logs are only visible to the owner).
- Corrected: **11**: the mobile **store build** is gated: `build-mobile.yml` `build` has `needs: test` (Vitest without `*Validation.test.ts`), and `submit` needs `build`. Not gated: OTA updates (no workflow publishes them, so they are run by hand without CI), web `deploy.yml` and workspace `deploy.yml` (web `ci.yml` runs tsc + tests, but `deploy.yml` does not wait for it).
- Still open as written: 2 (fallbacks `jwtAuth.ts:8`, `server.js:27`, `apiKeyAuth.js:4`; `deploy.sh` still there), 4, 5, 6 (`utils/sentry.ts:85` still 0.5), 7, 8 (no SIGTERM handler), 9, 11, 13–28.

---

## 1. Summary

The product engineering is good for its size: offline-first app with a large test suite (2659 tests), feature flags with rollback, OTA updates with a minimum-version gate, careful native-map work, daily AI cost caps, a consent model on the website, a real spec process. The gaps are the ones typical of a fast-moving solo/small team: **the path to production has no gates** (direct commits on deploy branches, deploys not waiting for tests, one backend and one content branch for every environment), **a handful of security defaults that are easy to fix** (fallback secrets, token in plain storage, open photo endpoints), and **process knowledge that lives on one machine** (city-alert-ai has no remote).

| Area | Rating |
|------|--------|
| Mobile app – architecture, offline, OTA | Adequate–Strong |
| Mobile app – code quality (tsc 106 errors, 468 `any`), a11y | Weak |
| Backend – architecture, reliability | Adequate |
| Backend – security, observability | Weak |
| Web – performance, SEO, consent model | Strong |
| Web / workspace – security headers, admin auth | Weak |
| Content pipeline (city-alert-data) | Weak |
| CI/CD gates, environments | Weak |
| Git workflow, review, releases | Weak |
| Shared contracts between repos | Weak |
| Process / specs | Adequate |
| Licensing, asset sources | Weak |

## 2. Top priorities (value vs. effort)

Severity H/M/L · complexity LOW/MEDIUM/HIGH (no time estimates).

### Do first — high value, low effort
| ✓ | # | Item | Where | Sev | Cx |
|---|---|------|-------|-----|----|
| ✅ | 1 | **Push city-alert-ai to a private remote** — closed 2026-12-03: specs and project docs moved to `city-mission-hub` (private remote), 009 logs not carried over; `city-alert-ai` stays a local archive of the generic kit | city-alert-ai | — | — |
| ⬜ | 2 | **Fail at startup without secrets; delete `deploy.sh`** (latent, corrected 2026-12-02): `JWT_SECRET \|\| 'dev-secret-change-in-production'` (`jwtAuth.ts:8`) ✔ is not used in prod (CI passes `JWT_SECRET` from Secret Manager, `deploy-prod.yml:182`), but any deploy without it would sign tokens with a public string. `X_API_KEY \|\| 'dev-test-key-12345'` (`server.js:27`, `apiKeyAuth.js:4`) changes little: the app ships that literal as its key (`city-alert/constants/gameDefaults.ts:471`), so the prod key is effectively public anyway (see 12). `deploy.sh` (last change 2026-05-03) deploys to `us-central1` without `JWT_SECRET` — delete it; check `gcloud run services list` for a leftover US service | backend | M | LOW |
| ✅ | 3 | **Done 2026-12-08 (spec 023).** **Run backend Jest in CI before deploy** (deploy-prod runs only tsc; 1 failing test `archiveServiceReview.test.js:84`; coverage gate 0 %, actual 33.7 %) | backend | H | LOW |
| ⬜ | 4 | **Atomic photo job commit** (downgraded 2026-12-02, H → L): `UPDATE … WHERE status='uploading' RETURNING` instead of read-check-write (`photoController.ts:111/150`) ✔. Two commits of one job would start two AI runs, but the app never sends them: one commit per job right after init (`PhotoValidationInput.tsx:217`), no retry in `apiClient`, auto-resume only polls, a double tap makes two jobs. Only a hand-made client could; hardening, do with 12 | backend | L | LOW |
| ⬜ | 5 | **JWT in SecureStore**: 365-day token persisted in AsyncStorage (`useAuthStore.ts:72`), `expo-secure-store` unused ✔ | mobile | H | LOW |
| ⬜ | 6 | **Sentry `sampleRate` 1.0 in prod** (now 0.5 — half the errors dropped) ✔ | mobile | H | LOW |
| ⬜ | 7 | **Fix the iOS submit condition**: pushes build `platform=all`, submit runs only for `ios` ✔ → production pushes never submit; no Android submit | mobile CI | H | LOW |
| ⬜ | 8 | **Graceful shutdown + stale-job reaper**: no SIGTERM handler; background work via `setImmediate` dies with the instance; check Cloud Run CPU allocation | backend | H | LOW |
| ⬜ | 9 | **Website: "Cookie settings" link** to withdraw consent (GDPR Art. 7(3)); now only "clear localStorage" | web | H | LOW |
| ⬜ | 10 | **Repo hygiene with privacy impact**: `.env` tracked in city-alert despite `.gitignore` ✔ (EXPO_PUBLIC only, still untrack); `docs/TESTING.md` is a list of emails ✔; invoices `saskaitos/` in city-alert-tools; 15 `*.rej` leftovers | all | M | LOW |
| ⬜ | 11 | **Deploys `needs:` tests** in web, workspace, mobile; Node 20 → 24 in workflows | CI | M | LOW |

### Next — high value, medium effort
| ✓ | # | Item | Where | Sev | Cx |
|---|---|------|-------|-----|----|
| ⬜ | 12 | **Photo endpoints**: no JWT on `/v1/photo/validate/*` and the client sends the AI `prompt` ✔ → anyone with the (public, bundled) API key can use the backend as a vision proxy up to the daily cap. Resolve prompts on the server (task id → prompt), require JWT; compare with what spec 011 already decided (race-code / admin-login failure limits were not found in `src` — verify against spec 011) | backend + app | H | MEDIUM |
| ⬜ | 13b | **iOS 27 SDK before April 2027** (Apple ITMS-90725 on build 161, 2026-12-02): iOS builds run on the default EAS image for SDK 54 (no `ios.image` in `eas.json`), i.e. Xcode 26 / iOS 26.0 SDK; from April 2027 App Store Connect accepts only Xcode 27+ builds. Try a newer `ios.image` on `staging` first; if SDK 54 / RN 0.81 does not build or is unsupported on Xcode 27, upgrade Expo SDK together with item 28. See §7. Deadline-driven | mobile | H | LOW (image) / HIGH (SDK upgrade) |
| ⬜ | 13a | **Stable backend address `api.citymission.lt`** (decided to add 2026-12-02): the app already takes `apiUrl` from `url.json` (`services/dataSync.ts:176`), but its bundled default, web (`src/config/backendPublic.ts`), workspace (`src/lib/api.ts`, `deploy.yml`), manager (`photoTransform/pipeline.ts`), tools and the external dashboards (Montonio / RevenueCat webhooks, possibly OAuth) hold the `…run.app` URL. One own hostname means a re-created backend (new project / region / service after a compromise or a move) needs only DNS / proxy changed. See §6 | backend, all clients | M | LOW–MEDIUM |
| ⬜ | 13 | **Separate staging from production**: one Cloud Run backend for all EAS profiles; content: every build reads `city-alert-data` branch `stage` (`gameDefaults.ts:3`), so one push changes prod (`appUpdate.minBuild`, `apiUrl`); no tags → rollback by hand. Prod builds read a `prod` branch or a tagged `url.json`; staging backend service | backend, data, app | H | MEDIUM |
| ⬜ | 14 | **Content validation as a gate**: CI runs after push to `stage` (already live); `validate.js` knows 8 task types (data uses `matchmaker`, `chain`, `bomb`), 678 errors locally; lockfile untracked, `npm install` in CI. JSON Schema from `gameTypes.ts`, required PR check, `npm ci` | data | H | MEDIUM |
| ⬜ | 15 | **Security headers** (`public/_headers`: CSP, HSTS, `frame-ancestors`) on web (payment page) and workspace; **workspace admin session** instead of the Basic Auth password in localStorage | web, workspace, backend | H | MEDIUM |
| ⬜ | 16 | **Mobile analytics consent / opt-out**: PostHog starts and identifies without any choice; `optOut()` exists, unused. Legal view on opt-in | mobile | H | MEDIUM |
| ⬜ | 17 | **Mobile `tsc` to zero, then tsc + eslint in CI**: 106 errors (28 app — e.g. invalid `maxAge` in `services/location.ts:114`, dead template files `hello-wave.tsx`, `parallax-scroll-view.tsx`), 18 eslint errors | mobile | H | MEDIUM |
| ⬜ | 18 | **Structured logging** (JSON with GCP severity, request id), error tracking and 5xx / job-failure alerts on the backend; 166 raw `console.*`, 13 log lines with email | backend | M | LOW–MEDIUM |
| ⬜ | 19 | **Migration tool** tracking applied migrations (30 SQL files, drift already documented), `statement_timeout` | backend | M | MEDIUM |
| ⬜ | 20 | **Branch protection + PRs + release tags** on `prod`, `prod2`, `stage`, `main`; 0 / 325 commits Conventional; no tags anywhere | all | M | LOW |

### Later — structural
| ✓ | # | Item | Sev | Cx |
|---|---|------|-----|----|
| ⬜ | 21 | Type `useGameStore` (2439 lines, `create<any>`), then slices; route-level error boundaries | H | HIGH |
| ⬜ | 22 | Device E2E (Maestro): start → task → photo (mock) → end | H | MEDIUM |
| ⬜ | 23 | Shared mission / task schema used by app, web, manager, tools, validators; OpenAPI / zod for the backend (`specs/api.json` stale: 25 of 38+ routes) | H | MEDIUM–HIGH |
| ⬜ | 24 | Cloud Tasks stage 2 (spec 009) with atomic claim; multi-instance-safe limits; TS for the JS services (16 files, incl. `validationProcessor.js`) | H | HIGH |
| ⬜ | 25 | Shorter JWT + refresh, drop legacy `X-User-Id`; CI via Workload Identity instead of a JSON key; SHA-tagged images in Artifact Registry | M | MEDIUM |
| ⬜ | 26 | Accessibility pass (49 labels on 185 touchables; lint rule), hard-coded LT strings, permission texts per language | M | MEDIUM |
| ⬜ | 27 | LICENSE files; asset source / license registry for images and audio (Wikimedia paintings without recorded licenses) | M | LOW–MEDIUM |
| ⬜ | 28 | Dependabot / Renovate; `expo-av` → `expo-audio` (removed in SDK 55; blocks the SDK upgrade in 13b); vitest 1 → current, drop react-test-renderer; `@google-cloud/vertexai` → `@google/genai` | M | LOW–MEDIUM |

## 3. Findings by component

### 3.1 Mobile app (city-alert)
- **Strong**: offline-first sync with time budget and caches; OTA (`expo-updates`, runtime = native version, channels per profile, `AppUpdateGate`); New Architecture + Hermes; R8; production log level WARN; Storybook (34 stories) with screenshot / text-scale tools; i18n typed for lt/en/pl/ru; PostHog flags with local defaults.
- **Code quality**: tsc 106 errors (28 app, 78 tests); eslint 18 errors / 196 warnings (`no-unused-vars` 66, `exhaustive-deps` 40); `any` 468 (55 in the store); large files `app/task/[id].tsx` 1341, `challenges/index.tsx` 837. Module-level navigation guards (`app/index.tsx:29-31`).
- **Tests**: 155 unit + 18 integration files, 2659 tests, 14 s; no store tests for game/auth/subscription/timer; 6 of 28 routes; no coverage thresholds; output not pristine (act warnings, deprecated react-test-renderer); `legacy-peer-deps` hides 280 peer issues.
- **Release**: version numbers by hand (`app.config.js`), no source-map upload for OTA bundles (unverified).
- **Security / privacy**: token in AsyncStorage; static API key in the bundle (treat as an identifier; App Check / Play Integrity if abuse appears); iOS "Always" location string without background use; stale local manifest with unused permissions — check a production AAB; no analytics consent.
- **Performance**: few virtualized lists (4 FlatList, 49 ScrollView) — profile long lists; memory work already specified in spec 017.

### 3.2 Backend (city-alert-backend)
- **Strong**: layered routes → controllers → services; parameterized SQL; 61 indexes; bcrypt admin passwords, IP whitelist with trusted proxy; Secret Manager in CI; 429-aware transformation chain, daily cost caps; non-root Docker image.
- **API**: `/v1`; hand-rolled validation (447 lines); two error envelopes (controllers vs global handler), raw `error.message` in 500s and `/health`; CORS by hand incl. localhost in prod; rate limit only on contacts.
- **Security**: fallback secrets; JWT 365 d, no algorithm pinning, no revocation; non-constant-time key compare; RevenueCat webhook verification fail-open when the secret is unset; no helmet; `ADMIN_SKIP_IP_CHECK`; account deletion pseudonymizes (`'deleted_' || user_id`).
- **Reliability**: no graceful shutdown; OpenAI SDK default 600 s timeout × 2 retries on top of 3 own retries; in-process semaphore not shared across instances; no stale-job pickup.
- **CI / infra**: one workflow (push to `prod` → tsc → deploy → e2e against prod); `:latest` image tag; no IaC; `deploy.sh` out of line with CI.
- **Docs drift**: constitution lists Cloud Tasks deps (not in package.json), pool size and coverage target differ from code.

### 3.3 Web apps
- **city-alert-web — Strong** on performance/SEO (static export, WebP, `next/font`, sitemap, alternates, Lighthouse workflow) and a careful two-tier consent; **Weak** on headers (no CSP on a payment page). Lint broken (no flat config); LT/EN Montonio components near-duplicates; deploy not gated by CI; consent cannot be withdrawn in the UI; gtag loads before consent ("advanced" Consent Mode — legal call).
- **city-alert-manager**: local Next.js server reading sibling repos — docs call it a static export (fix docs); inconsistent path guards (`api/images/[...path]`, `missions/[name]`); falls back to the production backend URL and `dev-test-key-12345`; no tests, no CI, lint broken.
- **city-alert-workspace**: current dependencies; Basic Auth password in localStorage without expiry; no CSP; defaults to the production API URL; 0 tests; deploy without gates; README is the Vite template.

### 3.4 Content, tools, process
- **city-alert-data**: production reads branch `stage`; validation after the fact; stale validator; untracked lockfile; 331 MB repo (`.git` 175 MB) growing without LFS; per-language mission files duplicate task structure.
- **city-alert-tools**: tests and lockfile present; Python deps undeclared; scripts duplicated with data; invoices in git.
- **Workflow**: direct commits on deploy branches, no PRs (1 in 90 days), no tags, 152 stashes, 97 app branches, stray repos (`city-alert-backend-copy`, `_legacy`, `temp`), dead root workflow; changes travel as diffs through a chat and `git apply --reject` (15 `.rej` left). Secret scanning (ggshield pre-commit) is set up — good.
- **Docs**: constitutions reference missing `security-rules.md` / `tech-stack.md`, old migration count, Leaflet-only maps; no runbooks (deploy, rollback, content revert, cost-limit incident), no SECURITY / CONTRIBUTING; two `015-` specs.

## 4. Suggested order
1. **Week-one hardening** (items 1–11): mostly one-line or config changes; each independently shippable.
2. **Gates and environments** (13, 14, 17, 20): makes every later change safer.
3. **Security model** (12, 15, 16, 25): needs small design decisions (prompt on server, admin session, consent).
4. **Structure** (21–24): when touching those areas anyway.
5. **Fixed deadline**: 13b (iOS 27 SDK) must ship before April 2027 regardless of the order above; start with the staging image test in December–January.

## 5. Open questions
1. Is `stage` in city-alert-data intentionally the production content branch? If yes, item 13 becomes "add a protected prod content branch / tags".
2. Spec 011: which race-code / admin-login limits are deployed (not found in `src`)?
3. Mobile analytics: opt-out in settings enough, or opt-in consent (legal view)?
4. Is there a reason against PRs on the deploy branches (single developer)? Protection with self-review still gives CI gates and history.
5. GitHub branch protection, repo visibility, Cloud SQL backups / PITR, Cloud Run CPU allocation — not visible from the repos; check in the consoles.
6. Webhook URLs (Montonio, RevenueCat) and OAuth settings point at which host? Needed for item 13a.
7. Which EAS build image ships Xcode 27, and does Expo support SDK 54 on it? Check the EAS build-images page and the Expo SDK changelog (not checked from here). Decides 13b path A or B.

## 6. Item 13a: `api.citymission.lt` in front of the backend

**Goal**: clients and webhooks use one hostname we own; the Cloud Run service behind it can be replaced (new region / project / service) by changing one setting. Recovery after a compromise still needs every secret rotated (JWT_SECRET, API key, DB password, OpenAI, RevenueCat / Montonio webhook secrets) and the database checked — the hostname only removes the "change the URL everywhere" step.

**Options** (verify before choosing):

| Option | Cost | Notes |
|--------|------|-------|
| A. Cloudflare in front (proxied DNS `api` → Worker or Origin Rule rewriting the Host to the `run.app` host) — **recommended** | free / low | Domain is probably already on Cloudflare (website). Adds Cloudflare WAF, rate limiting, bot protection in front of the backend — partial cover for item 12. Check whether the Host rewrite needs a Worker on the current plan. `run.app` stays reachable directly (Cloud Run ingress cannot be limited to Cloudflare). |
| B. Cloud Run domain mapping | free | Limited regions; check whether `europe-central2` is supported (likely not). |
| C. Google external Application Load Balancer + serverless NEG | ~$18+/month | Cloud Armor, managed certificate, ingress `internal-and-cloud-load-balancing` so `run.app` can be closed. |

**Steps (option A)**:
1. DNS `api.citymission.lt` proxied on Cloudflare; Worker / Origin Rule to the Cloud Run host; TLS full (strict).
2. Check: `/health`, CORS (backend allow-list by origin, unchanged), request size limits for photo upload init (uploads go to GCS signed URLs, not through the proxy), timeouts (Cloudflare 100 s on the free plan — long admin / workspace calls?), client IP: backend uses `req.ip` with `trust proxy` for the admin IP whitelist and limits — read `CF-Connecting-IP` or set trust for Cloudflare ranges, else every request looks like Cloudflare.
3. Switch clients: `url.json` `apiUrl` (app, no release), app bundled default (next build), web `backendPublic.ts`, workspace `VITE_API_URL` / `deploy.yml`, manager, tools.
4. Switch external: Montonio notification / return URLs, RevenueCat webhook URL, OAuth redirect settings if any.
5. Keep the `run.app` URL working for older app builds; drop direct use later (when `appUpdate.minBuild` passes the build with the new default).
6. Optional later: Cloudflare rate limit rules on `/v1/photo/*`, `/v1/race/*`, admin routes.

**Risks**: admin IP whitelist breaks if the client IP is not taken from Cloudflare's header (step 2); webhook signature checks unaffected (body unchanged); one more component in the request path (Cloudflare outage = backend unreachable through the hostname, `run.app` still works).

## 7. Item 13b: iOS 27 SDK (Xcode 27) before April 2027

**Trigger**: App Store Connect warning ITMS-90725 on version 1.0.61, build 161 (2026-12-02): built with the iOS 26.0 SDK; from April 2027 uploads must be built with the iOS 27 SDK (Xcode 27) or later. Build 161 was accepted; nothing breaks before the cutoff.

**Current state**
- iOS builds run in the EAS cloud (`city-alert/.github/workflows/build-mobile.yml:151`, `eas build`).
- `city-alert/eas.json` sets no `ios.image`, so EAS uses its default image for Expo SDK 54 (Xcode 26).
- Expo `~54.0.13`, React Native 0.81.5, `newArchEnabled: true`, `buildReactNativeFromSource: true` (`city-alert/app.config`).

**Not affected**: the minimum supported iOS version (separate setting); builds already in the store (the rule applies to new uploads).

**Path A — newer image, same SDK** (try first)
1. Add `"ios": { "image": "<Xcode 27 image>" }` (or `"latest"`) to the `staging` profile in `eas.json`.
2. One staging build; device check of the main flows: start mission, maps, camera / photo task, audio, purchases (RevenueCat), sign-in (Google / Apple), Sentry and PostHog events.
3. If clean, set the same image in `production`.

**Path B — Expo SDK upgrade** (if A fails to build or Expo does not support SDK 54 on Xcode 27)
1. Do item 28's `expo-av` → `expo-audio` first (removed in SDK 55).
2. Upgrade to the first SDK that officially supports Xcode 27 (`npx expo install --fix`, React Native, native modules).
3. Check native modules: `react-native-maps`, RevenueCat, Sentry, Google / Apple sign-in, camera, `modules/app-memory` if built by then (spec 017).
4. Full unit / integration run, staging build on both platforms, device check as in A.2.

**Risks**: older React Native versions have broken on new Xcode releases before; an SDK upgrade touches Android too (one release for both platforms); leave margin before April 2027 — Apple enforces the cutoff on the announced date.
