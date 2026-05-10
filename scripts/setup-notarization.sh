#!/usr/bin/env bash
# One-time setup: stores notarization credentials in your login keychain
# under the profile name "HirunoNotarization". After this, scripts/release.sh
# can notarize without you typing anything.
#
# Prereqs:
#   1. Apple ID enrolled in the paid Apple Developer Program
#   2. App-specific password generated at https://appleid.apple.com
#      (Sign-In and Security -> App-Specific Passwords -> Generate)
#   3. Team ID (10 chars), visible in your Developer ID cert name
#
# Run:  bash scripts/setup-notarization.sh
set -euo pipefail

PROFILE_NAME="HirunoNotarization"
TEAM_ID_DEFAULT="VV9H6X2WST"

echo "Setting up notarytool credentials in keychain profile '$PROFILE_NAME'."
echo "You'll be prompted for: Apple ID, Team ID, app-specific password."
echo

read -r -p "Apple ID email: " APPLE_ID
read -r -p "Team ID [$TEAM_ID_DEFAULT]: " TEAM_ID
TEAM_ID=${TEAM_ID:-$TEAM_ID_DEFAULT}

xcrun notarytool store-credentials "$PROFILE_NAME" \
    --apple-id "$APPLE_ID" \
    --team-id "$TEAM_ID"

echo
echo "Done. The release script will now use --keychain-profile $PROFILE_NAME"
echo "(no password ever appears in scripts or env vars)."
