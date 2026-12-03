# Specs

One folder per feature, `NNN-short-name`; the next number is 022. Each spec's state is at the top of its main file. New specs: `/specify`, template in [`.claude/skills/specify/template.md`](../.claude/skills/specify/template.md). New specs are written only here (moved from `city-alert-ai/specs` on 2026-12-03; that copy is an archive).

| | # | Spec | Main file |
|---|---|------|-----------|
| ✅ | 001 | Fixed task ring | [spec](001-fixed-task-ring/spec.md) |
| ✅ | 002 | Persist only the current mission | [spec](002-persist-current-mission-only/spec.md) |
| ✅ | 003 | Smooth user location on the map | [spec](003-smooth-user-location/spec.md) |
| ✅ | 004 | Android R8 optimisation | [spec](004-android-r8-optimization/spec.md) |
| ✅ | 005 | Native maps (Leaflet → Google Maps), task screens, story screens | [research](005-native-maps/research.md), [backlog](005-native-maps/backlog.md), [prod2 gaps](005-native-maps/prod2-gaps.md) |
| ✅ | 006 | Mission cover loading | [research](006-mission-cover-loading/research.md) |
| ✅ | 007 | App update | [research](007-app-update/research.md) |
| ✅ | 008 | Content hosting on Cloudflare Pages | [spec](008-content-hosting-pages/spec.md) |
| 🟡 | 009 | Image transformation scaling | [spec](009-image-transformation-scaling/spec.md) |
| 🟡 | 010 | Workspace live game state | [spec](010-workspace-live-game-state/spec.md) |
| 🟡 | 011 | Security hardening, minimum app version, race code | [spec](011-security-hardening-race-code/spec.md), [backlog](011-security-hardening-race-code/backlog.md) |
| ✅ | 012 | Google sign-in problem | [spec](012-google-signin-problem/spec.md) |
| 🟡 | 013 | Mission localization PL / RU | [spec](013-mission-localization-pl-ru/spec.md), [web plan](013-mission-localization-pl-ru/web-plan.md) |
| 🟡 | 014 | Post-game feedback mail | [spec](014-post-game-feedback-mail/spec.md) |
| 🟡 | 015 | Mission start prefetch | [spec](015-mission-start-prefetch/spec.md) |
| 🟡 | 016 | Missions map | [research](016-missions-map/research.md) |
| 🟡 | 017 | Memory and load metrics | [spec](017-memory-metrics/spec.md) |
| ⬜ | 018 | Platform audit | [audit](018-platform-audit/audit.md) |
| ✅ | 019 | AI-kit audit → this hub | [audit](019-ai-kit-audit/audit.md) |
| ⬜ | 020 | Pentagram timepointer task (was 015) | [spec](020-pentagram-timepointer-task/spec.md) |
| ⬜ | 021 | prod2 follow-ups (005 leftovers: fixes, ideas, device checks) | [spec](021-prod2-follow-ups/spec.md) |

✅ done and live · 🟡 partly done, built but not released, or live with open checks · ⬜ not started / findings only · ➖ superseded or merged into another spec. Details in each spec's `Status` line.

Loose items not tied to a spec: [backlog.md](backlog.md).
