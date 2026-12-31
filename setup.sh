#!/usr/bin/env bash
# One-time setup: creates the GitHub repo, a signing key, and the Pages site,
# then starts the first build. Run it on your own PC from this folder.
# Usage: ./setup.sh [repo-name]
set -euo pipefail
cd "$(dirname "$0")"
name=${1:-vlc4-nightly-rpm}

for c in git gh gpg; do
    command -v "$c" >/dev/null || { echo "Missing $c. Run: sudo dnf install git gh gnupg2"; exit 1; }
done
gh auth status >/dev/null 2>&1 || { echo "Sign in first: gh auth login"; exit 1; }
# Pushing files under .github/workflows needs this extra permission
gh auth status 2>&1 | grep -q "workflow" || gh auth refresh -h github.com -s workflow
gh auth setup-git

owner=$(gh api user --jq .login)
repo=$owner/$name
if gh repo view "$repo" >/dev/null 2>&1; then
    echo "$repo already exists. Pick another name: ./setup.sh some-name"; exit 1
fi

# A key used only for this repo, kept apart from your personal keys
keydir=${XDG_DATA_HOME:-$HOME/.local/share}/$name-signing-key
if [[ ! -s $keydir/private.asc ]]; then
    mkdir -p "$keydir"; chmod 700 "$keydir"
    (
        export GNUPGHOME=$keydir/gnupg
        mkdir -p "$GNUPGHOME"; chmod 700 "$GNUPGHOME"
        gpg --batch --pinentry-mode loopback --passphrase '' \
            --quick-generate-key "$name package signing" rsa4096 sign never
        umask 077
        gpg --batch --armor --export-secret-keys > "$keydir/private.asc"
        gpgconf --kill all
    )
fi

[[ -d .git ]] || git init -q -b main
git add -A
git diff --cached --quiet || git -c user.name="$owner" \
    -c user.email="$owner@users.noreply.github.com" commit -qm "VLC 4 nightly RPM builds"

gh repo create "$repo" --public --description "Unofficial VLC 4 nightly RPMs for Fedora and Nobara"
gh secret set GPG_PRIVATE_KEY --repo "$repo" < "$keydir/private.asc"
gh api -X POST "repos/$repo/pages" -f build_type=workflow >/dev/null
git remote remove origin 2>/dev/null || true
git remote add origin "https://github.com/$repo.git"
git push -u origin HEAD:main   # this push starts the first build

echo
echo "Done. Watch the build: https://github.com/$repo/actions"
echo "Back up your signing key: $keydir/private.asc"
echo "When the build is green:"
echo "  sudo curl -fLo /etc/yum.repos.d/vlc4-nightly.repo https://${owner,,}.github.io/$name/vlc4-nightly.repo"
echo "  sudo dnf install vlc4-nightly"
