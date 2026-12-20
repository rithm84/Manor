#!/usr/bin/env bash
# Writes Config/Environment.xcconfig for an environment from macos/config/<environment>.env, then generates the
# Xcode project.
#
#   scripts/generate.sh [staging|production]     (default staging)
set -euo pipefail
cd "$(dirname "$0")/.."
MODE="${1:-staging}"
ENV_FILE="../macos/config/$MODE.env"
[[ -f "$ENV_FILE" ]] || { echo "Missing $ENV_FILE (SUPABASE_URL and SUPABASE_KEY)" >&2; exit 1; }
set -a; source "$ENV_FILE"; set +a
if [[ "$MODE" == production ]]; then NAME="Manor"; BUNDLE="app.manor.ios"; SCHEME="manor"
else NAME="Manor Staging"; BUNDLE="app.manor.ios.$MODE"; SCHEME="manor-$MODE"; fi
# The signing team: MANOR_TEAM_ID if set, else the team of this Mac's Apple signing certificate (the one the Mac
# app is signed with). Needed only to install on an iPhone; simulator builds don't sign with it.
TEAM="${MANOR_TEAM_ID:-$(security find-identity -v -p codesigning 2>/dev/null \
  | grep -E '"(Apple Development|Apple Distribution|Developer ID Application): ' | head -1 \
  | sed -E 's/.*\(([A-Z0-9]{10})\)".*/\1/')}"
mkdir -p Config
URL_ESCAPED="$(printf '%s' "$SUPABASE_URL" | sed 's#//#/$()/#')"
# xcconfig treats // as a comment, so the URL's slashes are split with an empty variable.
cat > Config/Environment.xcconfig <<EOF
MANOR_APP_NAME = $NAME
MANOR_BUNDLE_ID = $BUNDLE
MANOR_URL_SCHEME = $SCHEME
MANOR_ENVIRONMENT = $MODE
MANOR_SUPABASE_URL = $URL_ESCAPED
MANOR_SUPABASE_KEY = $SUPABASE_KEY
DEVELOPMENT_TEAM = $TEAM
EOF
xcodegen generate --quiet
echo "Generated ManorPhone.xcodeproj for $MODE ($BUNDLE)${TEAM:+, team $TEAM}"
