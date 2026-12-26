# Install on Linux

Queravue runs on x64 Ubuntu 22.04 or later and Debian 12 or later, with GTK 3. Saving passwords needs a Secret Service keyring (GNOME Keyring or KWallet); Queravue never stores them in plain text.

Download only from the [GitHub Releases page](https://github.com/doubledare704/queravue/releases).

## Check the download

The release has `SHA256SUMS` and its [minisign](https://jedisct1.github.io/minisign/) signature. With the public key from the release notes:

```bash
minisign -V -P <public key> -m SHA256SUMS
```

```bash
sha256sum -c --ignore-missing SHA256SUMS
```

## .deb

```bash
sudo apt install ./Queravue-<version>-linux-x64.deb
```

To uninstall, run `sudo apt remove queravue`. This also removes the background agent's registration and stops its process.

## AppImage

```bash
chmod +x Queravue-<version>-linux-x64.AppImage
```

Keep the file where it will stay, then start it. It needs FUSE (`fusermount3`), which desktop Ubuntu and Debian include.

The background agent's registration points at the file. If you move or replace it, enable the agent again. To uninstall, turn the background agent off in Queravue first, then delete the file.

## What stays

Uninstalling keeps your connections and settings, and the passwords in the keyring.
