# Post-Game Feedback Mail Specification

**Feature Branch**: `014-post-game-feedback-mail`
**Created**: 2026-11-19 · **Simplified**: 2026-11-25 (owner decisions, §6)
**Status**: Implemented 2026-11-25, uncommitted (backend + workspace); migration 29 not applied yet; device / e2e check pending.
**Priority**: Medium
**Input**: "After a game, from city-alert-workspace I want to send the player an email with questions about how they liked the game. Checkboxes decide what the mail contains."

---

## 1. Primary User Story

As the **game owner** looking at a finished game in the workspace, I tick which questions to ask, read the mail as it will be sent, and send it. The player answers by replying to the mail.

## 2. What exists today (checked in code)

| Needed | Today |
|---|---|
| Sending mail | `nodemailer`; shared `src/utils/smtpTransport.ts` (`createSmtpTransport`, `smtpFromAddress` = `CONTACT_MAIL_FROM`). LT/EN copy objects in `montonioVoucherMail.ts`, `payseraVoucherMail.ts`. |
| Player email | `games.user_email`, only for signed-in players (Google / Apple). Anonymous players → no mail. |
| Mail language | Mission language: the app treats a mission as English when its code ends with `_en` (`city-alert/app/challenges/index.tsx:147`). `games.challenge_code` is stored, so the backend can apply the same rule. No app change. |
| Photo tasks | `games.has_photos`; task rows carry `task_type`. |
| Workspace actions | `PATCH /v1/workspace/games/:id/reviewed` (IP whitelist + Basic Auth) is the pattern to follow. |

## 3. Design

### 3.1 Flow

1. Workspace `GameDetail`: panel **"Atsiliepimo laiškas"**, shown when the game has `userEmail` and has ended.
2. Checkboxes (§3.2). Q2 is disabled with a reason when the game had no photo tasks.
3. **Preview** → the backend builds a draft (subject + text) from the ticked boxes; the owner can edit both.
4. **Send** → confirm, then exactly the edited subject + text go out. A second send asks again, showing the first date. The owner decides whether it is fine to send; the system only blocks what cannot work (no email, game not ended).
5. The player replies by email. Replies land in the owner's mailbox; nothing is stored or parsed.

Manual only. No automatic sending.

### 3.2 Checkboxes

| Key | In the mail | Default |
|---|---|---|
| `overall` | Kaip jums patiko žaidimas? (1–5) | ticked |
| `photoTasks` | Ar patiko foto užduotys? | ticked if the game had photo tasks, otherwise disabled |
| `recommend` | Ar rekomenduotumėte mus draugams? (0–10) | unticked |
| `freeText` | Kas patiko labiausiai, o ką galėtume padaryti geriau? | unticked |
| `techIssues` | Ar žaidžiant kilo techninių problemų? | unticked |
| `photoSentence` | Sentence asking permission to share their photos (§3.3) | unticked |

Questions are numbered in the order above, skipping unticked ones. At least one question must be ticked.

Not included on purpose: news about new missions (missions depend on the city, little value) and per-photo consent with stored records (the owner handles photo permission by reply).

### 3.3 Mail copy (draft, owner to approve)

**LT** — subject: `Kaip sekėsi misija „{title}“?`

```
Sveiki,

ačiū, kad žaidėte „{title}“. Būtume dėkingi, jei atsakytumėte į kelis
klausimus – tiesiog parašykite atsakymą į šį laišką, užtenka ir kelių žodžių.

1. Kaip jums patiko žaidimas? (1–5)
2. Ar patiko foto užduotys?
...

Jei sutinkate, kad jūsų žaidimo nuotraukomis pasidalintume citymission.lt ir
socialiniuose tinkluose, parašykite tai atsakyme.

Daugiau laiškų dėl šio žaidimo nesiųsime.

City Mission komanda
```

**EN** — subject: `How did "{title}" go?`

```
Hi,

thanks for playing "{title}". We'd be grateful if you answered a few
questions – just reply to this email, a few words are enough.

1. How did you like the game? (1–5)
2. Did you enjoy the photo tasks?
...

If you're happy for us to share photos from your game on citymission.lt and
social media, just say so in your reply.

We won't send any more emails about this game.

The City Mission team
```

- `{title}`: mission title, sent by the workspace (it already loads mission data); falls back to "misija" / "the mission" when absent.
- Photo paragraph only when `photoSentence` is ticked.
- Plain text (optional simple HTML with the same text). No links, no tracking pixel.
- `Reply-To`: the owner's mailbox (§7).

### 3.4 Backend (city-alert-backend)

- `src/services/feedbackMail.ts`: `renderFeedbackMail({ locale, title, options })` → `{ subject, text }` (pure, unit-tested); `sendFeedbackMail(...)` on `createSmtpTransport`.
- Locale: `challenge_code.endsWith('_en') ? 'en' : 'lt'`. When PL / RU missions go live (spec 013) their codes need copy or an EN fallback.
- `POST /v1/workspace/games/:id/feedback-mail/preview` `{ options, title }` → `{ to, locale, subject, text }`.
- `POST /v1/workspace/games/:id/feedback-mail` `{ subject, text }` (edited) → sends and sets `games.feedback_mail_sent_at`; 400 when no email / not ended / empty or too long (subject ≤ 200, one line; text ≤ 10 000); 503 when SMTP is not configured; 500 on SMTP failure (logs only the error code, never the address).
- Sender: `TICKET_MAIL_FROM` → `CONTACT_MAIL_FROM` → `SMTP_USER`, display name "City Mission", same as the purchase mails (info@citymission.lt in prod), so replies land there. No separate Reply-To.
- Game detail returns `feedbackMail: { to, sentAt }` (kept outside `game` so the workspace's recent-games lookup does not change).
- Both under the existing workspace admin auth. Log: game id + locale, never the address.
- Migration `29-game-feedback-mail.sql`: `games.feedback_mail_sent_at TIMESTAMP NULL`.

### 3.5 Workspace (city-alert-workspace)

- Panel in `GameDetail` (§3.1), preview in a read-only box, confirm before send.
- Static `tsc` only on this computer (workspace talks to the prod backend).

## 4. Test cases

- Backend unit: render — LT vs EN by code, numbering skips unticked, photo paragraph only when ticked, title fallback, no question → error; route — 400 cases, 503 without SMTP, send uses the same text as preview (mocked transport).
- Backend integration (loopback DB, SMTP mocked): preview + send for a game row; sent marker if §7.1 = yes.
- Workspace: `tsc` here; manual check on the other computer.
- E2E (other computer): test account → send → mail arrives in the right language → reply reaches the owner's mailbox.

## 5. Complexity

MEDIUM: two repos (backend, workspace), no public endpoint, no web page, no photo storage change. Possibly one small migration (§7.1).

## 6. Decisions (2026-11-25)

| Question | Decision |
|---|---|
| Photos | No consent storage, no retention change. Only an optional sentence; permission comes as a reply. Owner decides case by case. |
| Extra questions | Recommend (0–10), free text, technical issues. No mission-news opt-in. |
| Language | Language of the mission played (`_en` → EN, else LT). |
| Sending | Manual only, always previewed by the owner. |
| Answers | Reply to the mail. No form on citymission.lt, no token, no answers table. |

Dropped from the 2026-11-19 draft: web form + public endpoint + token, per-photo consent with GCS copy, privacy-policy change for photos, daily cap (manual sending only).

## 7. Decisions 2026-11-25 (second round)

- Sent marker: yes (`games.feedback_mail_sent_at`).
- Sender: info@citymission.lt, as for purchases (`TICKET_MAIL_FROM`).
- Text editable before sending.

Still to check: Apple Sign-In players (`…@privaterelay.appleid.com`) only receive mail from a domain registered in Apple Developer (Sign in with Apple → Email Communication) with SPF / DKIM. Since purchase mails already go to these addresses from the same sender, this is probably in place; worth one test send to a relay address.

## 8. Implementation (2026-11-25)

- Backend: `src/services/feedbackMail.ts`, routes in `src/routes/workspaceRoutes.js`, data in `src/services/workspaceService.js` (`getFeedbackMailGame`, `markFeedbackMailSent`), `docker/postgres-init/29-game-feedback-mail.sql`. Tests: `__tests__/unit/services/feedbackMail.test.ts`, `__tests__/unit/services/workspaceFeedbackAndComment.test.js`, `__tests__/unit/routes/workspaceFeedbackMailRoutes.test.js` (all mocked, no network); integration `__tests__/integration/api/workspaceFeedbackMail.test.js` (real router, admin auth and SQL; SMTP mocked) — covers send + `feedback_mail_sent_at`, not-ended / SMTP-failure leave the game unmarked, race comment save / list / clear, and that `GET /v1/race/:raceCode` never returns the comment. Run against the local test DB only, with outbound network blocked:
  `DATABASE_URL=postgres://city_alert_tester:…@localhost:5432/city_alert_test NODE_ENV=test PORT=0 NODE_OPTIONS="--require block-net.cjs --experimental-vm-modules" node node_modules/jest/bin/jest.js __tests__/integration/api/workspaceFeedbackMail.test.js` (8/8 passed 2026-11-25).
- Workspace: `src/components/FeedbackMailPanel.tsx` in `GameDetail`, API calls in `src/lib/api.ts`; mission title from `public/missions.json` (`MissionMeta.title`).
- Same change set (not spec 014): race comment — `races.comment` (migration 30), `PATCH /v1/workspace/races/:id/comment` (≤ 500 chars, blank clears), "Comment" column in `RacesList` (`src/components/RaceCommentCell.tsx`). Player-facing race queries list their columns explicitly, so the comment never reaches the app.
