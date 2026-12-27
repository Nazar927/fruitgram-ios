#!/bin/bash
# Puts the app to test into ./Payload.
set -e
if [ -n "$RUN_ID" ]; then
  gh run download "$RUN_ID" -R "$GITHUB_REPOSITORY" -n Fruitgram-ipa -D ipa
else
  # The file disappears for a minute while a new build replaces it.
  for attempt in $(seq 1 20); do
    ID=$(gh api "repos/$GITHUB_REPOSITORY/releases" --jq ".[] | select(.draft) | .assets[] | select(.name==\"$ASSET\" and .state==\"uploaded\") | .id" | head -1)
    [ -n "$ID" ] && break
    echo "$ASSET is not there yet"; sleep 15
  done
  mkdir -p ipa
  gh api -H "Accept: application/octet-stream" "repos/$GITHUB_REPOSITORY/releases/assets/$ID" > ipa/app.ipa
fi
# A made-up key goes the same way as the real one on the owner's computer.
echo "$TEST_KEY" > test-key.txt
python3 "$(dirname "$0")/add_key.py" ipa/*.ipa ipa-with-key.ipa test-key.txt
unzip -q ipa-with-key.ipa
ls Payload
