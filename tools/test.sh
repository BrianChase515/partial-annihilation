#!/bin/sh
# Run one headless-style test of the game without disturbing whoever is playing it.
#   sh tools/test.sh [-t seconds] <love args...>      e.g.  sh tools/test.sh -t 120 --crafttest 8
#
# - opens LOVE in the background (open -g): the test window never takes focus or jumps in front
#   of a game you are playing
# - all output goes to a log file in the temp folder, printed in full at the end
# - a hard timeout (default 300 s) kills that test's process - only that one, found by a tag
#   on its command line - and says so, with the last lines it printed, instead of leaving a
#   frozen window behind
# Exit code: 0 ok, 1 the game printed ERROR, 2 timed out.
cd "$(dirname "$0")/.." || exit 1
LIMIT=300
if [ "$1" = "-t" ]; then LIMIT=$2; shift 2; fi
TAG="patest$$_$(date +%s)"
# (in the temp folder: macOS won't let an app launched by `open` write into a protected folder
# such as ~/Downloads, where the repo may live - the launch fails with error -10810)
LOG="${TMPDIR:-/tmp}/pa-test-$TAG.log"
: > "$LOG"
START=$(date +%s)
# (one argument with spaces in it - "--crafttest 10 8" from a shell loop that doesn't split words,
# zsh's default - is split here: the game would take it as one unknown flag and sit on the menu)
if [ $# -eq 1 ] && [ "${1#* }" != "$1" ]; then
  # shellcheck disable=SC2086
  set -- $1
fi
# (open doesn't hand the environment over: pass the test dials - PA_*, BS_* - along by name)
ENVARGS=""
for v in $(env | grep -E '^(PA|BS)_[A-Za-z0-9_]*=' | cut -d= -f1); do ENVARGS="$ENVARGS --env $v=$(printenv "$v")"; done
if [ "$(uname)" = "Darwin" ]; then
  # shellcheck disable=SC2086
  open -g -n -W $ENVARGS --stdout "$LOG" --stderr "$LOG" -a /Applications/love.app --args "$PWD" --tag "$TAG" "$@" &
else
  love . --tag "$TAG" "$@" > "$LOG" 2>&1 &
fi
WAITER=$!
STATUS=0
while kill -0 "$WAITER" 2>/dev/null; do
  if [ $(( $(date +%s) - START )) -ge "$LIMIT" ]; then
    # (what the stuck process was actually started with, before it goes)
    STUCKCMD=$(ps -axo pid,etime,command | grep "$TAG" | grep -v grep)
    [ -z "$STUCKCMD" ] && STUCKCMD=$(ps -axo pid,etime,command | grep "[l]ove.app/Contents/MacOS/love")
    pkill -f "$TAG" 2>/dev/null
    sleep 1
    pkill -9 -f "$TAG" 2>/dev/null
    STATUS=2
    break
  fi
  sleep 1
done
wait "$WAITER" 2>/dev/null
RC=$?
grep -v "^curl: " "$LOG"
if [ $STATUS -eq 2 ]; then
  echo "TIMEOUT: killed after ${LIMIT}s (args: $*) - the lines above are everything it printed"
  echo "TIMEOUT: process at the time: ${STUCKCMD:-none found with this run tag}"
elif grep -q "^ERROR\|^STUCK\|^WATCHDOG" "$LOG"; then
  STATUS=1
elif [ $RC -ne 0 ] || [ ! -s "$LOG" ]; then
  echo "LAUNCH FAILED: LOVE exited with code $RC and printed nothing"
  STATUS=1
fi
echo "[test.sh] $* -> $([ $STATUS -eq 0 ] && echo ok || ([ $STATUS -eq 1 ] && echo ERROR || echo TIMEOUT)) in $(( $(date +%s) - START ))s"
rm -f "$LOG"
exit $STATUS
