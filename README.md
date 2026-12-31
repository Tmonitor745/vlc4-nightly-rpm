# vlc4-nightly-rpm

Unofficial VLC 4.0 nightly RPMs for Fedora 44 and Nobara 44, built daily by
GitHub Actions and served as a signed dnf repo from GitHub Pages. VideoLAN does
not make or support these.

The package installs to `/opt/vlc4`, runs as `vlc4`, and keeps its settings in
`~/.config/vlc4`, so it sits next to the normal VLC 3 package.

## Set up

    sudo dnf install git gh gnupg2
    gh auth login
    ./setup.sh

The script creates the public GitHub repo, a signing key used only for it, the
Pages site, and starts the first build. Back up the key file it names.

## Use

`setup.sh` prints the two commands that add the repo and install the package.
To go back a build: `sudo dnf downgrade vlc4-nightly` (the last 3 are kept).

## Files

| File | What it does |
| --- | --- |
| `vlc4-nightly.spec.in` | The package recipe |
| `optional-deps.txt` | Extra codecs and features to build in |
| `.github/workflows/build.yml` | Daily check, build, test, publish. Change `FEDORA` here |
| `scripts/smoke-test.sh` | A build that fails this is never published |
| `scripts/publish.sh` | Signs packages and builds the dnf repo |

## Good to know

- GitHub pauses scheduled runs after 60 days without commits to the repo. It
  emails first, and the Actions tab has a button to turn them back on.
- If dnf reports a missing `Qt_6.x_PRIVATE_API`, Fedora's Qt is newer than
  Nobara's. Wait for Nobara to catch up; VLC 3 is unaffected.
