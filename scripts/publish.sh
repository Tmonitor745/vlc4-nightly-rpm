#!/usr/bin/env bash
# Sign new RPMs, store them as a GitHub release, and build the dnf repo from
# the newest releases. Runs in the workflow's publish job.
# Usage: publish.sh <dir-with-new-rpms> <site-dir>
set -euo pipefail

new=$1 site=$2
keep=3   # builds kept for "dnf downgrade"; older releases are deleted

: "${GPG_PRIVATE_KEY:?Add the GPG_PRIVATE_KEY secret first (setup.sh does this)}"
GNUPGHOME=$(mktemp -d); export GNUPGHOME
trap 'gpgconf --kill all 2>/dev/null || true; rm -rf "$GNUPGHOME"' EXIT
gpg --batch --quiet --import <<< "$GPG_PRIVATE_KEY"
unset GPG_PRIVATE_KEY
key=$(gpg --list-secret-keys --with-colons | awk -F: '$1 == "fpr" { print $10; exit }')

repo=$site/fedora/$FEDORA/x86_64
mkdir -p "$repo"
gpg --armor --export "$key" > "$site/RPM-GPG-KEY"

# Both spellings of the key setting: rpm 6 uses the first, older rpm the second
rpmsign --addsign --define "_openpgp_sign gpg" --define "_openpgp_sign_id $key" \
    --define "_gpg_name $key" "$new"/*.rpm
rpmkeys --import "$site/RPM-GPG-KEY"
rpmkeys --checksig "$new"/*.rpm

rpm=$(find "$new" -name '*.x86_64.rpm' | head -1)
version=$(rpm -qp --qf '%{VERSION}-%{RELEASE}' "$rpm")
tag=f$FEDORA-${version//\~/-}
gh release create "$tag" "$new"/*.rpm --title "VLC $version" --notes \
    "Unofficial VLC 4.0 nightly, built from https://github.com/videolan/vlc/commit/$COMMIT"

mapfile -t tags < <(gh release list --limit 100 --json tagName,createdAt,publishedAt \
    --jq "[.[] | select(.tagName | startswith(\"f$FEDORA-\"))] | sort_by(.publishedAt) | reverse | .[].tagName")
for t in "${tags[@]:0:keep}"; do
    gh release download "$t" --pattern '*.x86_64.rpm' --dir "$repo" --skip-existing
done

createrepo_c --quiet "$repo"
gpg --batch --yes --armor --detach-sign --local-user "$key" "$repo/repodata/repomd.xml"

owner=${GH_REPO%%/*} name=${GH_REPO#*/}
url=$(gh api "repos/$GH_REPO/pages" --jq .html_url 2>/dev/null || echo "https://${owner,,}.github.io/$name/")
url=${url%/}
cat > "$site/vlc4-nightly.repo" <<EOF
[vlc4-nightly]
name=VLC 4 nightly (unofficial)
baseurl=$url/fedora/\$releasever/\$basearch/
enabled=1
gpgcheck=1
repo_gpgcheck=1
gpgkey=$url/RPM-GPG-KEY
metadata_expire=6h
EOF
cat > "$site/index.html" <<EOF
<!DOCTYPE html>
<html lang="en"><meta charset="utf-8"><title>VLC 4 nightly RPMs</title>
<h1>VLC 4 nightly RPMs</h1>
<p>Unofficial builds for Fedora $FEDORA and Nobara $FEDORA. Not made or supported by VideoLAN.</p>
<pre>sudo curl -fLo /etc/yum.repos.d/vlc4-nightly.repo $url/vlc4-nightly.repo
sudo dnf install vlc4-nightly</pre>
<p>Latest: $version</p>
<p><a href="https://github.com/$GH_REPO">Packaging source</a> and
<a href="https://github.com/$GH_REPO/releases">source RPMs</a></p>
</html>
EOF

# Delete old releases last, once everything above has worked
for t in "${tags[@]:keep}"; do
    gh release delete "$t" --cleanup-tag --yes
done
