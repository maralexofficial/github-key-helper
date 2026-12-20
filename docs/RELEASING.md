# Releasing

Production runs tagged, version-checked releases only; `main` is
the development state and a push never deploys anything.

## Release checklist

1. Freeze the shipped content. Bump `VERSION` and add the matching
   `CHANGELOG.md` section in the same change.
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
