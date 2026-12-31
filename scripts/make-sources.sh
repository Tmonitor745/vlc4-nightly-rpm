#!/usr/bin/env bash
# Fetch one VLC commit plus its media library, and write the spec file.
# Usage: make-sources.sh <commit> <release-number> <output-dir>
set -euo pipefail

commit=$1 release=$2 out=$(mkdir -p "$3" && cd "$3" && pwd)
here=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

git init -q "$work/vlc"
git -C "$work/vlc" fetch -q --depth 1 https://github.com/videolan/vlc.git "$commit"
git -C "$work/vlc" checkout -q FETCH_HEAD

short=${commit:0:10}
stamp=$(TZ=UTC git -C "$work/vlc" show -s --date=format-local:%Y%m%d%H%M --format=%cd)

# Shown in the About window, since the tarball has no git history
echo "4.0.0-dev-g$short" > "$work/revision.txt"
git -C "$work/vlc" archive --prefix="vlc-$short/" \
    --add-file="$work/revision.txt" --format=tar -o "$work/vlc.tar" HEAD
# --add-file puts it at the top level; VLC wants it in src/
tar -C "$work" -xf "$work/vlc.tar"
mv "$work/vlc-$short/revision.txt" "$work/vlc-$short/src/revision.txt"
tar -C "$work" --owner=0 --group=0 -cJf "$out/vlc-$short.tar.xz" "vlc-$short"

# VLC pins the exact media library version and its checksum; use both
ml=$work/vlc/contrib/src/medialibrary
mlver=$(sed -n 's/^MEDIALIBRARY_VERSION *:= *//p' "$ml/rules.mak")
mlfile=medialibrary-$mlver.tar.bz2
# Same two places VLC's own build tries: its mirror, which often lacks the
# newest version, then the project's release archive. The checksum decides.
fetch_medialibrary() {
    local url
    for url in \
        "${ML_MIRROR:-https://downloads.videolan.org/pub/contrib/medialibrary}/$mlfile" \
        "${ML_ARCHIVE:-https://code.videolan.org/videolan/medialibrary/-/archive}/$mlver/$mlfile"
    do
        echo "Trying $url"
        if curl -fsSL --retry 3 -o "$out/$mlfile" "$url" &&
           (cd "$out" && sha512sum -c "$ml/SHA512SUMS"); then
            return 0
        fi
        rm -f "$out/$mlfile"
    done
    echo "Could not download media library $mlver from any source" >&2
    return 1
}
[[ ${SKIP_MEDIALIBRARY:-0} == 1 ]] || fetch_medialibrary

sed -e "s/@SHORT@/$short/g" -e "s/@STAMP@/$stamp/g" \
    -e "s/@RELEASE@/$release/g" -e "s/@MLVER@/$mlver/g" \
    "$here/vlc4-nightly.spec.in" > "$out/vlc4-nightly.spec"
echo "Prepared VLC $short ($stamp) with media library $mlver"
