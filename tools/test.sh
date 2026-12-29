#!/bin/sh
# Every check, side by side. Usage: MLENGINE=/path/to/mlengine tools/test.sh [parts…]
cd "$(dirname "$0")/.." || exit 1
E=${MLENGINE:-godot}; O=${OUT:-build/tests}; mkdir -p "$O"
[ $# -eq 0 ] && set -- first trade fish race traffic save pirogue pirogue_moteur peche canot_rapide baleiniere pousseur
printf '%s\n' "$@" | xargs -P "${JOBS:-4}" -I{} sh -c '
case {} in first|trade|fish|race|traffic|save|cost) s=play;; *) s=physics;; esac
XDG_DATA_HOME="'"$O"'/home_{}" timeout 170 "'"$E"'" --headless --audio-driver Dummy --path . --fixed-fps 60 tests/$s.tscn -- {} >"'"$O"'/{}.log" 2>&1; echo "{}: exit $?"'
