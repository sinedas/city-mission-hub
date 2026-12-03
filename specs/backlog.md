
# city alwert workspace

1. Deliver missing matchmer not remove photos +


# citymission.lt

1. Migrate screenshots in tutorial and main page. 
2. Rewrite sentences regards shrinking circle, e.g in Vadovas.

# Content

1. Kaunas fixed circle, images
2. Maybe Kauna free november some week (truputi reklamos prasme)
3. Add preview images
4. Zverynas paid
5 Birzai
6. Pentagramos timepointer užduotis (spec 020): tekstas ir paveikslėlis paruošti, misija nepasirinkta

# city alert app

0. Look at different screens, some fonts look to small +/-
1. Deliver test changes regards logout Test?

2. Dev client separate app IOS
3. Dev client separate app Android 
4. Rules new screens
5. Obfuscation for android
6. Mission start screen (2026-11-13, not committed yet): Pradžia / Pabaiga are plain text (no Google Maps link, the route map shows both), hidden for virtual missions. Check on a device.
7. Slow first route map after install: not reproduced on the dev phone. On a release build after a fresh install, read the ⚡ panel Timings (route map ready vs loaded, "first since install"). Only if `ready` is long, think about preloading the Google Maps SDK.
8. Fonts: Storybook "Teksto dydis" audit findings (2026-11-12) not fixed yet; font sizes still need a device check (see 0).
9. Photo-checked message redesign (decided 2026-12-01, not built): variant B with ✕ from Storybook Design/PhotoResultNotice (city-alert/components/task/design/PhotoResultNotice.worksheet.stories.tsx). Card like the result screens (disc, title, task name, points) right above the map task sheet / above the task's pinned buttons (inside the keyboard frame), bottom elsewhere; no dimming, hides after ~6 s or swipe, one at a time; no "Rodyti" action (maybe the transformed photo later). Replaces components/TaskNotification.tsx; texts in lt/en/pl/ru.

# Backend

1. new model in images transformation (spec 009; stage 0b = backend on Node 24 first) +
2. sending e-mails

# Tooling

1. Platform audit (spec 018-platform-audit/audit.md, 2026-12-02): 28 ranked items; items 1–11 are low-effort hardening (fallback secrets, backend tests in CI, atomic photo commit, JWT in SecureStore, Sentry sampleRate, iOS submit condition, graceful shutdown, consent withdrawal, repo hygiene). Open questions §5.
2. Memory and load metrics (spec 017-memory-metrics/spec.md, 2026-12-02): native memory module (Android `Debug.MemoryInfo`, iOS footprint), lifecycle of every map, memory over a game, ⚡ panel + PostHog, device procedures T1–T6. Analysis only; open questions §8.
3. Node 20 → 24 in build CI of city-alert-web, city-alert-workspace, city-alert-data (`node-version: '20'` in workflows); check Node used by local builds of city-alert-manager / city-alert-tools and by EAS builds (`eas.json` has no node version). Build-time only, low risk. Backend is done in spec 009 stage 0b.

# New functionality 

1. Missions map (proof of concept): research in spec 016-missions-map/research.md (2026-12-01); open questions §7 (placement, colours, virtual missions, own clustering vs supercluster, Storybook)
