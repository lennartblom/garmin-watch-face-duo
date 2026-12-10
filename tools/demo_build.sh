#!/bin/bash
# Debug build with a demo scene, for screenshots.
# Usage: tools/demo_build.sh <device> <scene 0|1|2> <out.prg> [goals]
# "goals" turns the green-goals setting on. SLOTS="17,5" picks the data
# fields (Complications types, upper,lower; default 5,21).
set -euo pipefail
cd "$(dirname "$0")/.."
SDK="$(cat "$HOME/Library/Application Support/Garmin/ConnectIQ/current-sdk.cfg")"
KEY="${KEY:-../garmin-watchface/developer_key.der}"
GOALS=false; [ "${4:-}" = goals ] && GOALS=true
SLOTS="${SLOTS:-5, 21}"
sed -i '' "s/const DEMO_SCENE = [0-9];/const DEMO_SCENE = $2;/; s/const DEMO_GOALS = [a-z]*;/const DEMO_GOALS = $GOALS;/; s/const DEMO_SLOTS = \[.*\];/const DEMO_SLOTS = [$SLOTS];/" source/FaceView.mc
trap 'sed -i "" "s/const DEMO_SCENE = [0-9];/const DEMO_SCENE = 0;/; s/const DEMO_GOALS = [a-z]*;/const DEMO_GOALS = false;/; s/const DEMO_SLOTS = \[.*\];/const DEMO_SLOTS = [5, 21];/" source/FaceView.mc' EXIT
"$SDK/bin/monkeyc" -d "$1" -f monkey.jungle -o "$3" -y "$KEY" | grep -E 'BUILD|ERROR'
