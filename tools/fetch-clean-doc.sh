#!/usr/bin/env bash
#
# fetch-clean-doc.sh — Fetch a documentation URL and emit sanitized plain text.
#
# WHY THIS EXISTS
# ---------------
# Reading vendor docs (e.g. Montonio) directly via WebFetch can hang or fail with:
#
#   API returned an empty or malformed response (HTTP 200)
#   content-type html, request-id absent, intermediary headers content-encoding/x-amz-*
#
# An intermediary (CDN/proxy) returns a compressed HTML shell — a JS-app skeleton,
# cookie wall, or bot-check page — instead of the article. Passing those bytes into
# the model context is what breaks the request. This script keeps the raw HTML out of
# context entirely: it fetches to disk, strips markup locally, and prints only text.
#
# USAGE
#   ./fetch-clean-doc.sh <url> [-o outfile] [--raw-dir DIR] [--max-bytes N] [--keep-raw]
#
#   ./fetch-clean-doc.sh https://docs.montonio.com/api/stargate/
#   ./fetch-clean-doc.sh <url> -o docs/montonio/orders.txt
#
# Writes sanitized text to stdout (or -o). Exits non-zero with a diagnostic if the
# response looks like a bot-check/JS shell rather than real documentation.

set -euo pipefail

URL=""
OUTFILE=""
RAW_DIR="${TMPDIR:-/tmp}/fetch-clean-doc"
MAX_BYTES=$((5 * 1024 * 1024))
KEEP_RAW=0

usage() {
  sed -n '2,30p' "$0" | sed 's/^# \{0,1\}//'
  exit "${1:-0}"
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    -o|--out)       OUTFILE="${2:?-o requires a path}"; shift 2 ;;
    --raw-dir)      RAW_DIR="${2:?--raw-dir requires a path}"; shift 2 ;;
    --max-bytes)    MAX_BYTES="${2:?--max-bytes requires a number}"; shift 2 ;;
    --keep-raw)     KEEP_RAW=1; shift ;;
    -h|--help)      usage 0 ;;
    -*)             echo "Unknown option: $1" >&2; usage 1 ;;
    *)              if [[ -z "$URL" ]]; then URL="$1"; else echo "Unexpected arg: $1" >&2; usage 1; fi; shift ;;
  esac
done

[[ -n "$URL" ]] || usage 1

command -v curl >/dev/null || { echo "error: curl not found" >&2; exit 127; }

mkdir -p "$RAW_DIR"
SLUG=$(printf '%s' "$URL" | tr -c 'A-Za-z0-9._-' '-' | cut -c1-120)
RAW="$RAW_DIR/${SLUG}.raw"
HDRS="$RAW_DIR/${SLUG}.headers"

cleanup() { [[ $KEEP_RAW -eq 1 ]] || rm -f "$RAW" "$HDRS"; }
trap cleanup EXIT

# --accept-encoding gzip lets curl transparently decompress, which is exactly the
# x-amz/content-encoding layer that corrupts the response when passed through raw.
HTTP_CODE=$(curl -fsSL \
  --compressed \
  --max-time 45 \
  --retry 2 --retry-delay 1 \
  --max-filesize "$MAX_BYTES" \
  -A 'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0 Safari/537.36' \
  -H 'Accept: text/html,application/xhtml+xml,text/plain;q=0.9,*/*;q=0.8' \
  -H 'Accept-Language: en-US,en;q=0.9' \
  -D "$HDRS" \
  -o "$RAW" \
  -w '%{http_code}' \
  "$URL") || { echo "error: fetch failed for $URL" >&2; exit 1; }

if [[ "$HTTP_CODE" != "200" ]]; then
  echo "error: HTTP $HTTP_CODE for $URL" >&2
  exit 1
fi

RAW_SIZE=$(wc -c < "$RAW" | tr -d ' ')

# ---------------------------------------------------------------------------
# Sanitize: HTML -> plain text, entirely locally.
# Strip non-content elements first (script/style/nav/header/footer/svg), then
# tags, then decode entities and collapse the blank-line spam that leaves behind.
# ---------------------------------------------------------------------------
sanitize() {
  perl -0777 -CSD -pe '
    s{<!--.*?-->}{}gs;
    s{<(script|style|noscript|svg|iframe|template)\b[^>]*>.*?</\1>}{}gsi;
    s{<(nav|header|footer|aside|form)\b[^>]*>.*?</\1>}{\n}gsi;
    # Block-level boundaries become newlines so prose does not run together.
    s{<(?:br|hr)\s*/?>}{\n}gi;
    s{</(?:p|div|li|tr|h[1-6]|pre|section|article|table|blockquote)>}{\n}gi;
    s{<li\b[^>]*>}{\n- }gi;
    s{<(?:td|th)\b[^>]*>}{ | }gi;
    s{<[^>]+>}{}gs;
    s{&nbsp;|&#160;}{ }gi;
    s{&amp;|&#38;}{\&}gi;
    s{&lt;|&#60;}{<}gi;
    s{&gt;|&#62;}{>}gi;
    s{&quot;|&#34;}{"}gi;
    s{&(?:apos|#39);}{'"'"'}gi;
    s{&(?:mdash|#8212);}{--}gi;
    s{&(?:ndash|#8211);}{-}gi;
    s{&#(\d+);}{chr($1)}ge;
    s{&#x([0-9a-fA-F]+);}{chr(hex($1))}ge;
    s{[ \t]+}{ }g;
    s{ *\n}{\n}g;
    s{\n{3,}}{\n\n}g;
  ' "$1"
}

TEXT=$(sanitize "$RAW" | sed -e 's/[[:space:]]*$//' | awk 'NF||p{print;p=NF}' )
TEXT_SIZE=${#TEXT}
WORDS=$(printf '%s' "$TEXT" | wc -w | tr -d ' ')

# ---------------------------------------------------------------------------
# Guard: detect the failure mode that motivated this script. A JS-app shell or
# bot wall is small and nearly text-free. Fail loudly instead of returning junk
# that would be mistaken for documentation.
# ---------------------------------------------------------------------------
if [[ $WORDS -lt 40 ]]; then
  {
    echo "error: response contains no usable documentation text (${WORDS} words from ${RAW_SIZE} bytes)."
    echo "       This is the CDN/JS-shell failure mode, not an article."
    echo
    echo "Response headers:"
    sed -e 's/^/  /' "$HDRS" | grep -iE 'http/|content-type|content-encoding|server|x-amz|cf-|location' || true
    echo
    echo "Extracted text (verbatim, for diagnosis):"
    printf '%s\n' "$TEXT" | sed -e 's/^/  /' | head -20
    echo
    echo "Next steps: the page is client-rendered or gated. Use the vendor's raw"
    echo "OpenAPI/markdown endpoint, an official SDK, or save the page manually"
    echo "from a browser and re-run this script against the local file via file://"
  } >&2
  exit 2
fi

emit() {
  echo "# Source: $URL"
  echo "# Fetched: $(date -u '+%Y-%m-%dT%H:%M:%SZ')"
  echo "# Sanitized by tools/fetch-clean-doc.sh (raw HTML never entered model context)"
  echo "# ${RAW_SIZE} bytes HTML -> ${TEXT_SIZE} bytes text, ${WORDS} words"
  echo
  printf '%s\n' "$TEXT"
}

if [[ -n "$OUTFILE" ]]; then
  mkdir -p "$(dirname "$OUTFILE")"
  emit > "$OUTFILE"
  echo "Wrote sanitized text to $OUTFILE (${WORDS} words)" >&2
else
  emit
fi
