#!/bin/bash
cd "$(dirname "$0")"
rm -f out_*.jsonl done_*
for r in "0 30" "30 60" "60 90" "90 120"; do
  set -- $r
  ( nice -n 2 node aud.js $1 $2 300 > out_$1.jsonl 2> err_$1.txt; touch done_$1 ) &
done
wait
cat out_0.jsonl out_30.jsonl out_60.jsonl out_90.jsonl > all.jsonl
touch done_all
