#!/bin/sh
# Commander Only tuning: many bot games, a summary of how they ended and what hurt the Commanders.
#   tools/twinbatch.sh <games> <minutes> <format 2|4|2v2> <level> [size] [first seed]
# (dev tool; LOVE defaults to the macOS app bundle, override with LOVE=...)
LOVE=${LOVE:-/Applications/love.app/Contents/MacOS/love}
N=${1:-8}; MIN=${2:-20}; FMT=${3:-2}; LVL=${4:-5}; SIZE=${5:-96}; S0=${6:-100}
cd "$(dirname "$0")/.."
i=0
while [ $i -lt "$N" ]; do
  seed=$((S0 + i))
  echo "== seed $seed"
  "$LOVE" . --twintest "$MIN" "$seed" "$SIZE" "$FMT" "$LVL" 2>&1 | grep -E "^(RESULT|CMDDEATH|TWINSTAT|ERROR|Error)|traceback"
  i=$((i + 1))
done
