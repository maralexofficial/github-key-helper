# Security model

- **Per-repository keys.** Each key is a GitHub deploy key scoped
  to exactly one repository, read-only unless write access is
  explicitly enabled on GitHub. A compromised server exposes only
  the repositories whose keys it holds, never the whole account.
- **Private keys stay local.** `github-key` generates the key pair
  on the machine that will use it, stores the private key with
  mode 0600 in a 0700 `~/.ssh`, and only ever prints the public
  key. Never share or copy the private key.
- **`IdentitiesOnly yes`.** The alias offers exactly its own key,
  so keys are not leaked to other hosts through agent offers.
- **Verified installation.** The stable bootstrap channel verifies
  the release tarball against the release `SHA256SUMS` and the
  payload `VERSION` against the tag, and fails closed without a
  release. The dev channel clones over git from the local clone
  origin or an explicit override, so SSH aliases and deploy keys
  keep working and no unauthenticated archive is ever fetched.
- **Ownership marker.** Install, update and uninstall only act on
  the marked program tree (`/opt/github-key-helper` with
  `.github-key-helper-install`). Uninstall removes only that tree
  and its symlink.
- **User data is out of scope.** Install, update and uninstall
  never read or modify SSH keys or `~/.ssh/config`. Updates keep a
  timestamped backup of the previous program tree and roll back
  on failure; downgrades need an explicit flag or a pinned
  release.
- **No secrets in the repository.** The release tarball is built
  from an explicit runtime allowlist, so tests, CI configuration
  and local files cannot leak into a release.
- **Alias check limits.** The duplicate-alias check matches exact
  aliases on real `Host` lines only (commented lines and dots in
  repository names never false-match); aliases defined via SSH
  `Include` directives are not seen by it, which is why the
  effective `IdentityFile` is verified afterwards.
