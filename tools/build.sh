#!/bin/bash
# Builds into bin/:
#   Duo-mip.prg     sideload build for the fenix 8 Solar 47mm (MIP)
#   Duo-amoled.prg  sideload build for the fenix 8 43mm (AMOLED)
#   Duo.iq          Connect IQ Store package for every device in manifest.xml
# Signs with the Hairline developer key unless KEY is set.
set -euo pipefail
cd "$(dirname "$0")/.."

SDK="$(cat "$HOME/Library/Application Support/Garmin/ConnectIQ/current-sdk.cfg")"
export PATH="$SDK/bin:$PATH"
KEY="${KEY:-../garmin-watchface/developer_key.der}"
mkdir -p bin

monkeyc -d fenix8solar47mm -r -f monkey.jungle -o bin/Duo-mip.prg -y "$KEY"
monkeyc -d fenix843mm -r -f monkey.jungle -o bin/Duo-amoled.prg -y "$KEY"
if [ "${1:-}" = "--store" ]; then
    monkeyc -e -r -f monkey.jungle -o bin/Duo.iq -y "$KEY"
fi

ls -l bin/
