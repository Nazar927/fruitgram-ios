#!/bin/bash
# Keeps the project open on a Mac and builds again after every push to the
# branch "dev": only what changed is compiled, so mistakes show up in minutes.
# What happens is written to the branch "dev-log" every half a minute:
#   status.txt  commit, state, time       errors.txt  compiler messages
#   tail.txt    the last lines            log.txt     the end of the full output
# A commit with [stop] in its message ends the session. A finished app is put
# into the draft release "live" for the tests (draft_asset=live.ipa).
# With FRUITGRAM_DEMO=1 the same for a test build with a made-up account: the
# branch is "demo-log", the file is demo.ipa.
NAME=live; LOG_BRANCH=dev-log
if [ -n "$FRUITGRAM_DEMO" ]; then NAME=demo; LOG_BRANCH=demo-log; fi
TG=/Users/Shared/telegram-ios
REPO="$GITHUB_WORKSPACE/fruitgram"
OUT="$GITHUB_WORKSPACE/live"
SESSION_END=$((SECONDS + ${SESSION_MINUTES:-310} * 60))
AUTH="AUTHORIZATION: basic $(printf 'x-access-token:%s' "$GH_TOKEN" | base64)"
mkdir -p "$OUT/log" && cd "$OUT/log" && git init -q && git config user.name Fruitgram && git config user.email fruitgram@users.noreply.github.com

publish() { # publish <state>
  cd "$OUT/log" || return
  {
    echo "commit: $(git -C "$REPO" log -1 --format='%h %s' 2>/dev/null)"
    echo "state: $1"
    echo "building for: $(((SECONDS - BUILD_START) / 60)) min, session left: $(((SESSION_END - SECONDS) / 60)) min"
    echo "time: $(date -u +%H:%M:%S)"
    grep -oE "\[[0-9,]+ / [0-9,]+\]" "$OUT/build.log" 2>/dev/null | tail -1
  } > status.txt
  cut -c1-600 "$OUT/build.log" > cut.txt 2>/dev/null
  grep -nE "error:|ERROR: |warning: .*treated as|FAILED|Traceback|expected [0-9]+ of" cut.txt | sort -t: -k2 -u | sort -n | head -400 > errors.txt
  tail -60 cut.txt > tail.txt
  tail -c 400000 cut.txt > log.txt; rm -f cut.txt
  git add -A && git commit -q --amend -m "live: $1" 2>/dev/null || git commit -q -m "live: $1"
  git -c http.https://github.com/.extraheader="$AUTH" push -qf "https://github.com/$GITHUB_REPOSITORY.git" "HEAD:refs/heads/$LOG_BRANCH" 2>/dev/null
}

prepare() { # the newest version of the changes on clean sources
  cd "$TG" && git checkout -q -- . && git clean -fdq submodules Telegram/Telegram-iOS \
    && git submodule --quiet foreach --recursive 'git checkout -q -- .' && python3 "$REPO/patches/apply_fruitgram.py" "$TG" \
    && bash "$REPO/tools/check_patches.sh" "$TG"
}

build() {
  cd "$TG" || exit 1
  if [ "$(uname -m)" = "x86_64" ]; then python3 "$REPO/tools/bazel_x86.py"; fi
  python3 -u build-system/Make/Make.py --cacheDir="$HOME/telegram-bazel-cache" build \
    --configurationPath=build-system/fruitgram-configuration.json --codesigningInformationPath=build-system/fake-codesigning \
    --configuration=release_arm64 --buildNumber="$((100100 + ${BUILD_NUMBER:-0}))" --continueOnError
}

finish() { # the app for the tests
  mkdir -p "$GITHUB_WORKSPACE/out" "$GITHUB_WORKSPACE/symbols"
  python3 "$REPO/tools/package_ipa.py" "$TG/bazel-bin/Telegram/Telegram.ipa" "$GITHUB_WORKSPACE/out/Fruitgram.ipa" || return 1
  rm -rf "$GITHUB_WORKSPACE"/symbols/* && cp -RL "$TG"/bazel-bin/Telegram/*.dSYM "$GITHUB_WORKSPACE/symbols/"
  cp "$GITHUB_WORKSPACE/out/Fruitgram.ipa" "$OUT/$NAME.ipa"
  (cd "$GITHUB_WORKSPACE" && zip -qr "$OUT/$NAME-symbols.zip" symbols)
  gh release view live -R "$GITHUB_REPOSITORY" >/dev/null 2>&1 || gh release create live --draft -R "$GITHUB_REPOSITORY" --title "live build (temporary)" --notes "Test builds without an API key."
  gh release upload live "$OUT/$NAME.ipa" "$OUT/$NAME-symbols.zip" --clobber -R "$GITHUB_REPOSITORY"
}

CURRENT=""; STATE="waiting"; BUILD_PID=""; BUILD_START=$SECONDS; LAST_PUBLISH=0
python3 "$TG/build-system/Make/ImportCertificates.py" --path "$TG/build-system/fake-codesigning/certs"
while [ $SECONDS -lt $SESSION_END ]; do
  cd "$REPO" || exit 1
  git fetch -q origin dev 2>/dev/null
  NEW=$(git rev-parse origin/dev)
  if [ "$NEW" != "$CURRENT" ]; then
    if [ -n "$BUILD_PID" ] && kill -0 "$BUILD_PID" 2>/dev/null; then
      pkill -INT -f "bazel-.* build " ; for i in $(seq 1 60); do kill -0 "$BUILD_PID" 2>/dev/null || break; sleep 1; done
      kill "$BUILD_PID" 2>/dev/null
    fi
    CURRENT="$NEW"; git checkout -qf "$NEW"
    if git log -1 --format=%s | grep -q "\[stop\]"; then publish "stopped"; break; fi
    BUILD_START=$SECONDS; rm -f "$OUT/result"
    (prepare && build && finish; echo $? > "$OUT/result") > "$OUT/build.log" 2>&1 &
    BUILD_PID=$!; STATE="building"
  fi
  if [ "$STATE" = "building" ] && [ -f "$OUT/result" ]; then
    if [ "$(cat "$OUT/result")" = 0 ]; then STATE="SUCCESS"; else STATE="FAILED"; fi
    publish "$STATE"; LAST_PUBLISH=$SECONDS
  elif [ "$STATE" = "building" ] && [ $((SECONDS - LAST_PUBLISH)) -ge 30 ]; then
    publish building; LAST_PUBLISH=$SECONDS
  fi
  sleep 8
done
[ -n "$BUILD_PID" ] && kill -0 "$BUILD_PID" 2>/dev/null && pkill -INT -f "bazel-.* build " && sleep 20
exit 0
