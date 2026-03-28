#!/usr/bin/env bash
# ┌─────────────────────────────────────────────────────────────────────┐
# │  DosSaud Lab — Cloudflare Zero Trust Setup Script                  │
# │                                                                    │
# │  Configures:                                                       │
# │    1. One-time PIN (OTP) identity provider                         │
# │    2. Access custom block page (identity + non-identity)           │
# │    3. Login page branding (logo, colors, header/footer)            │
# │    4. Gateway block page (URL redirect to GitHub Pages)            │
# │                                                                    │
# │  Prerequisites:                                                    │
# │    - ACCOUNT_ID and CLOUDFLARE_API_TOKEN env vars set              │
# │    - API token permissions:                                        │
# │        • Access: Organizations, Identity Providers, and Groups     │
# │        • Access: Custom Pages Write                                │
# │        • Zero Trust Write                                          │
# │    - jq installed (apt install jq / dnf install jq)                │
# └─────────────────────────────────────────────────────────────────────┘
set -euo pipefail

# ─── Colors ───────────────────────────────────────────────────────────
RED='\033[0;31m'; GREEN='\033[0;32m'; CYAN='\033[0;36m'
YELLOW='\033[1;33m'; NC='\033[0m'; BOLD='\033[1m'

log()  { echo -e "${CYAN}[INFO]${NC}  $*"; }
ok()   { echo -e "${GREEN}[OK]${NC}    $*"; }
warn() { echo -e "${YELLOW}[WARN]${NC}  $*"; }
err()  { echo -e "${RED}[ERROR]${NC} $*"; exit 1; }

# ─── Validate prerequisites ──────────────────────────────────────────
command -v curl >/dev/null 2>&1 || err "curl is required"
command -v jq   >/dev/null 2>&1 || err "jq is required — install with: dnf install jq"

[[ -z "${ACCOUNT_ID:-}" ]]            && err "Set ACCOUNT_ID env var first"
[[ -z "${CLOUDFLARE_API_TOKEN:-}" ]]  && err "Set CLOUDFLARE_API_TOKEN env var first"

API="https://api.cloudflare.com/client/v4"
AUTH="Authorization: Bearer ${CLOUDFLARE_API_TOKEN}"

# ─── Configuration ────────────────────────────────────────────────────
# Update this URL after deploying to GitHub Pages
GITHUB_PAGES_URL="${GITHUB_PAGES_URL:-https://YOUR_USERNAME.github.io/dossaud-cf-access}"

LOGO_URL="${GITHUB_PAGES_URL}/assets/logo.svg"
BLOCK_PAGE_URL="${GITHUB_PAGES_URL}/pages/block.html"
ADMIN_EMAIL="admin@dossaud.cc"
ORG_NAME="DosSaud Lab"
BG_COLOR="#0A0E17"

# ─── Helper ───────────────────────────────────────────────────────────
cf_api() {
  local method="$1" endpoint="$2"
  shift 2
  local response
  response=$(curl -s -w "\n%{http_code}" \
    -X "$method" \
    "${API}${endpoint}" \
    -H "$AUTH" \
    -H "Content-Type: application/json" \
    "$@")
  local http_code
  http_code=$(echo "$response" | tail -1)
  local body
  body=$(echo "$response" | sed '$d')
  local success
  success=$(echo "$body" | jq -r '.success // false')
  if [[ "$success" != "true" ]]; then
    local errors
    errors=$(echo "$body" | jq -r '.errors[]?.message // empty' 2>/dev/null || echo "Unknown error")
    warn "API returned success=false (HTTP $http_code): $errors"
    echo "$body"
    return 1
  fi
  echo "$body"
}


echo ""
echo -e "${BOLD}╔════════════════════════════════════════════════╗${NC}"
echo -e "${BOLD}║   DosSaud Lab — Cloudflare Zero Trust Setup    ║${NC}"
echo -e "${BOLD}╚════════════════════════════════════════════════╝${NC}"
echo ""

# ══════════════════════════════════════════════════════════════════════
# STEP 1: Enable One-Time PIN identity provider
# ══════════════════════════════════════════════════════════════════════
log "Step 1/4: Configuring One-Time PIN (OTP) identity provider..."

# Check if OTP already exists
existing_otp=$(cf_api GET "/accounts/${ACCOUNT_ID}/access/identity_providers" 2>/dev/null || echo '{}')
otp_exists=$(echo "$existing_otp" | jq -r '.result[]? | select(.type == "onetimepin") | .id' 2>/dev/null || echo "")

if [[ -n "$otp_exists" ]]; then
  ok "OTP identity provider already exists (ID: $otp_exists)"
else
  otp_result=$(cf_api POST "/accounts/${ACCOUNT_ID}/access/identity_providers" \
    --json '{
      "name": "One-time PIN login",
      "type": "onetimepin",
      "config": {}
    }' 2>/dev/null) && {
    otp_id=$(echo "$otp_result" | jq -r '.result.id // "unknown"')
    ok "OTP identity provider created (ID: $otp_id)"
  } || {
    warn "Could not create OTP provider — may already exist or permissions missing"
  }
fi


# ══════════════════════════════════════════════════════════════════════
# STEP 2: Create Access custom block pages (identity + non-identity)
# ══════════════════════════════════════════════════════════════════════
log "Step 2/4: Creating Access custom block pages..."

# Read the inline HTML for the access block page
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ACCESS_BLOCK_HTML_FILE="${SCRIPT_DIR}/../pages/access-block.html"

if [[ -f "$ACCESS_BLOCK_HTML_FILE" ]]; then
  ACCESS_BLOCK_HTML=$(cat "$ACCESS_BLOCK_HTML_FILE")
else
  warn "access-block.html not found at $ACCESS_BLOCK_HTML_FILE — using fallback"
  ACCESS_BLOCK_HTML="<html><body style='background:#0A0E17;color:#fff;font-family:sans-serif;display:flex;align-items:center;justify-content:center;height:100vh'><div style='text-align:center'><h1>Access Denied</h1><p>DosSaud Lab - Contact admin@dossaud.cc</p></div></body></html>"
fi

# Escape HTML for JSON
ACCESS_BLOCK_JSON=$(echo "$ACCESS_BLOCK_HTML" | jq -Rs '.')

# Create identity failure block page
identity_page=$(cf_api POST "/accounts/${ACCOUNT_ID}/access/custom_pages" \
  -d "{
    \"name\": \"DosSaud Lab - Identity Block\",
    \"type\": \"identity_denied\",
    \"custom_html\": ${ACCESS_BLOCK_JSON}
  }" 2>/dev/null) && {
  page_id=$(echo "$identity_page" | jq -r '.result.uid // .result.id // "unknown"')
  ok "Identity block page created (ID: $page_id)"
} || {
  warn "Could not create identity block page — may need Pay-as-you-go or Enterprise plan"
}

# Create non-identity failure block page
non_identity_page=$(cf_api POST "/accounts/${ACCOUNT_ID}/access/custom_pages" \
  -d "{
    \"name\": \"DosSaud Lab - Non-Identity Block\",
    \"type\": \"forbidden\",
    \"custom_html\": ${ACCESS_BLOCK_JSON}
  }" 2>/dev/null) && {
  page_id=$(echo "$non_identity_page" | jq -r '.result.uid // .result.id // "unknown"')
  ok "Non-identity block page created (ID: $page_id)"
} || {
  warn "Could not create non-identity block page"
}


# ══════════════════════════════════════════════════════════════════════
# STEP 3: Customize Access login page branding
# ══════════════════════════════════════════════════════════════════════
log "Step 3/4: Configuring Access login page branding..."

login_result=$(cf_api PUT "/accounts/${ACCOUNT_ID}/access/organizations" \
  -d "{
    \"name\": \"${ORG_NAME}\",
    \"login_design\": {
      \"background_color\": \"${BG_COLOR}\",
      \"text_color\": \"#E8ECF0\",
      \"logo_path\": \"${LOGO_URL}\",
      \"header_text\": \"DosSaud Lab Access\",
      \"footer_text\": \"Protected by DosSaud Lab Gateway\"
    }
  }" 2>/dev/null) && {
  auth_domain=$(echo "$login_result" | jq -r '.result.auth_domain // "unknown"')
  ok "Login page branding configured (auth domain: $auth_domain)"
} || {
  warn "Could not update login branding — trying PATCH instead..."
  login_result=$(cf_api PATCH "/accounts/${ACCOUNT_ID}/access/organizations" \
    -d "{
      \"login_design\": {
        \"background_color\": \"${BG_COLOR}\",
        \"text_color\": \"#E8ECF0\",
        \"logo_path\": \"${LOGO_URL}\",
        \"header_text\": \"DosSaud Lab Access\",
        \"footer_text\": \"Protected by DosSaud Lab Gateway\"
      }
    }" 2>/dev/null) && {
    ok "Login page branding configured via PATCH"
  } || {
    warn "Could not update login branding — do it manually in the ZT dashboard"
  }
}


# ══════════════════════════════════════════════════════════════════════
# STEP 4: Configure Gateway block page (URL redirect)
# ══════════════════════════════════════════════════════════════════════
log "Step 4/4: Configuring Gateway block page redirect..."

gateway_result=$(cf_api PATCH "/accounts/${ACCOUNT_ID}/gateway/configuration" \
  -d "{
    \"settings\": {
      \"block_page\": {
        \"name\": \"${ORG_NAME}\",
        \"enabled\": true,
        \"logo_path\": \"${LOGO_URL}\",
        \"header_text\": \"Access Blocked by DosSaud Lab\",
        \"background_color\": \"${BG_COLOR}\",
        \"mailto_address\": \"${ADMIN_EMAIL}\",
        \"mailto_subject\": \"Gateway Block - Access Request\",
        \"suppress_footer\": false
      }
    }
  }" 2>/dev/null) && {
  ok "Gateway block page customization applied"
} || {
  warn "Could not set Gateway block page via API"
  log "Alternative: Set URL redirect in ZT dashboard:"
  log "  Reusable components > Custom pages > Account Gateway block page > Manage"
  log "  Choose 'URL redirect' and enter:"
  log "  ${BLOCK_PAGE_URL}"
  log "  Enable 'Send policy context'"
}

echo ""
echo -e "${BOLD}────────────────────────────────────────────────${NC}"
echo -e "${GREEN}Setup complete.${NC}"
echo ""
echo -e "  ${BOLD}Next steps:${NC}"
echo ""
echo -e "  1. Push repo to GitHub and enable GitHub Pages"
echo -e "     Then update GITHUB_PAGES_URL and re-run, OR"
echo -e "     update the logo URL in the ZT dashboard manually."
echo ""
echo -e "  2. For Gateway URL redirect block page:"
echo -e "     Dashboard > Reusable components > Custom pages"
echo -e "     > Account Gateway block page > Manage"
echo -e "     > URL redirect > ${CYAN}${BLOCK_PAGE_URL}${NC}"
echo -e "     > Enable '${BOLD}Send policy context${NC}'"
echo ""
echo -e "  3. Assign block pages to your Access applications:"
echo -e "     Applications > [Your App] > Settings > Block page"
echo ""
echo -e "  4. Create an Access policy to allow OTP login:"
echo -e "     Applications > [Your App] > Policies > Add"
echo -e "     Include: Emails ending in @dossaud.cc"
echo ""
echo -e "${BOLD}────────────────────────────────────────────────${NC}"