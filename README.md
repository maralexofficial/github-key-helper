# github-key-helper

Create a dedicated SSH key per GitHub repository, with a matching
SSH config alias, so a server only ever holds keys that are scoped
to exactly one repository (deploy keys) instead of one account-wide
key.

## Contents

- [Features](#features)
- [Requirements](#requirements)
- [Installation](#installation)
- [Canonical paths](#canonical-paths)
- [Configuration](#configuration)
- [CLI reference](#cli-reference)
- [Scheduling](#scheduling)
- [Container deployment](#container-deployment)
- [Uninstallation](#uninstallation)
- [Development and releases](#development-and-releases)
- [Documentation](#documentation)
- [License](#license)

## Features

- One ed25519 key per repository: `~/.ssh/github_<owner>_<repo>`
  with alias `github-<owner>-<repo>` and `IdentitiesOnly yes`, so
  keys never collide across owners and are never offered to the
  wrong host.
- Strict input validation, exact alias collision checks, rollback
  of half-created keys/config entries, fingerprint output and an
  effective-config check (`ssh -G`) that warns when an earlier
  `Host` block shadows the new alias.
- Numbered next steps pointing at the repository deploy-key page
  (read-only by default), never at the account-wide keys page.
- Bootstrap installer following the wireguard-installer pattern:
  stable channel by default (latest GitHub Release, SHA-256
  verified, fail-closed without a release), `--version vX.Y.Z`
  pin/rollback, `--channel dev` clones main over git from the local
  clone origin or `GITHUB_KEY_HELPER_REPOSITORY`.
- One clean output format everywhere: `[INFO]`, `[ OK ]`,
  `[WARN]`, `[FAIL]`.

## Requirements

- Linux with Bash, OpenSSH client tools (`ssh`, `ssh-keygen`),
  `awk`, `grep`; `curl`, `tar` and `sha256sum` for the stable
  bootstrap channel; `git` for the dev channel.
- Root for the system-wide installation.

## Installation

Online, through the bootstrap (stable release, SHA-256 verified):

```bash
curl -fsSL https://github.com/maralexofficial/github-key-helper/releases/latest/download/bootstrap.sh | sudo bash -s -- install
```

Pin a release or use the development state explicitly:

```bash
bash bootstrap.sh install --version v1.0.0
bash bootstrap.sh install --channel dev
```

From a git clone, the installer runs from the local tree:

```bash
bash install.sh
```

`install.sh` and `update.sh` are local-tree only; piped alone they
refuse and point at `bootstrap.sh`. See
[docs/INSTALL.md](docs/INSTALL.md).

## Canonical paths

| Path | Purpose |
| --- | --- |
| `/opt/github-key-helper` | Program tree (`bin/`, `lib/`, `VERSION`, installer scripts, ownership marker) |
| `/usr/local/bin/github-key` | Symlink into the program tree |
| `~/.ssh/github_<owner>_<repo>` | Per-repository private key (0600) |
| `~/.ssh/config` | Alias block appended per key (0600) |

Updates keep a timestamped backup next to the program tree
(`/opt/github-key-helper.backup-YYYYMMDD-HHMMSS`). User keys and
`~/.ssh/config` are never touched by install, update or uninstall.

## Configuration

There is no configuration file. Source selection for the bootstrap
can be set via environment: `GITHUB_KEY_HELPER_CHANNEL`
(`stable`/`dev`), `GITHUB_KEY_HELPER_VERSION` (`vX.Y.Z`) and
`GITHUB_KEY_HELPER_REPOSITORY` (owner/repo slug or clone URL; wins
over the slug derived from the local clone origin, default
`maralexofficial/github-key-helper`). See
[docs/INSTALL.md](docs/INSTALL.md) for the test overrides.

## CLI reference

```text
github-key [--no-passphrase] OWNER/REPOSITORY
github-key [--no-passphrase] REPOSITORY
github-key --version

bash bootstrap.sh install [--channel stable|dev] [--version vX.Y.Z]
bash bootstrap.sh update  [--channel stable|dev] [--version vX.Y.Z]
                          [--allow-downgrade]
bash install.sh
bash update.sh [--allow-downgrade]
bash uninstall.sh [--yes]
```

See [docs/USAGE.md](docs/USAGE.md) for examples and
[docs/SECURITY.md](docs/SECURITY.md) for the security model.

## Scheduling

Not applicable: github-key-helper is an interactive CLI tool and
installs no timers or services.

## Container deployment

Not applicable: the tool manages keys in the user's `~/.ssh` on the
host. Run it on the machine that should hold the deploy key.

## Uninstallation

```bash
bash uninstall.sh
```

Removes only the marked program tree and its symlink. SSH keys and
`~/.ssh/config` are expressly left untouched.

## Development and releases

Work happens on `main`; production runs tagged, version-checked
releases only. `main` carries `X.Y.Z-dev` in `VERSION` and dev
installs report `X.Y.Z-dev+<short-commit>`; the bare `X.Y.Z`
exists only in the tagged release artifact. Release artifacts are built with
`bash scripts/build-release.sh` (tarball, `bootstrap.sh`,
`install.sh`, `update.sh`, `SHA256SUMS`, release notes). Tests run
with `bash tests/run.sh`; the code-structure guard with
`python3 scripts/guard.py .`. See
[docs/RELEASING.md](docs/RELEASING.md).

## Documentation

- [docs/INSTALL.md](docs/INSTALL.md) — installation, channels, paths
- [docs/USAGE.md](docs/USAGE.md) — creating and using deploy keys
- [docs/SECURITY.md](docs/SECURITY.md) — security model
- [docs/RELEASING.md](docs/RELEASING.md) — release process

## License

MIT, see [LICENSE](LICENSE).
