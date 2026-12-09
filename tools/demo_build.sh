#!/bin/bash
# Debug build with a demo scene, for screenshots.
# Usage: tools/demo_build.sh <device> <scene 0|1|2> <out.prg>
set -euo pipefail
cd "$(dirname "$0")/.."
SDK="$(cat "$HOME/Library/Application Support/Garmin/ConnectIQ/current-sdk.cfg")"
KEY="${KEY:-../garmin-watchface/developer_key.der}"
sed -i '' "s/const DEMO_SCENE = [0-9];/const DEMO_SCENE = $2;/" source/FaceView.mc
trap 'sed -i "" "s/const DEMO_SCENE = [0-9];/const DEMO_SCENE = 0;/" source/FaceView.mc' EXIT
"$SDK/bin/monkeyc" -d "$1" -f monkey.jungle -o "$3" -y "$KEY" | grep -E 'BUILD|ERROR'
