# Content Inventory — London and Bernardinai Wizard (PL / RU)

Classes: **T** translate, **A** adapt, **I** new image, **S** new audio, **N** no change ([spec.md §3](./spec.md#3-classification)).
All A-class proposals are drafts for native-speaker review. Wordle answers deliberately avoid `ą ć ę ł ń ó ś ź ż ё`, and RU typed answers avoid `ь ъ` (hard to type) ([spec.md §4.1](./spec.md#41-letter-dependent-mechanics-must-be-rebuilt-not-translated)).

---

## 1. London (`london` → `london_pl`, `london_ru`, `folder: london`)

| ID | Place | Type | Class | LT | EN (base) | PL proposal | RU proposal |
|----|-------|------|-------|----|-----------|-------------|-------------|
| 1 | Westminster Bridge | wordle | A, I | NIUTONAS / DARVINAS | NEWTON / DARWIN / NELSON | NEWTON / DARWIN | ДАРВИН / ШЕКСПИР (no `Ь`) |
| 1 | — intro | inline img | I | `lietuva.jpg` (LATVIJA vs LIETUVA) | `kitchen.jpg` | new bundled image, PL words | new bundled image, RU words |
| 2 | London Eye | photo | T | text wrongly says Westminster Bridge | fixed | from EN | from EN |
| 3 | Parliament | timepointer `england` | T (collection) | — | — | `pl/england.json` | `ru/england.json` |
| 4 | Westminster Abbey | text (matches) | N + T | 1+4=5 | same | same answer | same answer |
| 41 | South Kensington | timepointer `museums` | T (collection) | 4 sets | 2 sets | from LT (dinosaurs + inventions) | from LT |
| 5 | Buckingham | jigsaw | A, I | `holmsasv3.png`, ŠERLOKAS HOLMSAS | `holmesv2.png`, SHERLOCK HOLMES | **reuse `holmesv2.png`**, "Sherlock Holmes" | new image, "Шерлок Холмс" — 12 cells, so a 4×3 grid instead of 4×4 |
| 51 | Soho | photo | T | — | — | from EN; test `{team_name}` with PL diacritics | from EN; test Cyrillic `{team_name}` |
| 6 | Piccadilly | timepointer `companies` | T (collection) | question line only | — | 1 line × 34 sets | 1 line × 34 sets |
| 7 | Leicester Sq. | roulette | T | — | — | — | — |
| 8 | Trafalgar | wordle | A | ROMEO / HAMLETAS; "3 min" vs `time: 4` | ROMEO / JULIET / HAMLET | ROMEO / HAMLET | РОМЕО / ГАМЛЕТ |
| 11 | National Gallery | timepointer `paintings` | T (collection) | painter names | — | PL names | RU names |
| 81 | King's Cross | text | N + T | 9 3/4 variants | same | same | same |
| 81 alt | — | timepointer `fantasy` | T (collection) | — | — | PL spell names (PL HP edition) | RU spell names (RU HP edition) |
| 82 | Greenwich | text | A | "0", "Nulis" | "0", "Zero" | "0", "zero" | "0", "ноль", "нуль" |
| 82 alt | — | timepointer `astronomy` | T (collection) | — | — | — | — |
| 83 | Wembley | timepointer `football_clubs` | T (collection) | country names | — | — | — |
| 9 | Tower of London | timepointer `monarchs` | T (collection) | "2022–dabar" in data | — | "2022–obecnie" | "2022–наст. время" |
| 10 | Tower Bridge | wordle | A | BEBRAS / BARSUKAS | BEAVER / WILDCAT / BADGER; EN says "8 attempts" (`attempts: 9`) | BOBER / BORSUK | БОБР / БАРСУК |
| 12 | St Paul's | roulette | T | — | — | — | — |

Mission meta (`missions.json`): `title`, `description`, `longDescription` (route list), `start`, `finish`, `teamName` (LT has typos "Spauskitę", "pakliutį"; uses bundled `shield_icon.jpg` / `photo_icon.jpg` — neutral).

---

## 2. Bernardinai Wizard (`bernardinu_burtininkas` → `_pl`, `_ru`, `folder: bernardinu_burtininkas`)

| ID | Name | Type | Class | LT answer / item | EN | PL proposal | RU proposal | Images to make |
|----|------|------|-------|------------------|----|-------------|-------------|----------------|
| 1 | Pasakų gyvūnas | wordle | A, I | SLIBINAS | DRAGON | **BAZYLISZEK** (10 — needs D-7 in the PL build; fallback SMOK) | **ВАСИЛИСК** (8) | cover "Strażnik podziemi" / "Страж подземелья"; open book "Bazyliszek" / "Василиск" with a basilisk; Wordle example |
| 2 | Trys išminčiai | chain | A | ŠILKAS–VILKAS–PILKAS–PULKAS | WOOL–WOOD–HOOD–HOOK | LAS–LIS–LOS–NOS (see §3) | ВОСК–ВОЛК–ПОЛК–ПОЛЕ (see §3) | — |
| 3 | Dobužinskio rėmas | photo | T | — | — | — | — | — |
| 4 | Valdovų rūmai | timepointer | T, I | Čiurlionis, Leonardas da Vinčis, Van Gogas, Dobužinskis | Leonardo da Vinci, Van Gogh, Dobuzhinsky | Czurlanis, Leonardo da Vinci, Van Gogh, Dobużyński | Чюрлёнис, Леонардо да Винчи, Ван Гог, Добужинский | cover `art_history` |
| 5 | Katedros aikštė | text | A | Laikrodis | Watch / Clock (+ articles) | Zegar, Zegarek | Часы | — |
| 6 | Pasaka | jigsaw | A, I | Batuotas katinas | Alice in Wonderland | **Królewna Śnieżka** + variants "Krolewna Sniezka", "Królewna Sniezka", "Krolewna Śnieżka" (D1 decided) | **Снежная королева** (D1 decided) | cover `book`, jigsaw, reward open book |
| 7 | Akiniai | text | T | 5 | 5 | 5 | 5 | — |
| 8 | Meilės kryžiažodis | crossword | A, I | ŠIRDIS | HEART | SERCE (see §4) | СЕРДЦЕ (see §4) | cover `love`, empty grid, solved grid |
| 9 | Gedimino paminklas | wordle | A, I | VILKAS | WOLF | WILK | ВОЛК | cover `animal`, open book "Żelazny Wilk" / "Железный волк" |
| 10 | Pilių maketas | photo | T | — | — | — | — | — |
| 12 | Bernardinų tvenkiniai | text | A | ŽALIA | GREEN | Zielony, Zielona, Zielen, Zieleń | Зелёный, Зеленый | — |
| 13 | Radijo imtuvas | audio | A, S, I | ELFAS (`elfas.wav`) | GNOME (`gnome.wav`) | GNOM — Latin Morse table | ГНОМ — **Cyrillic** Morse table | `gnom.wav` (shared), open book "Gnom" / "Гном" |
| 14 | Degtukai | text | N + T | 3+6=9, 3+5=8 | same | same | same | — |
| 15 | Transporto priemonė | wordle | A | KILIMAS | CARPET | DYWAN | КОВЕР (no `ё`; players who type КОВЁР get a grey letter until app D-5) | — |
| 16 | Šachmatai | text | T | D6; reward "žirgas d6" | "knight to d6" | "skoczek na d6" | "конь на d6" | — |
| 17 | Laivų mūšis | bomb | T | — | — | — | — | — |
| 18 | Laiko atsuktuvas | timepointer | T, I | Kompasas (2-as a. pr. m. e.), Knygų spaudos presas, Teleskopas, Oro balionas | Compass (2nd century BC), Printing press, Telescope, Hot air balloon | Kompas (II w. p.n.e.), Prasa drukarska, Teleskop, Balon na ogrzane powietrze | Компас (II в. до н. э.), Печатный станок, Телескоп, Воздушный шар | cover `inventions` |
| 19 | Laimės ratas | roulette | T | LT says "dviejų taškų", `points: 5` | "five points" | from EN | from EN | — |
| 20 | Batukai | photo | T | — | — | — | — | — |
| 21 | Napoleonas | photo | T, I | coordinates differ from EN | uses LT image | — | — | cover "Napoleon" / "Наполеон" (+ EN) |
| 22 | Šuniukai | photo | T, I | "Dvylika mėnesių" | "The Twelve Months" | "Dwanaście miesięcy" | "Двенадцать месяцев" | open book `months` |
| 23 | Matematinė lygtis | text | N + T | 18 | 18 | 18 | 18 | — |
| 24 | Karaliaus sostas | photo | T, I | "vaskiči" | rock-paper-scissors | "papier, kamień, nożyce" | "камень, ножницы, бумага" | open book `throne` |
| 101–107 | Fotoalbumas | matchmaker | T | 1 repeated start text + 1 task text | — | — | — | — (place photos) |

Mission meta (`missions.json`): `title`, `description`, `longDescription`, `start`, `finish`, `details`, `beforeTeamName`, `teamName`, `afterTeamName` (image `atidarytasv2.webp` — neutral).

---

### Wizard 1 — Vilnius Basilisk (PL, RU)

The dragon becomes the **Vilnius basilisk**. Source: VLE, saved in `city-alert-data/docs/saltiniai/vle-baziliskas.md`. The legend was recorded in the 18th century by A. I. Naramovskis and set in the reign of Sigismund Augustus. The basilisk lived in the dungeons of Bokšto hill beside the city wall (Bokšto / Subačiaus / Bastėjos streets), **not in Gediminas castle**, and died from its own gaze reflected in a mirror-polished shield. LT and EN stay unchanged.

PL: BAZYLISZEK has 10 letters, 400 dp at the current cell size (`components/task/WordleInput.tsx#getCellSize()`). PL needs a new build anyway (D-1, D-2), so the smaller cell size (D-7) ships in the same build. If D-7 is not done, fall back to SMOK with cover "Strażnik skarbu".

Drafts (native check pending):

| Field | RU | PL |
|-------|----|----|
| Cover | Страж подземелья | Strażnik podziemi |
| Start carousel 1 | Возле памятника Миндаугасу на обложке волшебной книги проступила надпись: «Страж подземелья». Откройте книгу — вас ждёт новое задание. | Przy pomniku Mendoga na okładce magicznej księgi pojawił się napis: „Strażnik podziemi”. Otwórzcie księgę – czeka was nowe zadanie. |
| Task | Кто прятался в подземельях у старой городской стены Вильнюса? | Kto ukrywał się w podziemiach przy wileńskich murach obronnych? |
| Reward | Книга открылась на старинной вильнюсской легенде. Во времена Сигизмунда Августа в подземельях у городской стены жил василиск, убивавший взглядом. Одолели его зеркалом: василиск увидел собственный взгляд и погиб. | Księga otworzyła się na starej wileńskiej legendzie. Za czasów Zygmunta Augusta w podziemiach przy murach miasta mieszkał bazyliszek, który zabijał wzrokiem. Pokonano go lustrem – bestia ujrzała własne spojrzenie i padła martwa. |

The Wordle rules, the example and the attempts line are translated from EN.

Basilisk ≠ dragon (PL *smok*, RU *дракон*), so the SMOK fallback cannot reuse the basilisk legend texts. Image prompt (per VLE): rooster-like creature with a crest and shining eyes, rooster or dragon wings and legs, serpent body, lizard tail ending in a triangle or three spikes; in a dark dungeon by a stone wall; not the existing three-headed dragon.

## 3. Word Ladder Proposals (wizard 2)

Rule: each word differs from the previous by one letter. Theme: fairy tales.

**PL — LAS → LIS → LOS → NOS**
1. Gdzie Czerwony Kapturek spotkał wilka? — LAS
2. Chytry rudy bohater wielu bajek? — LIS
3. Bilet na loterię to inaczej …? — LOS (the clue must not contain the root, e.g. not "losujesz")
4. Co rosło Pinokiowi, gdy kłamał? — NOS

3-letter words make the ladder easier than LT (6) and EN (4). 4-letter alternative, no diacritics:

**PL alt — KURA → KORA → KOZA → KOSA** (U→O, R→Z, Z→S)
1. Kto w bajce znosił złote jajka? — KURA
2. Co okrywa pień drzewa? — KORA
3. Czyj głos naśladował wilk, żeby wejść do chatki koźlątek? — KOZA
4. Czym kosi się trawę? — KOSA

**RU — ВОСК → ВОЛК → ПОЛК → ПОЛЕ** (replaces СОН–СОМ–ДОМ–ДЫМ; keeps two LT clues)
1. Из чего делают свечи? — ВОСК
2. Кто в сказке ловил рыбу хвостом? — ВОЛК (the same tale as LT clue 2: «Лисичка-сестричка и серый волк»)
3. Короля на войну сопровождает … солдат? — ПОЛК (same as LT clue 4)
4. Где растёт пшеница? — ПОЛЕ

Steps: С→Л, В→П, К→Е. No `ь ё`.

## 4. Heart Crossword Proposals (wizard 8)

The grey column spells the answer; each row is the missing partner of a couple. Rows may shift left/right, so the grey letter can sit anywhere in the word. Grid images are drawn from the final list.

**PL — SERCE**

| # | Clue | Answer | Grey letter |
|---|------|--------|-------------|
| 1 | … i Fiona | SHREK | **S** (1) |
| 2 | Piękna i … | BESTIA | **E** (2) |
| 3 | Zygmunt August i … | BARBARA | **R** (3) |
| 4 | … i Książę | KOPCIUSZEK | **C** (4) |
| 5 | … i Julia | ROMEO | **E** (4) |

**RU — СЕРДЦЕ**

| # | Clue | Answer | Grey letter |
|---|------|--------|-------------|
| 1 | … и Людмила | РУСЛАН | **С** (3) |
| 2 | … и Джульетта | РОМЕО | **Е** (4) |
| 3 | … и Фиона | ШРЕК | **Р** (2) |
| 4 | Красавица и … | ЧУДОВИЩЕ | **Д** (3) |
| 5 | Золушка и … | ПРИНЦ | **Ц** (5) |
| 6 | Наполеон и … | ЖОЗЕФИНА | **Е** (4) |

## 5. Jigsaw (wizard 6) — Decision D1 Options

Constraint: 4×4 grid = **16 cells, letters + one space**, like LT *BATUOTAS␣KATINAS* (8+1+7). Puss in Boots does not fit (PL 12, RU 13).

| Lang | Title | Cells | Story fit | Typing | Notes |
|------|-------|-------|-----------|--------|-------|
| PL | **Podróże Guliwera** | 7+1+8 = 16 | book, not a fairy tale → task text "famous book", as in EN | `ó` normalized, `ż` not → add variants "Podroże Guliwera", "Podroze Guliwera" | user's idea |
| PL | **Królewna Śnieżka** | 8+1+7 = 16 | fairy tale — task text stays as in LT | `ó` normalized, `ś ż` not → add variants up to "Krolewna Sniezka" | — |
| PL | Dzielny krawczyk | 7+1+8 = 16 | fairy tale (Grimm), no diacritics | easy | less well known |
| RU | **Снежная королева** | 7+1+8 = 16 | fairy tale, no `Ь`/`Ё` | easy | recommended |
| RU | Спящая красавица | 6+1+9 = 16 | fairy tale, no `Ь`/`Ё` | easy | clashes: RU chain clue 1 and crossword use Спящая красавица / Красавица |
| RU | Путешествия Гулливера | 21 | — | — | does not fit |

**Decided 2026-11-10:** PL *Królewna Śnieżka*, RU *Снежная королева* — both fairy tales, so the LT task texts are translated as they are.

## 6. Image Production List

Prompt base: same style as the existing EN images (green leather book cover, gold title / open book with illustration). One row per image, two outputs (`_pl`, `_ru`).

| Base file (EN) | PL title | RU title |
|----------------|----------|----------|
| `fairy_tale.webp` | Strażnik podziemi | Страж подземелья |
| `dragon.webp` → basilisk illustration | Bazyliszek | Василиск |
| `art_history.webp` | Historia sztuki | История искусства |
| `book.webp` | Baśnie | Сказки |
| `batuotas.webp` (LT) | Królewna Śnieżka | Снежная королева |
| `love.webp` | Krzyżówka miłości | Любовный кроссворд |
| `animal.webp` | Zwierzę | Животное |
| `wolf.webp` | Żelazny Wilk | Железный волк |
| `gnome.webp` | Gnom | Гном |
| `inventions.webp` | Wynalazki | Изобретения |
| `months.webp` | Dwanaście miesięcy | Двенадцать месяцев |
| `throne.webp` | Tron króla | Королевский трон |
| `napoleonas.webp` (LT) | Napoleon | Наполеон |
| `katinas.png` → jigsaw (4×4, 15 letters + space) | KRÓLEWNA␣ŚNIEŻKA letters | СНЕЖНАЯ␣КОРОЛЕВА letters |
| `heart.png` → empty grid | §4 PL layout | §4 RU layout |
| `heart_answer.png` → solved grid | §4 PL | §4 RU |
| `holmesv2.png` → jigsaw | reuse EN | ШЕРЛОК ХОЛМС letters |
| `kitchen.jpg` → Wordle example (bundled) | PL example pair | RU example pair |

Wordle example pairs: pick a target and a guess, colour them with `checkWord()` so the picture matches real app behaviour.
