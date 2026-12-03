# 013 — Web (city-alert-web) in Polish and Russian

Stage S2-7 of [spec.md](./spec.md) §5.2. Written 2026-12-02.

## 1. Scope

| Page | LT | EN | PL (proposed) | RU (proposed) |
|------|----|----|---------------|---------------|
| Home | `/` | `/en` | `/pl` | `/ru` |
| Missions list | `/misijos` | `/en/missions` | `/pl/misje` | `/ru/missii` |
| Vilnius wizard (+ fairy later) | `/burtininko-lagaminas/…-vilniuje` | `/en/wizard-suitcase/…-in-vilnius` | `/pl/misje/gra-terenowa-wilno-czarodziej` | `/ru/missii/kvest-vilnyus-volshebnik` |
| London | `/misijos/interaktyvus-zaidimas-nuotykis-londone` | `/en/missions/virtual-escape-game-london-adventure` | `/pl/misje/wirtualna-gra-londyn` | `/ru/missii/virtualnyj-kvest-london` |
| Guide + FAQ | `/vadovas` | `/en/guide` | `/pl/przewodnik` | `/ru/gid` |
| Contact | `/kontaktai` | `/en/contact` | `/pl/kontakt` | `/ru/kontakty` |
| Rules | `/taisykles` | `/en/rules` | `/pl/zasady` | `/ru/pravila` |
| Privacy | `/taisykles/privatumas` | `/rules/privacy` | `/pl/zasady/prywatnosc` | `/ru/pravila/konfidencialnost` |
| Terms | `/taisykles/salygos` | `/rules/terms` | `/pl/zasady/warunki` | `/ru/pravila/usloviya` |
| Purchase terms | `/taisykles/pirkimo-pardavimo` | `/rules/purchase` | `/pl/zasady/zakup` | `/ru/pravila/pokupka` |

Out: blog, pricing (next stage, with paid PL/RU missions), wizard bundle page (fairy PL/RU not ready), `/duk` and `/virtualios-misijos` (redirects only).

## 2. Decisions

| # | Decision |
|---|----------|
| W-1 | PL/RU missions are free → mission pages show "download the app", no purchase button (spec S2-6). |
| W-2 | **Changed 2026-12-02 (owner):** no new copy — PL/RU pages are translations of the existing LT/EN pages. Vilnius wizard = the EN wizard-suitcase landing (BurtininkasLanding) translated, without the fairy card for now; the Vilnius fairy PL/RU is added to the same page when ready. London = translation of `london_en`. |
| W-3 | Translated slugs (§1), for SEO. |
| W-4 | Legal pages are translated. Review: RU by the owner; PL by a second pass (Claude at higher effort, or an OpenAI model) — a native speaker later if possible. |
| W-7 | RU headings use Inter (Space Grotesk has no Cyrillic); LT/EN/PL keep Space Grotesk. |
| W-5 | App screenshots per locale, fallback chain `pl → en → lt`, `ru → en → lt` (the map exists in LT only). |
| W-6 | Release after the app release that activates PL/RU missions (spec §5.1 `activeFromBuild`); a page must not advertise a mission the store app cannot open. |

## 3. Changes

1. **Locale registry** (`src/i18n/locale.ts`): `LOCALES = lt, en, pl, ru`, a fallback chain per locale, OG locale (`pl_PL`, `ru_RU`). `oppositeLocale()` goes; the header gets a 4-language switcher.
2. **Messages**: `messages/pl.ts`, `messages/ru.ts` typed `Messages` (parity enforced by the type).
3. **Route map** (`routeMap.ts`): `RoutePair` → `Partial<Record<Locale, string>>`. `getAlternateLanguages` returns every locale present + `x-default` (EN). A page without a counterpart switches to that locale's home.
4. **Routes**: groups `(pl)/pl/...`, `(ru)/ru/...` with their own layout (`<html lang>`, metadata).
5. **Fonts**: Space Grotesk (headings) has no Cyrillic → RU headings in Inter (W-7). Inter gets the `cyrillic` subset.
6. **Screenshots** (owner's choice: plain copy scripts, no helper): `npm run screens:sync` keeps overwriting the LT/EN files under their current names; `npm run screens:sync:pl-ru` (`scripts/sync-app-screens-pl-ru.mjs`) copies `public/app_<screen>_<pl|ru>.webp` for the 10 tutorial screens, falling back to EN then LT (map → LT). PL/RU pages reference those names directly.
7. **Missions**: `public/missions/public_missions_{pl,ru}.json` + per-mission JSON for `bernardinai_wizard_{pl,ru}`, `london_{pl,ru}`; `missionsContent.ts` entries with PL/RU slug and copy; allowlist per locale (`EN_VISIBLE_CODES` → `VISIBLE_CODES[locale]`).
8. **Guide**: the EN guide page becomes a shared component taking locale + slides; PL/RU slides in `guideData.ts`. FAQ (`#duk`) comes with it.
9. **Legal**: one page per locale (text-heavy content, same structure as EN).
10. **SEO**: `sitemap.ts` + `alternates` for PL/RU, translated `title`/`description`, `llms.txt` lines.
11. **Analytics**: PostHog/GA4 page events carry the locale (check that `pl`/`ru` pass through `posthogPageview`).

## 4. Tests

- Unit: route map (every PL/RU path maps to its LT/EN pair and back), alternates incl. `x-default`, `appScreen` fallback, sitemap contains PL/RU URLs, allowlist codes exist in the PL/RU data.
- Integration: `next build` (static export) produces every route in §1.
- E2E: Playwright against the local static build (`out/`, no network): each PL/RU page renders, language switcher lands on the counterpart, Cyrillic headings render in the chosen font.

## 5. Open Questions

| # | Question |
|---|----------|
| Q3 | Slugs in §1 — used as proposed unless changed. |

## 6. Order

1. Locale registry, route map, switcher (no PL/RU pages yet; LT/EN unchanged). **Done 2026-12-02** — see §7.
2. PL/RU screenshot copy script. **Done 2026-12-02.**
3. Add `pl`/`ru` to `LOCALES` (the compiler then lists every per-locale record), messages, fonts (RU layout only, so LT/EN pages don't preload Cyrillic), PL/RU home, missions list, two mission pages.
4. Guide (shared component), contact.
5. Legal pages.
6. SEO (sitemap, alternates, llms.txt), analytics check.
7. Review of texts → release with the app (W-6).

## 7. Status

**Step 1 done 2026-12-02** (city-alert-web, uncommitted). `LOCALES` is still `lt, en`; nothing visible changed except an added `x-default` hreflang (= EN).
- `i18n/locale.ts`: `LOCALE_INFO` (switcher label, fallbacks, home), `localeChain()`; `oppositeLocale` removed.
- `i18n/routeMap.ts`: `RoutePair` takes any locale; `LOCALE_PATHS` (missions, privacy), `missionHref()`, `alternateLanguageUrls()` — every page's `alternates.languages` now comes from it (was hand-written per page).
- `LanguageSwitcher` loops over `LOCALES`; `locale_pill_*` messages removed.
- Path/label ternaries `locale === "en" ? … : …` → `Record<Locale, …>` (Header, ConsentBanner, MissionCard, MissionDetail purchase, MissionsPreview, StatsSection, formatDuration, BurtininkasCtaCards, loadPublicMission); hero image alt → messages; mission visibility → `VISIBLE_CODES` / `isMissionVisible()`.
- Left on purpose: LT/EN-only product logic (pricing tickets, promo banner, wizard bundle cards in MissionsList/MissionsPreview — PL/RU render none), `missionFaq(locale: "lt" | "en")` (fails to compile for PL/RU → decide in step 3), carousel images (step 2).
- Tests: `routeMap.test.ts`, `missionsAllowlist.test.ts`, `LanguageSwitcher.test.tsx`; suite 18 files / 246 green, `tsc` clean, `next build` 68 pages, hreflang checked in `out/`.
- E2E: the web has no Playwright yet — adding it is a new dev dependency (ask first); planned for step 3 when PL/RU pages exist.

**Step 3 built 2026-12-02** (uncommitted): `LOCALES` = lt, en, pl, ru. PL/RU messages, navigation, layouts (RU loads Inter latin+cyrillic only), all §1 pages incl. legal translations; Vilnius wizard = BurtininkasLanding config `vilniusWizardPlRuContent.ts` (no fairy, no purchase); London = `missionsContent` london_pl/ru; shared page bodies `components/pages/*` + `GuidePage` (EN moved to them); sitemap + llms.txt; city-alert-tools `generate_public_missions.py --languages pl,ru` (app list fallback, `activeFromBuild` = active). Unit 18 files green; Playwright `npm run test:e2e` (loopback-only firewall) — legal-page and font tests last ran against a stale `out/`.
- Found, not fixed: `font-headline` is never compiled (Tailwind v4 ignores tailwind.config.ts without `@config`) → all headings are Inter on every locale; EN purchase terms link `/en/rules/terms` 404s (should be `/rules/terms`); app list has `bernardinai_wizard_pl/ru` `locked: true` while the web shows them free.
- Build blocker: the running dev server is Next 16.1.1 while node_modules has 16.4.3; its `.next/dev/types` break `next build` type-check → restart `npm run dev`.
