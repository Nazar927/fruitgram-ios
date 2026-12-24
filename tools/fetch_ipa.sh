#!/bin/bash
# Puts the app to test into ./Payload.
set -e
if [ -n "$RUN_ID" ]; then
  gh run download "$RUN_ID" -R "$GITHUB_REPOSITORY" -n Fruitgram-ipa -D ipa
else
  ID=$(gh api "repos/$GITHUB_REPOSITORY/releases" --jq ".[] | select(.draft) | .assets[] | select(.name==\"$ASSET\") | .id" | head -1)
  mkdir -p ipa
  gh api -H "Accept: application/octet-stream" "repos/$GITHUB_REPOSITORY/releases/assets/$ID" > ipa/app.ipa
fi
unzip -q ipa/*.ipa
ls Payload
