#!/bin/bash
# Write the exact-size Audrey PC/GEOS image to the verified replacement CF card.
set -euo pipefail

disk=/dev/disk6
raw=/dev/rdisk6
project_dir="$(cd "$(dirname "$0")/.." && pwd)"
expected_bytes=32112640
case "${1:-}" in
  --app)
    # Our own DOS app, built by scripts/build-audrey-app.py SRC NAME.
    mode=app
    app_name="${2:?usage: flash-audrey.sh --app NAME [--check]}"
    image="$project_dir/build/audrey-$app_name-62720.img"
    expected_sha=$(cat "$image.sha256" 2>/dev/null || true)
    shift 2
    ;;
  --single)
    mode=single
    image="$project_dir/build/audrey-single-62720.img"
    expected_sha=7bed73ed19656dc6803dda7e02db4270c5ac88de72e39e1815e8d283fc1ae7a6
    shift
    ;;
  --autostart)
    mode=autostart
    image="$project_dir/build/audrey-autostart-62720.img"
    expected_sha=ac8b2edb29cb3cb74f2c5a259da97a01231c75c154e6a67355666533fe69e84b
    shift
    ;;
  --kiosk)
    mode=kiosk
    image="$project_dir/build/audrey-kiosk-62720.img"
    expected_sha=4afbcaf4b51d4f1a3ae41c4bc653996cc07485f9b879d76306e9913d4516aa9b
    shift
    ;;
  *)
    mode=desktop
    image="$project_dir/build/audrey-62720.img"
    expected_sha=3e35f99c0c85893fc4e2b6f1d24b3c051667812a6f34cebcefc1e65bfe277d4d
    ;;
esac

if [[ ! -f "$image" ]]; then
  echo "Missing image: $image" >&2
  exit 1
fi

actual_bytes=$(stat -f %z "$image")
actual_sha=$(shasum -a 256 "$image" | awk '{print $1}')
if [[ "$actual_bytes" != "$expected_bytes" || "$actual_sha" != "$expected_sha" ]]; then
  echo "The image does not match the prepared Audrey build." >&2
  exit 1
fi

info=$(diskutil info -plist "$disk")
DISK_INFO="$info" python3 - <<'PY'
import os, plistlib, sys
p = plistlib.loads(os.environ['DISK_INFO'].encode())
checks = {
    'DeviceIdentifier': 'disk6',
    'TotalSize': 32112640,
    'Internal': False,
    'Removable': True,
    'WholeDisk': True,
}
for key, value in checks.items():
    if p.get(key) != value:
        sys.exit(f'Card identity check failed: {key}={p.get(key)!r}, expected {value!r}')
print('Verified external removable disk6: 32,112,640 bytes.')
PY

if [[ "${1:-}" == "--check" ]]; then
  echo "Image and target checks passed. No write performed."
  exit 0
fi

echo "Writing $(basename "$image") to $disk. Existing card contents will be erased."
diskutil unmountDisk "$disk"
sudo dd if="$image" of="$raw" bs=1m
sync
if [[ "$mode" == "app" ]]; then
  echo "Verifying boot region and trailer; D: is writable and may change on macOS..."
  sudo python3 "$project_dir/scripts/verify-audrey-kiosk.py" --app "$app_name"
elif [[ "$mode" == "single" ]]; then
  echo "Verifying boot region and trailer; D: is writable and may change on macOS..."
  sudo python3 "$project_dir/scripts/verify-audrey-kiosk.py" --single
elif [[ "$mode" == "autostart" ]]; then
  echo "Verifying boot region and trailer; D: is writable and may change on macOS..."
  sudo python3 "$project_dir/scripts/verify-audrey-kiosk.py" --autostart
elif [[ "$mode" == "kiosk" ]]; then
  echo "Verifying boot region and trailer; D: is writable and may change on macOS..."
  sudo python3 "$project_dir/scripts/verify-audrey-kiosk.py"
else
  echo "Reading the card back for a byte-for-byte comparison..."
  sudo cmp -n "$expected_bytes" "$image" "$raw"
  echo "SUCCESS: card matches the prepared image byte for byte."
fi
echo "On Audrey, hold Datebook ONLY while plugging in power for a RAM boot."
