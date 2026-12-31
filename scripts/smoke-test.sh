#!/usr/bin/env bash
# Checks an installed vlc4-nightly package. Any failure stops the release.
# Usage: smoke-test.sh [plugin ...]   (plugins that must be present)
set -euo pipefail
plugins=/opt/vlc4/lib64/vlc/plugins

for p in "$@"; do
    [[ -n $(find "$plugins" -name "lib${p}_plugin.so" -print -quit) ]] ||
        { echo "FAIL: plugin '$p' was not built"; exit 1; }
done

missing=$(find /opt/vlc4 -type f \( -name '*.so*' -o -perm -u+x \) -exec ldd {} + 2>/dev/null |
    grep 'not found' | sort -u || true)
[[ -z $missing ]] || { echo "FAIL: missing libraries"; echo "$missing"; exit 1; }

# VLC refuses to run as root
home=$(mktemp -d) && chmod 777 "$home"
as_user() { setpriv --reuid=65534 --regid=65534 --clear-groups env HOME="$home" XDG_RUNTIME_DIR="$home" "$@"; }

as_user vlc4 --version

# Decode one second of generated audio with no display or sound card
python3 - "$home/tone.wav" <<'PY'
import math, struct, sys, wave
with wave.open(sys.argv[1], "wb") as w:
    w.setnchannels(1); w.setsampwidth(2); w.setframerate(44100)
    w.writeframes(b"".join(struct.pack("<h", int(8000 * math.sin(i / 16))) for i in range(44100)))
PY
as_user timeout 60 vlc4 -I dummy --aout dummy --vout dummy --play-and-exit \
    -vv "$home/tone.wav" vlc://quit > "$home/log" 2>&1 ||
    { echo "FAIL: playback"; tail -40 "$home/log"; exit 1; }
grep -qiE 'wav.*demux|demux.*wav' "$home/log" ||
    { echo "FAIL: test file was not opened"; tail -40 "$home/log"; exit 1; }
echo "Smoke test passed"
