#!/bin/bash
# Which part of loading hangs inside LiveContainer: runs the app with different
# work done in advance and writes down what its threads are doing.
LC=com.kdt.livecontainer
mkdir -p out
gh run download "$RUN_ID" -R "$GITHUB_REPOSITORY" -n Fruitgram-symbols -D symbols
xcrun simctl install booted LiveContainer.app
bash tools/sim_run.sh $LC lc-itself 4
HOME_LC=$(xcrun simctl get_app_container booted $LC data)
read -r GUEST FOLDER < <(python3 tools/lc_prepare.py Payload/*.app "$HOME_LC")
echo "guest $GUEST in $FOLDER"
for WHAT in nothing photos view photos,view; do
  INJECT=1 SAMPLE=1 PREWARM=$WHAT bash tools/sim_run.sh $LC "try-$WHAT" 12 -selected "$GUEST"
done
python3 tools/symbolicate.py symbols out/*-sample.txt
for WHAT in nothing photos view photos,view; do
  echo "=================== main thread, prepared: $WHAT"
  sed -n '/com.apple.main-thread/,/^    [0-9]* Thread_/p' "out/try-$WHAT-sample.txt" | cut -c1-230 | head -90
done
