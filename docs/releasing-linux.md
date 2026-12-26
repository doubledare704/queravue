# Releasing for Linux

The release workflow builds `Queravue-<version>-linux-x64.AppImage` and `.deb` on Ubuntu 22.04, installs, runs and uninstalls both on Ubuntu 24.04, and signs `SHA256SUMS` over every release artifact (ADR 0044). A manual run is a dry run: it signs with a throwaway key.

## Once: the signing key

A tag build fails without it. On your own machine, outside any synced folder, with a long random password:

```bash
minisign -G -p queravue-minisign.pub -s queravue-minisign.key
```

Back up both files and the password offline. Then store the secrets in the `release` environment (see [releasing for macOS](releasing-macos.md)):

```bash
gh secret set MINISIGN_SECRET_KEY --env release < queravue-minisign.key
```

```bash
gh secret set MINISIGN_PASSWORD --env release
```

Delete the local key once the backup is verified. Put the public key (the second line of `queravue-minisign.pub`) in each release's notes before publishing the draft.

## Local build

On x64 Linux, with `APPIMAGETOOL` and `APPIMAGE_RUNTIME` pointing at the versions pinned in `release.yml`:

```bash
make linux-packages VERSION=0.0.0-dev
```

`dev/verify-linux-packages.sh dist 0.0.0-dev` installs and removes both; run it on a throwaway machine only.
