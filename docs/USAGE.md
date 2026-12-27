# Usage

## Create a deploy key

```bash
github-key maralexofficial/nexora-core-dev
```

This creates `~/.ssh/github_maralexofficial_nexora-core-dev`
(ed25519, 0600) and appends an alias block to `~/.ssh/config`:

```text
# GitHub repository: maralexofficial/nexora-core-dev
Host github-maralexofficial-nexora-core-dev
    HostName github.com
    User git
    IdentityFile "/home/user/.ssh/github_maralexofficial_nexora-core-dev"
    IdentitiesOnly yes
```

The tool prints the public key as a plain, copyable line plus
numbered next steps. Add the public key as a **deploy key** in the
repository settings
(`https://github.com/OWNER/REPOSITORY/settings/keys`), read-only
unless the machine must push. Never add it as an account key: that
would grant access to every repository of the account and defeat
the per-repository isolation.

Options:

- `--no-passphrase` creates the key without a passphrase prompt
  (usual for server deploy keys; with a passphrase, `git pull`
  needs a running ssh-agent).
- Repo-only input (`github-key REPOSITORY`) keeps the old naming
  without owner; `OWNER/REPOSITORY` is recommended.
- `--version` prints the tool version: `X.Y.Z-dev+<short-commit>`
  for dev installs, bare `X.Y.Z` for releases.

## Use the key

After adding the deploy key on GitHub:

```bash
ssh -T github-maralexofficial-nexora-core-dev
git clone git@github-maralexofficial-nexora-core-dev:maralexofficial/nexora-core-dev.git
```

`ssh -T` answers "successfully authenticated" but exits with
status 1, because GitHub provides no shell access. That is OK.

For an existing checkout:

```bash
git remote set-url origin git@github-maralexofficial-nexora-core-dev:maralexofficial/nexora-core-dev.git
```

## Safety behavior

- Existing key files or aliases are never overwritten.
- Invalid owner/repository names and extra path segments
  (`a/b/c`) are rejected.
- A failure mid-run rolls back the half-created key and config
  entry, so a retry is not blocked by leftovers.
- If an earlier `Host` block shadows the new alias (first value
  wins in SSH config), the tool warns with the effective
  `IdentityFile` instead of silently producing a broken alias.

## Output format

Every script uses one format: `[INFO]` progress and facts and
`[ OK ]` finished steps on stdout, `[WARN]` and `[FAIL]` on
stderr. Indented detail lines carry values and numbered next
steps. No banners, no emojis; the public key stays a plain,
copyable line.
