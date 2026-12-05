#!/bin/bash
cd "$(dirname "$0")/.." || exit 1
bash scripts/flash-audrey.sh --app exhibit
status=$?
echo
echo "Flash script exited with status $status. Press Return to close this window."
read -r _
exit "$status"
