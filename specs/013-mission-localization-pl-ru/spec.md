# Mission Localization: Polish and Russian (Stage 1 — Content)

**Feature Branch**: `013-mission-localization-pl-ru`
**Created**: 2026-11-10
**Status**: App side released in prod2 (language registry, plurals, PL/RU missions from build 161); remote mission list has them since data `75a0adf` (2026-12-02), wizard PL/RU still `locked: true` (open, S2-6). Website PL/RU built locally, uncommitted (`web-plan.md`). (status updated 2026-12-03)
**Input**: "Prepare the app for Polish and Russian. Stage 1 is content: the missions *Nuotykis Londone* and *Bernardinų burtininkas* adapted to both languages. Decide what is translated directly and what must be adapted (e.g. the *Batuotas katinas* jigsaw, the heart crossword), and which images must be replaced."

Per-task detail with PL/RU proposals: [content-inventory.md](./content-inventory.md).

---

## 1. Scope

| In scope (stage 1) | Out of scope (stage 2+) |
|--------------------|--------------------------|
| PL and RU task files for `london` and `bernardinu_burtininkas` (+ `_extended`) | App UI strings (`i18n/locales/*`), language picker |
| Mission meta in `missions.json` (title, descriptions, team-name screens, route) | Mission list filtering, mission codes in released builds |
| New images that carry text, new jigsaw/crossword images, new Morse audio | Backend changes (AI prompts are not user-facing, see §4.6) |
| PL/RU timepointer collections used by London (8 packages) | Legal texts, web site, store listings |
| Content rules for answers (diacritics, `ё`) | Answer normalization code (listed in §5 as app dependency) |

**Open scope question:** `vilnius_kuprine` (free intro, ~200 words meta + 5 tasks) ends with a link to *Bernardinų burtininkas* (`endPage`). Without it, PL/RU players get no free entry into the wizard family. Recommendation: include it in stage 1.

## 2. Sources and Base Text

Both missions already have English versions that fixed several LT errors and replaced Lithuania-only references. Translators should use **EN as the base text** and LT only for local references.

| Mission | LT (code) | EN (code) | Where the task file lives |
|---------|-----------|-----------|----------------------------|
| London | `london` | `london_en` (`folder: london`) | **Bundled only** — `city-alert/config/missions/london*.json`; not in `remoteMissions` |
| Bernardinai wizard | `bernardinu_burtininkas` | `bernardinai_wizard_en` (`folder: bernardinu_burtininkas`) | Remote — `city-alert-data/v1/tasks/` + bundled copy |

Images: `city-alert-data/v1/img/london/`, `.../bernardinu_burtininkas/`, `.../shared/`. Audio: `v1/audio/bernardinu_burtininkas/`.

**Volume** (words, excluding AI prompts and answers): London tasks ~400 + meta ~115; wizard tasks ~1,090 + extended ~170 + meta ~175; intro mission ~520 + ~195. London collections ~1,160 (mostly names and years; companies need only the question line).

## 3. Classification

Every content item is one of:

| Class | Meaning | Who |
|-------|---------|-----|
| **T** — translate | Plain text, mechanics do not depend on language | Translator |
| **A** — adapt | Answer or puzzle depends on letters or on Lithuanian culture; needs a new answer chosen per language | Content author + native check |
| **I** — new image | Image contains language text or letters | Image generation |
| **S** — new audio | Audio encodes a word | `sound.py`-style Morse script |
| **N** — no change | Language-neutral (photos, numbers, math, chess, matches) | — |

### 3.1 Summary — London (17 tasks)

| Class | Tasks |
|-------|-------|
| A | 1, 8, 10 (Wordle answers); 5 (Holmes jigsaw: PL reuses EN image, RU needs new); 82 (answer "0" + word) |
| I | Wordle example inline image (`lietuva.jpg`) — bundled asset; RU Holmes jigsaw |
| T | all carousels, rewards, 2, 51 task text, 4, 6, 7, 11, 12 text |
| Collections | `england`, `museums`, `companies`, `paintings`, `monarchs`, `football_clubs` + alternatives `fantasy`, `astronomy` → `pl/` and `ru/` |
| N | 4 (matches), 7 and 12 (roulette), 81 (9¾), all location photos |

### 3.2 Summary — Bernardinai wizard (23 + 7 tasks)

| Class | Tasks |
|-------|-------|
| A | 1, 9, 15 (Wordle); 2 (word ladder); 6 (jigsaw — *Batuotas katinas*); 8 (heart crossword); 13 (Morse word); 5, 12 (text answers); 24 (rock-paper-scissors name) |
| I | 15 images with book titles or letters (§4.3) |
| S | 13 — one new file serves PL and RU (§4.4) |
| T | 3, 7, 10, 14, 16, 17, 18, 19, 20, 21, 22, 23; extended 101–107 (one repeated text) |
| N | images for 7, 12, 14, 16, 23 puzzles; photo album 101–107 |

## 4. Findings

### 4.1 Letter-dependent mechanics must be rebuilt, not translated

Wordle, word ladder (chain), crossword, jigsaw-with-letters and Morse each encode the answer in letters. Rules for new answers:

- **Wordle** compares letters exactly (`utils/wordleHelpers.ts#checkWord()` — only `toUpperCase()`). `Ą` ≠ `A`, `Ё` ≠ `Е`. Use words **without Polish diacritics** and **without `Ё`**. RU typed answers also avoid **`Ь`/`Ъ`** — hard to type (e.g. ШЕКСПИР instead of НЬЮТОН). Multiple `answer` entries are alternatives picked at random (`app/task/[id].tsx` `wordleAnswer`), not accepted spellings.
- **Wordle length**: grid width = answer length. Short PL/RU words (WILK/ВОЛК = 4) make a task easier; keep `attempts`/`points` or lower both — leaderboards are per mission code, so balance is per language.
- **Text answers** (`utils/@taskHelpers.ts#normalizeAnswer()`) map LT diacritics and `ó ą ę`, but **not `ł ć ń ś ź ż` and not `ё`**. Until the app maps them (§5), list both spellings in `answer[]` (e.g. `"ЗЕЛЁНЫЙ", "ЗЕЛЕНЫЙ"`). Spaces are removed, case ignored.
- **Jigsaw**: the grid is fixed at 4×4 = 16 cells, letters plus the space between words (LT BATUOTAS␣KATINAS, ŠERLOKAS␣HOLMSAS). The answer must fill all 16 cells; a shorter one needs a different grid (RU Шерлок Холмс = 12 → 4×3).
- **Chain**: each word differs from the previous by one letter; clues should stay fairy-tale themed.
- Players type on their own keyboard. RU players need a Cyrillic layout — normal for the audience, but the intro text should not ask for Latin input.

### 4.2 Lithuania-only references to replace

| Task | LT reference | Why it fails | EN solution | PL/RU direction |
|------|-------------|--------------|-------------|-----------------|
| wizard 8 | Eglė ir Žilvinas; Augustas ir Barbora | LT legend / history | dropped | PL: keep Zygmunt August i Barbara (shared PL–LT history). RU: Наполеон и Жозефина |
| wizard 6 | *Batuotas katinas* | LT title is in the image letters | *Alice in Wonderland* | See §6 decision D1 |
| wizard 24 | *vaskiči* | LT word | rock-paper-scissors | PL *papier, kamień, nożyce*; RU *камень, ножницы, бумага* |
| wizard 4 | Čiurlionis, Dobužinskis | names only | transliterated | PL *Czurlanis*, *Dobużyński*; RU *Чюрлёнис*, *Добужинский* (drag sort — `ё` is fine here) |
| London 1 | example LATVIJA/LIETUVA | LT words in image | KINGDOM/KITCHEN | new example image per language |

### 4.3 Images that must be regenerated

All are generated book covers / open books with a title, or puzzles with letters. Same style, new text. EN already has its own versions (in brackets) — PL/RU need `*_pl` / `*_ru` files.

| # | LT file (EN file) | Text on image | Used in |
|---|-------------------|---------------|---------|
| 1 | `pasaku_gyvunas.webp` (`fairy_tale.webp`) | cover "Pasakų gyvūnas" | wizard 1 start |
| 2 | `slibinas.webp` (`dragon.webp`) | open book "Slibinas" | wizard 1 reward |
| 3 | `daile.webp` (`art_history.webp`) | cover "Dailės istorija" | wizard 4 start |
| 4 | `pasakos.webp` (`book.webp`) | cover "Pasakos" | wizard 6 start |
| 5 | `katinas.png` (`alice.png`) | jigsaw letters | wizard 6 task |
| 6 | `batuotas.webp` (EN has no reward) | open book "Batuotas katinas" | wizard 6 reward |
| 7 | `sforca.webp` (`love.webp`) | cover "Meilės kryžiažodis" | wizard 8 start |
| 8 | `sirdis.jpg` (`heart.png`) | empty crossword grid (layout = answers) | wizard 8 task |
| 9 | `sirdis_answer.png` (`heart_answer.png`) | solved crossword | wizard 8 reward |
| 10 | `gyvunas.webp` (`animal.webp`) | cover "Gyvūnas" | wizard 9 start |
| 11 | `vilkas.webp` (`wolf.webp`) | open book "Geležinis vilkas" | wizard 9 reward |
| 12 | `elfas.webp` (`gnome.webp`) | open book "Elfas" | wizard 13 reward |
| 13 | `isradimai.webp` (`inventions.webp`) | cover "Išradimai" | wizard 18 start |
| 14 | `menesiai.webp` (`months.webp`) | open book "Dvylika mėnesių" | wizard 22 start |
| 15 | `sostas.webp` (`throne.webp`) | open book "Karaliaus sostas" | wizard 24 start |
| 16 | `napoleonas.webp` (**EN uses the LT image**) | cover "Napoleonas" | wizard 21 start |
| 17 | `holmsasv3.png` (`holmesv2.png`) | jigsaw letters | London 5 — PL reuses `holmesv2.png` (SHERLOCK HOLMES); RU new |
| 18 | `assets/images/lietuva.jpg` (`kitchen.jpg`) | Wordle example | London 1, wizard 1 — **bundled in the app** (§5) |

Checked and language-neutral: suitcase, wand, glasses, flasks/equations, matches, chess, battleship, wheel, grass, carpet, radio, photo album, stone heads, all London photos (English signage is part of the place).

### 4.4 Morse audio (wizard 13)

**Superseded 2026-11-26 (§4.8): PL WILK `wilk.wav`, RU ВОЛК `volk.wav`.** Earlier text kept for history:

LT `elfas.wav` = ELFAS, EN `gnome.wav` = GNOME. Proposal: **PL GNOM, RU ГНОМ — one audio file**. The Russian Morse codes for Г, Н, О, М are the same as for G, N, O, M (`−−· −· −−− −−`). The RU task text must show a **Cyrillic** Morse table (at least the four letters plus decoys); PL keeps the Latin table. New file e.g. `gnom.wav`, generated with the existing knock-sound script approach (`sound.py` in the workspace root).

### 4.5 London collections are keyed by app language

`utils/collectionLoader.ts` picks `config/packages/<lang>/` by `getLanguage()`, and `Language` is `'lt' | 'en'` (`i18n/types.ts`). Stage 1 prepares `pl/` and `ru/` JSON files; they only load once stage 2 adds the languages. `museums` in EN has only the 2 inventions sets — base PL/RU on LT (4 sets, dinosaur images exist in `shared/museums/`).

### 4.6 Photo tasks

- `photoValidation.prompt` is sent to the AI; the backend system prompt is LT and the AI `message` is not shown on the failure screen (`components/task/TaskFailedScreen.tsx` does not read it). Keep the EN validation prompts as they are.
- `transformationPrompt`: reuse EN. London 51 writes `{team_name}` on shirts and scarves — Cyrillic or Polish diacritics in a team name may render badly in the image model. Test with sample names before release.

### 4.7 Errors in the source to fix first

| Where | Problem | Fix |
|-------|---------|-----|
| London 2 (LT) | text says "priešais Vestminsterio tiltą", carousel says London Eye | EN already fixed |
| London 8 (LT) | carousel "3 minutes", `time: 4` | EN fixed |
| London 10 (EN) | "8 attempts", `attempts: 9` | fix EN too |
| London `teamName` (LT) | "Spauskitę", "pakliutį" | typos |
| wizard 19 (LT) | "pradinės dviejų taškų sumos", `points: 5` | EN fixed ("five") |
| wizard 21 | LT and EN coordinates differ (~25 m) | confirm which point is right |
| wizard 21 (EN) | uses LT-text `napoleonas.webp` | new `napoleon.webp` for EN as well |
| leftover "you have N minutes / attempts" lines missed by app commit `4172c09` "time remove" | wizard 9 (LT, EN), 13 (LT "10 minučių"), 20 (LT, EN); London 8 (LT, EN), 10 (EN) | drop them in PL/RU; confirm and remove in LT/EN |
| wizard 4 (EN) | "arrange chronologically by the artists' dates of birth", but `order` is Čiurlionis 1, Leonardo 2 | PL/RU follow the LT wording (recognise and order) |
| collection `monarchs` (LT, EN) | Oliver Cromwell (1653–1658) listed among monarchs | rename the question ("rulers") or replace the entry |
| data repo behind the app | `city-alert-data` `v1/tasks/bernardinu_burtininkas*.json` and `bernardinai_wizard_en*.json` still have the time lines removed in the app (`prod2`, `4172c09`) | intended: kept for released builds until the new Android release. Translate from the **app copy**; data is synced later |

### 4.8 Wizard rework (decided 2026-11-26)

The PL/RU missions are a trial and content preparation for Polish cities, so they stress Vilnius history. Applied to `bernardinai_wizard_{pl,ru}.json` and `missions.json` on the `city-alert-data` branch `translations`.

| Task | Before | Now |
|---|---|---|
| title | Czarodziej z Ogrodu Bernardyńskiego / Бернардинский волшебник | **Wileński czarodziej / Вильнюсский чародей** (description follows) |
| 1 | — | basilisk: PL BAZYLISZEK (D-7), RU ВАСИЛИСК |
| 6 jigsaw | Królewna Śnieżka / Снежная королева | **Czerwony Kapturek** (4×4, no blank) / **Красная Шапочка** (4×4, 2 blanks) |
| 8 crossword | PL "… i Julia"; RU Руслан и Людмила | PL SERCE: Shrek, Bestia, Barbara, Kopciuszek, Napoleon — clue **"… i Walewska"**; RU СЕРДЦЕ: **Сигизмунд** (… Август и Барбара), Ромео, Шрек, Чудовище, Принц, Жозефина |
| 9 Gediminas monument | wolf Wordle | **"Historia / История" timepointer, PL and RU only** (EN unchanged): Gediminas 1316, Algirdas + Kęstutis 1345 (one card), Jogaila 1377, Vytautas 1392 — the years are on the monument; shown in the result (`event.text`) |
| 13 Morse | GNOM / ГНОМ, `gnom.wav` | **WILK / ВОЛК**, `wilk.wav` / `volk.wav` (in `v1/audio/<mission code>/` — audio is looked up by code, images by `folder`); PL table gets W; reward = Iron Wolf book (`wolf_*.webp`) |
| 15 | — | carpet: PL DYWAN, RU КОВЕР |

Generated files come from `city-alert-tools` (`npm run wizard:assets`, see its README): crosswords, jigsaws, Morse audio, Wordle examples (`wordle_pl.jpg` / `wordle_ru.jpg` into `city-alert/assets/images` + `ASSETS_IMAGES`), and the fixed LT `sirdis` (row 1 said ŠIRDIS instead of ŠREKAS; now ŠREKAS, DŽULJETA as in Klaipėda's `sirdis3`).

Book images still to produce, per language: new illustrations `basilisk`, `tale` (Red Riding Hood); open books with title from text-free OpenAI images `wolf` (Żelazny Wilk / Железный волк), `months`, `throne`; book with pocket watch `napoleon`, `inventions`; green-book covers via `covers.json` `fairy_tale`, `art_history`, `book`, `love`, `history`. No longer needed: `animal`, `gnom`.

### 4.9 Vilnius kuprinė (D3, started 2026-11-26)

Images with LT text, to regenerate per language (the other 17 are language-neutral): `raides_klausimas`, `raides_atsakymas`, `gyvunas`, `feniksas`, `kuprine`, `atidaryta` (`.webp`, folder `vilnius_kuprine`). The fairy's name is translated by meaning: LT *Vėtrūnė Išsiblaškėlė* → PL *Wietrzyca Roztrzepana*, RU *… Растеряша* (first name proposed: Искорка). Task 1 (letters in number words) gets answer 10 in PL and RU (Trzynaście, Тринадцать); task 2 Wordle FENIKS / ФЕНИКС.

| Image | PL | RU |
|---|---|---|
| `raides_klausimas` | „Zadanie z magii liter“ | „Задача буквенной магии“ |
| `raides_atsakymas` | title + „Trzynaście ma 10 liter.“ | title + „Тринадцать — 10 букв.“ |
| `gyvunas` | „Magiczne zwierzę“ / „To magiczne zwierzę słynie z…“ | „Волшебное существо“ / „Это волшебное существо славится…“ |
| `feniksas` | „Feniks słynie z:“ Odrodzenia z popiołów. / Odwagi i wierności. / Światła, które nigdy nie gaśnie. / Ciepła, które dodaje sił innym. | „Феникс славится:“ Возрождением из пепла. / Смелостью и верностью. / Светом, который никогда не гаснет. / Теплом, которое придаёт силы другим. |
| `kuprine`, `atidaryta` | book „Podstawy magii“, label „Wietrzyca Roztrzepana, uczennica klasy 3a Szkoły Wróżek“ | book „Основы магии“, label „Искорка Растеряша, ученица 3«А» класса Школы фей“ |

## 5. App Dependencies (stage 2, listed so content is not blocked by surprise)

| # | Dependency | Source | Effect on content |
|---|-----------|--------|-------------------|
| D-1 | Mission list shows every non-`_en` mission in LT mode | `app/challenges/index.tsx` `isEnglishMission` | PL/RU entries stay `active: false` forever — released builds would list them among LT missions. Solved by `activeFromBuild` (§5.1, decided 2026-11-26). Task files and images can be pushed early (only referenced from `remoteMissions`) |
| D-2 | `Language = 'lt' \| 'en'` | `i18n/types.ts`, `collectionLoader.ts` | PL/RU collections and UI need the new languages |
| D-3 | Inline `[img source=...]` loads only bundled assets | `utils/textWithLinks.tsx` `ASSETS_IMAGES` | PL/RU Wordle example image ships with an app build |
| D-4 | `normalizeAnswer()` lacks `ł ć ń ś ź ż ё` | `utils/@taskHelpers.ts` | until fixed, list spelling variants in `answer[]` |
| D-5 | `checkWord()` exact letters | `utils/wordleHelpers.ts` | Wordle answers without diacritics/`ё` (or app maps them) |
| D-7 | Wordle cells have a fixed width (36 + 4 margin for ≥ 8 letters) and the row does not wrap | `components/task/WordleInput.tsx#getCellSize()` | 10 letters = 400 dp, wider than a 360 dp phone; 9 letters (Klaipėda KARLSONAS) is the current limit. PL BAZYLISZEK (wizard 1) needs a smaller cell size for ≥ 10 letters — it ships in the build that adds PL anyway |
| D-6 | London is bundled-only | `services/missionLoader.ts` | **Decided 2026-11-26: bundle.** London hardly changes, so `london_pl.json` / `london_ru.json` live in `city-alert/config/missions/` (registered in `BUNDLED_MISSIONS` in stage 2); `london*.json` removed from `city-alert-data/v1/tasks` (they were copies the app never read). Meta entries stay in `v1/missions.json` (`activeFromBuild`); images stay in `v1/img/london/`. Wizard PL/RU are bundled the same way (user, 2026-11-26): `bernardinai_wizard_{pl,ru}(_extended).json` in `config/missions`; added to `remoteMissions` only when a content update must reach players without a release |

### 5.1 D-1 solution: `activeFromBuild` (decided 2026-11-26)

Released builds read only `active` and treat every code without `_en` as Lithuanian, and they stay on phones for a long time. So PL/RU missions are switched on with a field only new builds read; a forced update (`url.json` `minBuild`) is not used for this.

**Data (`v1/missions.json`), PL/RU entries:**

| Entry | New build | Released build |
|---|---|---|
| `"active": false, "activeFromBuild": 160` | shown when its build number ≥ 160 | hidden |
| `"active": false`, no `activeFromBuild` (or `null`) | hidden | hidden |

- **Switch off quickly:** delete the `activeFromBuild` line (or set `null`). `0` is **not** off — it would mean "from build 0", i.e. every new build.
- **Testers only:** a number above the released build.
- **How fast:** `missions.json` is fetched on every data sync with a `?_t=` cache-bust, so a change applies once the Cloudflare Pages deploy finishes and reaches each player at their next app start. A player offline or without a restart keeps the old list until the next sync.
- **Game in progress:** `challengeData` and the current mission's tasks are persisted (`store/useGameStore.ts` `partialize`), and the sync does not clear them when the mission leaves the list, so a started game continues (checked in code, not on a device).

**App (the build that adds PL/RU):**

1. One shared rule `isMissionVisible(mission, build)` = `active === true || (activeFromBuild is a number && build >= activeFromBuild)`, used in both places that filter today: `services/dataSync.ts` (drops inactive missions before caching) and `app/challenges/index.tsx` (`activeChallenges`, plus the `!challenge.active` check on tap).
2. Mission language from the code suffix: `_en` → EN, `_pl` → PL, `_ru` → RU, none → LT; the list shows only missions of the app language. Mail language in spec 014 (`feedbackMailLocale`) follows the same suffixes, PL/RU falling back to EN until they have copy.
3. PL and RU in the language picker (D-2).

**Implemented 2026-11-26 (app, not committed):** `utils/missionVisibility.ts` — `isMissionVisible` (sync filter in `services/dataSync.ts`, mission list and tap check in `app/challenges/index.tsx`, `components/MissionCard.tsx`), `missionLanguage` (`language` field → code suffix → LT), `currentAppBuild` (development builds count as newer than any release). PL/RU entries: `"language"`, `"activeFromBuild": 161`, in both `city-alert-data/v1/missions.json` and the bundled `config/missions.json`; `DEV_USE_BUNDLED_MISSION_LIST = __DEV__` makes dev builds read the bundled list. The data tests below live in the app (`__tests__/data/missionListLanguages.test.ts`, checks both lists) because `city-alert-data` has no vitest installed.

**Data tests (`city-alert-data`):**

1. `activeFromBuild` is a positive integer, `null` or absent — `0`, negative numbers and strings fail.
2. Every `_pl` / `_ru` mission has `active: false`.

### 5.2 Stage 2 — App: decisions (2026-11-26)

Principle: **built for N languages.** PL/RU are the first of more. One language registry instead of `=== 'lt'` / `=== 'en'` checks (15+ places today), a fallback chain instead of "the other language", `Intl` for plurals and dates (PL/RU have one/few/many; `utils/plural.ts` knows only one/many), per-language folders found by code.

| # | Question | Decision |
|---|---|---|
| S2-1 | Missions shown to a PL user | **Only `_pl` missions** (London PL follows soon); no EN fallback in the list |
| S2-2 | Mission language marker | **`language` field** in `missions.json`; code suffix as fallback for entries without it |
| S2-3 | Change language during a game | **Not allowed** — mission content differs per language; the picker is locked while a mission is in progress |
| S2-4 | Wordle word lists, London collections PL/RU | London collections AI-prepared, user reviews. **No PL/RU Wordle word lists** (`worlde.json` is used only when a Wordle task has no answer — only the unused `worlde` mission) |
| S2-5 | Audience | Lithuania only for now (no new store countries) |
| S2-6 | Backend texts (spec 014 mails etc.) | later stage; PL/RU missions **free while testing** and until the web page is ready (check how free is set: drafts have `locked: true`) |
| S2-7 | Web (`city-alert-web`) PL/RU | needed for traffic, after the app release |
| S2-8 | Release | PL and RU in **one build**; mission content goes out earlier with `active: false` + `activeFromBuild` (§5.1) |
| S2-9 | Language picker | **Four chips LT / EN / PL / RU** for now; a better picker later after trying it in Storybook |
| S2-10 | Selling a mission code on the web in its own language only (RU mission in Russian, etc.) | open legal question — see note below |
| S2-11 | Store listings (App Store, Google Play) | later; the subscription screen is translated with the rest of `i18n` |
| S2-12 | Tutorial | **one component, texts in `i18n`** (replaces `TutorialLt` / `TutorialEn`) |
| S2-13 | Wordle with ё, ą, ł … | **no app change**: answers are chosen without such letters (as in LT); a data test refuses diacritics, ё and ł in Wordle answers of every non-LT language. Players type on the phone keyboard (`WordleInput` `TextInput`), so no keyboards are needed |
| S2-14 | Typed answers | `normalizeAnswer` (`utils/@taskHelpers.ts`) moves from the hand-made LT map to one rule for all languages: NFD, drop combining marks, `ł → l`. **LT must not change:** a regression test runs the old and the new function over every existing LT/EN answer (app and data) and requires identical results |

S2-10 note (not legal advice, to confirm): Lithuanian law asks for consumer information in Lithuanian; other languages may be added. A Russian mission page is fine as such, but the information needed to buy — price, terms, right of withdrawal, confirmation and invoice — should also be available in Lithuanian (e.g. checkout and terms in LT + mission language, invoice in LT).

## 6. Decisions Needed

| # | Question | Options | Recommendation |
|---|----------|---------|----------------|
| D1 | Wizard 6 jigsaw (must be 16 cells, see inventory §5) | PL: *Podróże Guliwera* or *Królewna Śnieżka*; RU: *Снежная королева* (Puss in Boots does not fit: 12/13) | **Changed 2026-11-26 (§4.8): PL *Czerwony Kapturek*, RU *Красная Шапочка*.** Earlier: PL *Królewna Śnieżka*, RU *Снежная королева*. Fairy-tale texts stay as in LT. PL needs spelling variants in `answer[]` (`ś ż`) |
| D2 | Mission codes | `london_pl`, `london_ru`, `bernardinu_burtininkas_pl`/`bernardinai_wizard_pl` … with `folder` set to the LT folder | Suffix codes + `folder`, same as EN; image names `*_pl.webp` / `*_ru.webp` in the existing folder |
| D3 | Include `vilnius_kuprine` intro | yes / later | yes (see §1) |
| D4 | Who checks PL/RU | native speaker per language | required for A-class items; AI translation is enough for a first T-class draft |

**D4 status (2026-11-29):** RU reviewed by the product owner (bilingual) — good overall, fixes done in place (London title „Лондонский тур“, tab „Онлайн“, „Ответить“, neutral „знаменитостей Великобритании“). PL: a native speaker will review; fixes so far from the owner's checks (Wordle/chain questions that gave the answer away, „Odpowiedz“, „Tyranozaur rex“).
| D5 | RU reference choices | — | prefer fairy tales and literature shared across the region; avoid Russian state or Soviet symbols |

## 7. Deliverables of Stage 1

1. `v1/tasks/{code}_pl.json`, `{code}_ru.json` (+ `_extended`) for both missions (and intro if D3 = yes).
2. Mission meta blocks in `missions.json` with `active: false` (D-1; switched on later with `activeFromBuild`, §5.1).
3. 16 images × 2 languages (§4.3, minus PL Holmes reuse) + 2 Wordle example images.
4. `wilk.wav` (PL), `volk.wav` (RU) — §4.8.
5. `config/packages/pl/*.json`, `ru/*.json` for the 8 London collections.
6. Source fixes from §4.7 applied to LT/EN.

## 7a. MVP Status (2026-11-10, `city-alert-data`, not committed)

| Done | Files |
|------|-------|
| Task files PL/RU | `v1/tasks/london_{pl,ru}.json`, `bernardinai_wizard_{pl,ru}.json` + `_extended` |
| Mission entries, **`active: false`** (hidden in released builds, D-1) | `v1/missions.json`: `london_pl`, `london_ru` (`folder: london`), `bernardinai_wizard_pl`, `bernardinai_wizard_ru` (`folder: bernardinu_burtininkas`), each after its EN entry |
| Collections PL/RU (8 each) | **moved 2026-11-26 to `city-alert/config/packages/{pl,ru}/`** (bundled like LT/EN). Remote collections are switched per name for every language and have no PL/RU bundled fallback, and the Wordle list is bundled-only. Removed from `city-alert-data`. The loader's `BUNDLED_COLLECTIONS` becomes language-generic in stage 2 |
| Morse audio | ~~`gnom.wav`~~ replaced by `wilk.wav` / `volk.wav` (§4.8); the old `gnom.wav` files are unused and can be deleted |
| Wordle example images | `wordle_pl.jpg` (ZAKON → ZAMEK), `wordle_ru.jpg` (ЗАКОН → ЗАМОК), made by `city-alert-tools/wordle/generate_wordle_example.py` (run by `npm run wizard:assets`) into `city-alert/assets/images/` + `ASSETS_IMAGES` in `utils/textWithLinks.tsx` |
| Legend source | `city-alert-data/docs/saltiniai/vle-baziliskas.md` |

Not in `url.json` `remoteMissions` / `remoteCollections` yet — nothing reaches players. Data tests: 1182 passed, 1 failed — the existing `birzu_burtininkas` `elfas.wav` bug, unrelated. New task media are checked only once a mission is `active`.

**Images still to produce** — current list in §4.8. Original list (referenced by the task files, in `v1/img/bernardinu_burtininkas/` unless noted), per language `_pl` / `_ru`: `fairy_tale`, `basilisk`, `art_history`, `book`, `jigsaw` (.png), `tale`, `love`, `heart` (.png), `heart_answer` (.png), `animal`, `wolf`, `gnom`, `inventions`, `napoleon`, `months`, `throne` (.webp unless noted) — 16 × 2. Plus `v1/img/london/holmes_ru.png` (4×3 grid, ШЕРЛОК␣ХОЛМС). PL London reuses `holmesv2.png`.

**Review later (noted 2026-11-26):** `config/packages/pl/*.json` use English name forms in places — e.g. `astronomy` "Isaac Newton" (Polish: Izaak Newton), Galileo (often Galileusz); check the PL collections for name forms. London RU task 1 Wordle has ДАРВИН / ШЕКСПИР without НЬЮТОН (6 letters, would match LT/EN/PL).

**Translation choices to review:** time-twister = PL *zmieniacz czasu*, RU *маховик времени* (Harry Potter terms); RU task names translated (LT/EN keep English London names); RU wizard 22 has one stepdaughter (Marshak); `fantasy` spell names follow EN, not the PL/RU Harry Potter editions.

## 8. Acceptance

- Every A-class item has a chosen answer reviewed by a native speaker; Wordle answers contain no `ą ć ę ł ń ó ś ź ż ё`, RU typed answers no `ь ъ`; jigsaw answers fill the grid exactly.
- Legend and history facts have a source file in `city-alert-data/docs/saltiniai/` (VLE first).
- No PL/RU task references an image with LT text (check with the existing `mediaFilesExist` data test).
- Morse audio decodes to WILK / ВОЛК with the table of each language (PL includes W).
- PL/RU missions not visible in released builds (D-1): `active: false` on every PL/RU entry, enforced by the data test in §5.1; shown in new builds only via `activeFromBuild`.
