#!/bin/bash
# Writes the stock 3Com QNX restore card (system region only; the Audrey's top
# 256 KB boot region is not part of it). On the Audrey, Datebook + Power with
# this card puts the original QNX software back into internal flash.
cd "$(dirname "$0")/.." || exit 1
bash scripts/flash-audrey.sh --app qnx-restore
status=$?
echo
echo "Flash script exited with status $status. Press Return to close this window."
read -r _
exit "$status"
