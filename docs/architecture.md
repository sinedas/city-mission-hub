# Architecture

## Components

```mermaid
flowchart LR
  subgraph Players
    App["Mobile app<br/>city-alert (iOS / Android)"]
    Web["citymission.lt<br/>city-alert-web"]
  end
  subgraph Content
    Data["city-alert-data<br/>GitHub, branch stage"]
    Pages["Cloudflare Pages<br/>city-alert-data.pages.dev"]
  end
  subgraph Google Cloud
    API["Backend<br/>Cloud Run"]
    DB[("Cloud SQL<br/>PostgreSQL 15")]
    GCS[("Cloud Storage<br/>photos")]
    AI["OpenAI / Gemini<br/>photo check"]
    Img["Vertex AI<br/>image transformation"]
  end
  Admin["Workspace<br/>city-alert-workspace"]

  App -- "url.json (raw GitHub)" --> Data
  App -- "missions, tasks, media" --> Pages
  Data -- "copied to" --> Pages
  App -- "REST /v1, API key + JWT" --> API
  Web -- "prices, purchase, contact" --> API
  Admin -- "/v1/workspace" --> API
  API --> DB
  API -- "signed URLs" --> GCS
  API --> AI
  API --> Img
```

| Component | Runs on | Notes |
|-----------|---------|-------|
| Mobile app | EAS builds, store + OTA updates (`expo-updates`, channel per profile) | offline-first: content cached, sync with a time budget at start and after a game |
| Backend | Cloud Run (Docker, Node 24), region `europe-central2`, 1–2 instances | deploys on push to `prod` ([deployment](deployment.md)) |
| Database | Cloud SQL, PostgreSQL 15; locally Docker | migrations: `docker/postgres-init/NN-*.sql` (31), applied by hand, no tracking table |
| Photos | Cloud Storage, signed URLs, 7-day retention | |
| Content | `city-alert-data` → Cloudflare Pages | `url.json` read from raw GitHub branch `stage` |
| Website | Next.js static export on Cloudflare Pages | |
| Workspace | Vite + React on Cloudflare Pages | IP whitelist + Basic Auth on the backend side |
| Manager | local Next.js server reading the sibling repos | not deployed |

## Main flows

**Content.** At start the app fetches `url.json` (from the `stage` branch). It names the content and media base URL, the backend `apiUrl`, remote mission versions, the minimum / recommended build (`appUpdate`) and feature settings. The app then compares mission versions with what it has bundled or cached and downloads only what changed. A push to `stage` changes this for every installed app.

**Photo task.**
1. App: `POST /v1/photo/validate/init` (prompt from the task) → job id + signed upload URL.
2. App uploads the photo to Cloud Storage, then `POST /v1/photo/validate/:id/commit`.
3. Backend checks the photo with OpenAI or Gemini, saves the result and marks the job done.
4. In the background the backend makes the transformed image (Vertex AI, model / region chain from `TRANSFORM_TARGETS`, skipping a target for 60 s after a 429) and adds `transformedUrl` to the result.
5. App polls `GET …/status` and shows the result; the transformed image may arrive later.
Daily caps on checks and transformations, counted per Vilnius day.

**Races.** A race is created in the app or bought on the website (Montonio → voucher email with the race code; Paysera switched off 2026-08-25). Teams join with the code. Production issues 6-digit codes. 7-character codes (5 digits + 2 upper-case letters) and "leaderboard and photos only for the creator and participants" are built (spec 011 S3, 2026-12-02): the app side is in prod2 (accepts both), the backend side is uncommitted and needs migration 31 first. Builds older than prod2 can only type digits, so they will keep getting 6-digit codes.

**Accounts.** Anonymous device id by default; Google and Apple sign-in give a JWT (365 days). Subscriptions through RevenueCat (store purchases, webhook to the backend).

**Access.** Most routes need the `X-API-Key` header (shipped in the app, so not a secret) and, where the user matters, the JWT. Workspace routes: IP whitelist + Basic Auth. Webhooks, contact form, Montonio and discounts: no API key, CORS limited to the website. Details: [conventions](conventions.md#backend-city-alert-backend).

## Outside services

| Service | Used for |
|---------|----------|
| OpenAI; Gemini on Vertex AI (`@google-cloud/vertexai`, the older SDK) | photo check (two providers, failover) |
| Vertex AI (`@google/genai`) | image transformation |
| Cloud Storage, Cloud SQL, Cloud Run, Secret Manager | backend platform |
| Cloudflare Pages | website, workspace, content media |
| GitHub (raw) | `url.json` |
| RevenueCat | in-app subscriptions |
| Montonio | website purchases (Paysera before 2026-08-25) |
| SMTP mail | voucher, contact, feedback and alert mails |
| Google / Apple sign-in | accounts |
| PostHog | product analytics, feature flags (app, website) |
| Sentry | app crash reports |
| Google Maps SDK | maps in the app (react-native-maps, Google on both platforms) |

## Known structural gaps

From the platform audit (`specs/018-platform-audit`): one backend and one content branch for every environment; deploys not gated by tests; photo endpoints open to anyone with the (public) API key; no migration tracking.
