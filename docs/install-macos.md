# Install on macOS

Queravue for macOS is signed with its own certificate and is not notarized by Apple, so macOS blocks the first launch until you approve it once. It runs on Apple Silicon and Intel Macs with macOS 12 or later.

Download `Queravue-<version>-macos-universal.dmg` only from the [GitHub Releases page](https://github.com/doubledare704/queravue/releases).

## Install

1. Open the DMG.
2. Drag **Queravue** onto the **Applications** folder next to it.
3. Eject the DMG and start Queravue from Applications.

Do not run it from the DMG: the background agent cannot be enabled from there.

![The open DMG window with the Applications folder and the Queravue app](images/install-macos/dmg-window.png)

## Approve the first launch

The first start shows **"Queravue" Not Opened** and offers no way to continue.

![macOS warning: Queravue Not Opened, with the buttons Move to Trash and Done](images/install-macos/not-opened.png)

1. Click **Done** (not "Move to Trash").
2. Open **System Settings**, then **Privacy & Security**.
3. Scroll to **Security** and click **Open Anyway** next to the message about Queravue.
4. Confirm with **Open Anyway** and your password or Touch ID.

![Security section of Privacy & Security: Queravue was blocked to protect your Mac, with the Open Anyway button](images/install-macos/open-anyway.png)

![Confirmation dialog: Open Queravue?, with the buttons Move to Trash, Open Anyway and Done](images/install-macos/confirm-open.png)

![Password prompt: Touch ID or an administrator password is needed to continue, with the buttons Use Password and Cancel](images/install-macos/touch-id.png)

Queravue starts normally from then on. A managed Mac may not offer **Open Anyway**; ask your administrator.

## Uninstall

1. If you enabled the background agent: open the task manager, open the agent menu in the agent bar and choose **Stop agent**. This also removes it from login.
2. Quit Queravue and move it from Applications to the Trash.

If you deleted the app first, remove the agent in Terminal:

```bash
launchctl bootout gui/$(id -u)/com.queravue.agent
rm ~/Library/LaunchAgents/com.queravue.agent.plist
```

Your data stays. To remove it too, delete these; this cannot be undone:

- `~/Library/Application Support/Queravue`: connections, history and logs.
- `~/Queravue`: your workspace with saved queries and scripts.
- The items named `Queravue` in Keychain Access: saved passwords.

## Updates

On first launch Queravue asks whether to check for updates daily. The check sends only the app version and OS, and nothing installs without your click. To change the answer or check now, open the command palette and choose **Updates**. **Include beta versions** there also offers release candidates. Turning it off does not go back to an older version.
