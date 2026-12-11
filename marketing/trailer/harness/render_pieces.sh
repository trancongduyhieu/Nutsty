#!/bin/bash
# Render every app piece of the cinematic trailer and crop it into public/seq/<piece>-<lang>/.
set -e
cd "$(dirname "$0")/.."
TMP=${TMP_DIR:-/tmp/nutsty-pieces}
APP=$TMP/fakeapp; mkdir -p $APP; ln -sfn "$(cd ../.. && pwd)/assets" $APP/assets
job() { # name qml preset lang scale seconds crop(x,y,w,h in points)
  local out=$TMP/$1-$4
  rm -rf $out
  python3 harness/render_lyrics.py --dpr --qml $2 --preset $3 --lang $4 --scale $5 --seconds $6 --warmup 1.5 --app-dir $APP --out $out 2>/dev/null | tail -1
  python3 harness/crop_seq.py $out public/seq/$1-$4 $5 $7
}
for L in vi en; do
  job notch NotchHarness.qml 0 $L 6 12 380,0,516,190   # one at a time: in parallel they ran out of memory
  job duet DuetHarness.qml 0 $L 3 18 520,30,756,470   # one at a time: in parallel they ran out of memory
  job note PiecesHarness.qml 2 $L 3 6 228,152,444,396   # one at a time: in parallel they ran out of memory
  job search NotchHarness.qml 1 $L 4 8.5 258,0,760,480   # one at a time: in parallel they ran out of memory
  job notenotch NotchHarness.qml 2 $L 4 8 258,0,760,480   # one at a time: in parallel they ran out of memory
  wait
done
