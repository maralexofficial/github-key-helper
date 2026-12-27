# Releasing

Production runs tagged, version-checked releases only; `main` is
the development state and a push never deploys anything.

## Version identity

On `main`, `VERSION` always carries the next release version with
a `-dev` suffix (e.g. `1.0.0-dev`). A dev build or install reports
itself everywhere a version is shown (`github-key --version`, the
install marker, installer/bootstrap output) as
`X.Y.Z-dev+<short-commit>`, so two different commits never present
the same bare version. The bare `X.Y.Z` exists only in the tagged
release artifact: `scripts/build-release.sh --tag vX.Y.Z` requires
the tag to match the `VERSION` base and the `CHANGELOG.md`
section, then writes the bare `X.Y.Z` into the tarball `VERSION`
(without `COMMIT`). Immediately after a release, `main` moves to
the next `X.Y.Z-dev`.

## Release checklist

1. Freeze the shipped content. `VERSION` on `main` already names
   the release as `X.Y.Z-dev`; add the matching `CHANGELOG.md`
   `[X.Y.Z]` section in the same change.
2. Run the guard and the test suite:

   ```bash
   python3 scripts/guard.py .
   bash tests/run.sh
   ```

3. Build the artifacts through the one build script:

   ```bash
   bash scripts/build-release.sh --tag vX.Y.Z
   ```

   It verifies tag/`VERSION`/`CHANGELOG.md` agreement, builds the
   tarball from the explicit runtime allowlist (reproducible:
   sorted entries, owner/group 0:0, fixed mtime, normalized
   modes), emits `bootstrap.sh`, `install.sh` and `update.sh` as
   their own assets, writes `SHA256SUMS` covering every asset and
   verifies it, and extracts `RELEASE-NOTES.md` from the changelog.
4. Create the GitHub release for the tag with exactly these
   assets: `github-key-helper-X.Y.Z.tar.gz`, `bootstrap.sh`,
   `install.sh`, `update.sh`, `SHA256SUMS`. Never move a tag.
5. Verify the published bootstrap resolves the new release as
   latest stable and installs it with checksum verification.
6. Move `main` to the next `X.Y.Z-dev` in `VERSION` right after
   the release, so dev installs never report the released bare
   version.

`release.yml` only runs the tests and calls
`bash scripts/build-release.sh`; a manual release uses exactly the
same build. Workflow files are uploaded by the maintainer.

The tarball holds its files in the archive root (no top-level
directory); `bootstrap.sh` extracts without `--strip-components`
and expects `VERSION` in the root. The same source tree and
`SOURCE_DATE_EPOCH` always produce the same bytes (`gzip -n`,
normalized modes). Outputs in the output directory (default
`dist/`): the tarball, `bootstrap.sh`, `install.sh` and
`update.sh` as mode-0755 assets, `SHA256SUMS` covering all of
them, and `RELEASE-NOTES.md` (extracted from `CHANGELOG.md`,
not an asset).
