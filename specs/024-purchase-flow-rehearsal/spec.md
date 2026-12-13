# Purchase flow rehearsal without a real payment

**Created**: 2026-12-08
**Status**: Draft (spec only, nothing built)
**Priority**: Medium: every change to the voucher mail or the payment success page is checked today with a real paid order in production
**Input**: "when I change the mail with the code I cannot test it fully; I make a real payment against Montonio from my site. I want a mechanism that simulates the whole scenario without a Montonio payment (their test environment, or our own endpoint that works like their webhook). I have no separate test environment (separate DB, running instance), so I test everything in prod."

## 1. Goal

The owner can go through the whole purchase — website checkout → "payment" → webhook → race with a code → voucher mail in the inbox → success page with the code — without paying, without a refund, and without polluting sales numbers. First on their own computer (no production touched at all), then, when needed, once against production with a marked test order to see the real mail server and the real website.

## 2. What exists today (checked in code)

Real flow:
- Website "buy" → `POST /v1/montonio/checkout` → `initCheckout()` stores a `montonio_orders` row (`status = 'pending'`) and calls Montonio `POST {MONTONIO_API_BASE_URL}/orders` for a payment URL (`city-alert-backend/src/services/montonioService.ts:187`, the call at about `:271`).
- Montonio → `POST /v1/webhook/montonio` with a JWT `orderToken` signed with `MONTONIO_SECRET_KEY` (HS256) → `processCallback()` (`montonioService.ts:337`): verify, mark paid, `generateUniqueRaceCode('new')`, `createRaceWithCode()`, then side effects.
- Success page `city-alert-web/src/components/MontonioSuccessClient.tsx:87-146` polls `GET /v1/montonio/order/:orderId` until `paid` + `raceCode` and shows the code. Backend origin from `publicBackendUrl()`; without `.env.local` a local web build uses the production backend.

Side effects of one paid order (`processCallback()`, after the race is created):
- voucher mail to the buyer (`montonioVoucherMail.ts`; skipped with `no_smtp` when `SMTP_HOST` is unset, `:284-287`);
- admin notification mail (`ticketPurchaseAdminMail.ts`);
- PostHog `purchase_completed` with revenue (`posthogServer.ts:79`) — a test purchase in prod counts as revenue today;
- discount usage +1 if a code was used;
- a real race in the production database.

Tools already there (`city-alert-backend`):
- `scripts/test-montonio-webhook.sh` [`local` | `cloud`]: checkout → signed webhook (`scripts/montonio-sign-webhook.ts`) → order status → join → game. Needs `MONTONIO_SECRET_KEY` on the machine. Its checkout step still calls Montonio (`/orders`), and against `cloud` it creates a real race, mails and a revenue event in production.
- `npm run mail:preview` (`scripts/preview-voucher-mail.ts`): renders every voucher mail to HTML / text files, sends nothing. Shows the content, not how a mail client renders it.
- Integration test `__tests__/integration/api/montonioWebhook.test.js` (spec 023): paid webhook → 7-character race; mail mocked.
- Montonio has a sandbox (`https://sandbox-stargate.montonio.com/api`) with its own access / secret pair (`docs/montonio/MONTONIO_README.md:24, 41`). The backend reads one pair from env, so one running backend talks to either sandbox or production, not both.

Not checked: whether the owner's local `.env` has working SMTP settings (agent never reads `.env`); whether the sandbox pair exists in the Montonio partner account.

## 3. Changes

### Stage 1: local rehearsal (nothing in production)

Everything runs on the owner's computer: local backend + local Postgres (the existing docker container, own database `city_alert_rehearsal`, built from the migrations like the test database in spec 023), local website pointing at the local backend.

- **Backend, fake payment provider** (env `MONTONIO_FAKE=1`, refused when `NODE_ENV=production` or the database is not local):
  - checkout skips the Montonio `/orders` call and returns as payment URL a local page `/v1/montonio/fake-pay/:orderId` (backend-served HTML with two buttons: "Paid" / "Cancelled");
  - "Paid" signs an `orderToken` with the local fake secret and calls the **same** `processCallback()` the real webhook uses, then redirects to the website success URL the real checkout would return to. "Cancelled" goes to the cancel URL.
  - So everything after Montonio runs the production code path: race, code, mails, order status, success page.
- **No outside calls at all** (the development machine is restricted: no mail, no Montonio, no PostHog, nothing off the machine). The rehearsal backend always runs with the network block (`__tests__/helpers/block-net.cjs`), so a forgotten outside call fails loudly instead of leaving the machine.
- **Mail goes to a folder, never to a mail server**: env `MAIL_OUTBOX_DIR` (default `rehearsal-outbox/`, git-ignored) makes every mail sender (voucher, admin notification) write `<time>-<kind>.html` + `.txt` (with subject and recipient) instead of sending; `index.html` lists them. The owner opens them in the browser. PostHog server events are skipped in this mode.
- **Local website** (`city-alert-web` with `.env.local` → local backend) with analytics off, per the machine rules for `city-alert-web` (no request may reach the production backend).
- **One command** `npm run rehearse:purchase` in the backend: creates / migrates `city_alert_rehearsal`, starts the backend with the fake provider, prints the website command (`city-alert-web` with `.env.local` → local backend).
- **Docs**: `docs/running.md` section "Rehearse a purchase".

### Stage 2: marked test purchase in production (when the mail must be seen in real mail apps or the live site checked)

The mail is sent by the production backend (Cloud Run), not by the development machine; the owner starts it from the workspace in their own browser.

- **Workspace action "Test purchase"** (admin auth, IP whitelist): mission, team count, buyer email (default the admin's), language. Backend creates a `montonio_orders` row with `environment = 'test'` and runs the same paid path without Montonio.
- Test orders: voucher mail **yes** (that is the point), admin notification **no**, PostHog revenue **no**, discount usage **no**; race and order kept with `environment = 'test'` so workspace sales views and leaderboards can leave them out.
- Response: order id + link to the real success page (`https://citymission.lt/montonio/success?orderId=…`), so the live page can be opened with that order.
- No schema change (`environment` column exists); to confirm in the build that every sales / revenue view filters `environment = 'test'`.

### Stage 3 (not planned now): Montonio sandbox end to end

A backend that can use the sandbox pair for marked orders (second key pair in Secret Manager; the webhook verifies with the pair the order was created with). Only needed to test Montonio's own screens or a new payment method. See §6.

## 4. Tests

- Stage 1: integration test (spec 023 setup) for the fake provider: checkout returns the fake-pay URL and makes no outside call (network block); "Paid" → order `paid`, 7-character race, voucher mail written to `MAIL_OUTBOX_DIR` (and no SMTP connection attempted), no PostHog call; fake mode refuses to start with `NODE_ENV=production`.
- Stage 2: integration test: test purchase needs admin auth; creates `environment = 'test'` order + race; voucher mail sent (mocked transport), admin mail / PostHog / discount untouched; success-page endpoint returns the code.
- Owner's check: one full local rehearsal per changed mail or success page (Stage 1), mail opened on phone and desktop.

## 5. Decisions

- 2026-12-08: spec only; nothing is built until the owner approves.
- 2026-12-08: the development machine may not call anything outside it, mail included. Stage 1 therefore writes mails to a folder and runs with the network block; seeing a mail in real mail apps needs Stage 2 (sent by production) or, maybe, the owner's other computer (not known yet whether it may send mail).
- 2026-12-08 (assumption): the fake provider calls the real `processCallback()` instead of a copy — the rehearsal is only worth it if it runs the production code after the payment.
- 2026-12-08 (assumption): Stage 1 first; it needs no production access and covers mail text, layout and the success page.
- 2026-12-08 (assumption): test purchases in production never count as revenue (no PostHog `purchase_completed`) and never send the admin "new sale" mail.

## 6. Considered and not pursued

- Real SMTP from the development machine — not allowed there (no outside calls).
- Montonio sandbox as the main tool — one backend holds one key pair, so it needs a second backend or per-order keys; Montonio's screens are not what changes. Kept as Stage 3.
- A public "simulate webhook" endpoint in production — anyone could create free races; a workspace action behind admin auth does the same safely.
- Running `scripts/test-montonio-webhook.sh cloud` as is — needs the production Montonio secret on the laptop and still creates revenue events and admin mails.
- A full separate staging environment (second Cloud Run + database) — monthly cost and upkeep for one developer; Stage 1 covers the need locally.

## 7. Open questions

- Stage 2 wanted now, or only Stage 1? (owner)
- May the owner's other computer send mail? If yes, `MAIL_OUTBOX_DIR` can be left unset there to send through SMTP to the owner's own address. Not needed for Stage 1. (owner)
- Should Stage 2 test races be playable in the app (join with the code against production)? Default yes, they are normal races with `environment = 'test'`. (owner)
- Which workspace views show sales / orders and must hide `environment = 'test'`? (agent, at build time)

## 8. Built

Nothing yet.
