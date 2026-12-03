# fetch-clean-doc.sh — sanitized vendor-doc fetching

## Problem

Reading vendor documentation directly (WebFetch on `docs.montonio.com` and similar)
can hang or kill the request with:

```
API returned an empty or malformed response (HTTP 200) — check for a proxy or
gateway intercepting the request. content-type html, 631 bytes, request-id absent,
intermediary headers content-encoding x-amz-*
```

**Cause**: the docs site is a client-rendered SPA behind CloudFront/S3. The response is
a gzipped HTML shell with no article text. Those bytes entering the model context are
what break the request — not the size of the docs.

## Solution

Fetch to disk, strip markup **locally**, emit only plain text. Raw HTML never enters
model context.

```bash
tools/fetch-clean-doc.sh <url> [-o outfile] [--keep-raw] [--max-bytes N]
```

Exit codes:

| Code | Meaning |
|---|---|
| 0 | Success — sanitized text on stdout (or `-o` file) |
| 1 | Fetch failed (network, non-200, TLS) |
| 2 | Fetched OK but no usable text — the JS-shell/bot-wall failure mode |

Exit 2 prints the response headers and the extracted text to stderr for diagnosis,
rather than returning junk that could be mistaken for documentation.

## Verified behaviour

- `https://docs.montonio.com/api/stargate/` → **exit 2**, 36580 bytes HTML → 19 words.
  Reproduces the original failure and names it. Headers confirm `server: AmazonS3`,
  `content-encoding: gzip`, `x-amz-cf-*`, no request-id.
- A server-rendered page (MDN) → **exit 0**, 218589 bytes HTML → 3889 bytes / 561
  words of clean text, entities decoded, no tag leakage.

## When exit 2 happens

The page is client-rendered or gated. In order of preference:

1. **Use an already-saved local copy.** For Montonio these live in
   `city-alert-backend/docs/montonio/*.txt`. Prefer these over refetching.
2. Look for a machine-readable spec (OpenAPI/JSON). Montonio has **no public one** —
   probed `api.montonio.com/openapi/stargate.json`, `docs.montonio.com/openapi.json`,
   `docs.montonio.com/api/stargate/openapi.json`, `sandbox-stargate.montonio.com/api/openapi.json`
   → all 404/unreachable as of 2026-09-04.
3. Query the live API for ground truth (needs credentials), e.g.
   `GET /stores/payment-methods`.
4. Save the page from a browser and run this script against the local file.

## Caveat on the saved Montonio docs

`docs/montonio/*.txt` were produced by scraping the same SPA, so **collapsed
`Show / Hide Response Data` blocks were never captured**. Example-response payloads
are missing. Do not treat the absence of a value in those files as evidence it does
not exist — and do not infer identifiers from prose. Confirm against the live API.
