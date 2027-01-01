# Releasing for macOS

`.github/workflows/release.yml` builds `Queravue-<version>-macos-universal.dmg` (ADR 0044). A `v*` tag signs it with the release certificate and creates a **draft** GitHub Release. A manual run of the workflow is a dry run: it signs with a throwaway certificate and only uploads the DMG as a workflow artifact.

## Once: the signing certificate

One certificate signs every release, so the app keeps the same identity. Do not create a second one unless the first is lost or leaked.

In a checkout on your Mac, outside any synced folder:

```bash
read -rs P12_PASSWORD && export P12_PASSWORD
```

```bash
dev/macos-keychain.sh cert ~/queravue-signing.p12 "Queravue" 7300
```

Use a long random password from your password manager. The certificate is valid for 20 years, is not marked as trusted and does not need to be in your login keychain.

Back up `queravue-signing.p12` and its password offline, in two places, before anything else.

## Once: the GitHub environment

1. In the repository settings, create the environment `release`. Require your approval, and limit deployment to tags matching `v*`.
2. Store the secrets in that environment, not in the repository:

```bash
base64 -i ~/queravue-signing.p12 | gh secret set MACOS_CERT_P12_BASE64 --env release
```

```bash
gh secret set MACOS_CERT_PASSWORD --env release
```

3. Delete `~/queravue-signing.p12` once the backup is verified, and `unset P12_PASSWORD`.

## Once: the update signing key

The app accepts only updates signed with this key (ADR 0045). If it is lost, everyone has to install the next version by hand. A tag build fails until both halves are in place.

With `bin/generate_keys` from the [Sparkle release](https://github.com/sparkle-project/Sparkle/releases) named in `release.yml`, which keeps the key in your login keychain and prints the public key:

```bash
bin/generate_keys --account queravue
```

Put the printed public key after `SPARKLE_PUBLIC_KEY =` in `app/macos/Runner/Configs/AppInfo.xcconfig` and commit it. Export the private key, store it in the `release` environment, back the file up offline, then delete it:

```bash
bin/generate_keys --account queravue -x sparkle.key
```

```bash
gh secret set SPARKLE_ED_KEY --env release < sparkle.key
```

The app reads `appcast.xml` from the latest published release. GitHub leaves prereleases out of "latest", so installs are not offered a release candidate.

Installs with **Include beta versions** on read the `appcast.xml` of the `beta-feed` release instead. Publishing any `v*` release, prerelease or not, copies its appcast there (`beta-feed.yml`). Do not delete that release. Publishing an older version after a newer candidate puts the older one in the beta feed until the next publish.

## Each release

1. Run the workflow manually (Actions, Release, **Run workflow**) and try the DMG.
2. Push the tag, for example `v1.0.0-rc.1`, and approve the `release` environment.
3. Download the DMG from the draft release, install it as in [Install on macOS](install-macos.md), then publish the draft.

If a tag run fails after the draft exists, delete the draft before running it again.

Every macOS job runs on Intel runners, because GitHub often has no free arm64 Mac; the arm64 core is cross-built. CI therefore never starts the arm64 core: try the DMG on an Apple Silicon Mac before publishing. If a job is still cancelled with "The job was not acquired by Runner", use **Re-run failed jobs**; the finished jobs are kept.

## Local build

This puts a temporary keychain with a throwaway certificate on your keychain search list; `delete` removes it again.

```bash
KEYCHAIN="$(mktemp -d)/test.keychain-db"
IDENTITY="$(dev/macos-keychain.sh create "$KEYCHAIN")"
make dmg-macos IDENTITY="$IDENTITY" KEYCHAIN="$KEYCHAIN" VERSION=0.0.0-dev
dev/macos-keychain.sh delete "$KEYCHAIN"
```

A local core is built for your Mac's architecture only, and the DMG is named after it. `make dmg-macos` signs the app in `app/build/` in place.

## App icon

The Queravue icon uses seven PNG files in `app/macos/Runner/Assets.xcassets/AppIcon.appiconset/` (16, 32, 64, 128, 256, 512 and 1024 pixels). Keep the filenames when updating the artwork.
