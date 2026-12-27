# Installation

## Online installation (bootstrap)

The single online entry point is `bootstrap.sh`. The default
channel is **stable**: the latest non-prerelease GitHub Release,
with the tarball verified against the release `SHA256SUMS` and the
payload `VERSION` checked against the tag. Without a stable
release it fails closed and never falls back to `main`.

```bash
curl -fsSL https://github.com/maralexofficial/github-key-helper/releases/latest/download/bootstrap.sh | sudo bash -s -- install
curl -fsSL https://github.com/maralexofficial/github-key-helper/releases/latest/download/bootstrap.sh | sudo bash -s -- update
```

Options:

- `--version vX.Y.Z` pins exactly that stable release. In update
  mode, pinning an older release is the explicit rollback.
- `--channel dev` is the explicit opt-in to the development state
  on `main`. Dev installs report `X.Y.Z-dev+<short-commit>` (the
  commit is pinned in `/opt/github-key-helper/COMMIT` and in the
  install marker); only stable releases report the bare `X.Y.Z`. It is cloned over git from the local clone's origin
  remote (SSH alias / deploy key included, so private repositories
  work) or from `GITHUB_KEY_HELPER_REPOSITORY`. Without a local
  clone and without that override it fails closed; there is no
  unauthenticated archive download.
- `--allow-downgrade` (update only) permits installing an older
  version than the installed one.

Environment equivalents: `GITHUB_KEY_HELPER_CHANNEL`,
`GITHUB_KEY_HELPER_VERSION`, `GITHUB_KEY_HELPER_REPOSITORY`
(owner/repo slug or full clone URL; wins over the slug derived
from the local clone origin, default
`maralexofficial/github-key-helper`). Selection flags and
environment are consumed by `bootstrap.sh` and never forwarded.

## From a git clone

```bash
bash install.sh
bash update.sh
bash uninstall.sh
```

`install.sh` and `update.sh` are local-tree only: piped alone
without a tree they refuse and point at `bootstrap.sh`.

## Canonical paths

- Program tree: `/opt/github-key-helper` (`bin/`, `lib/`,
  `VERSION`, `bootstrap.sh`, `install.sh`, `update.sh`,
  `uninstall.sh`, ownership marker `.github-key-helper-install`)
- Symlink: `/usr/local/bin/github-key`

Re-running `install.sh` over an existing installation is refused;
use the update path. Updates back up the previous tree to
`/opt/github-key-helper.backup-YYYYMMDD-HHMMSS`, verify the new
version afterwards and roll back to the backup on failure.
Downgrades are refused unless `--allow-downgrade` or a pinned
release. User keys and `~/.ssh/config` are never touched.

## Test overrides

For the test suite only: `GITHUB_KEY_HELPER_ROOT` prefixes all
paths, `GITHUB_KEY_HELPER_INSTALL_DIR` / `GITHUB_KEY_HELPER_BIN_DIR`
override single paths, `GITHUB_KEY_HELPER_TEST_INSTALL=true` skips
the root and standard-path checks, `GITHUB_KEY_HELPER_SOURCE_DIR`
forces a source tree, `GITHUB_KEY_HELPER_ALLOW_REINSTALL=true`
permits an explicit full reinstall. Outside test mode, non-standard
paths are refused.
