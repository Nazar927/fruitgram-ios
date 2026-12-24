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
# A made-up key goes the same way as the real one on the owner's computer.
echo "$TEST_KEY" > test-key.txt
python3 "$(dirname "$0")/add_key.py" ipa/*.ipa ipa-with-key.ipa test-key.txt
unzip -q ipa-with-key.ipa
ls Payload
