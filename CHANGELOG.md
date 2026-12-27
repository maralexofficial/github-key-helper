# Changelog

All notable changes to github-key-helper are documented here.
The format follows Keep a Changelog; versions follow Semantic
Versioning.

## [Unreleased]

### Changed

- Dev version identity: `main` carries the next release version
  with a `-dev` suffix in `VERSION`; dev installs report
  `X.Y.Z-dev+<commit>` in `--version`, the install marker and
  installer output. Only the tagged release artifact carries the
  bare `X.Y.Z`.

## [1.0.0] - 2026-12-17

### Added

- `github-key`: create a dedicated ed25519 SSH key per GitHub
  repository (`~/.ssh/github_<owner>_<repo>`, alias
  `github-<owner>-<repo>`, `IdentitiesOnly yes`) and print the
  deploy-key next steps. `--no-passphrase`, `--version`.
- Bootstrap installer following the wireguard-installer pattern:
  `bash bootstrap.sh install|update`, stable channel by default
  (latest GitHub Release, SHA-256 verified against `SHA256SUMS`,
  fail-closed without a release), `--version vX.Y.Z` pin/rollback,
  `--channel dev` clones main over git from the local clone origin
  or `GITHUB_KEY_HELPER_REPOSITORY`.
- Canonical installation layout `/opt/github-key-helper` with
  `/usr/local/bin/github-key` symlink and ownership marker;
  `install.sh`/`update.sh` are local-tree only, updates keep a
  timestamped backup and refuse downgrades unless explicitly
  allowed or pinned.
- One clean output format for all scripts: `[INFO]`, `[ OK ]`,
  `[WARN]`, `[FAIL]`.
