# mac-auto-setup
Auto setup system for macOS.

Supports macOS 15, 26 and 27 on Apple Silicon. CI runs the full setup on each of them every week.

## Downloads
To get started please run:
```
sh -c "$(curl -fsSL https://raw.githubusercontent.com/AkkeyLab/mac-auto-setup/master/download.sh)"
```

## Installation
Every script is safe to run again.

| Command | What it does |
|:--|:--|
|`~/mac-auto-setup/setup.sh`|Command line tools, dotfiles, Ruby / Go, SSH and Git. Asks before optional steps|
|`~/mac-auto-setup/app.sh`|GUI apps in `Brewfile.apps`|
|`~/mac-auto-setup/appstore.sh`|App Store apps in `Brewfile.appstore`|
|`~/mac-auto-setup/update.sh`|Updates all of the above|

Dotfiles load the shared settings in `settings/` from their first line. Put personal settings below that line in `~/.zshrc`, `~/.gitconfig` and so on; they take precedence. Replaced files are kept in `~/.mac-auto-setup-backup/`.

## Dependency policy
- Official Homebrew repositories only, no third-party taps. Every entry in `Brewfile` states why it is there.
- Prefer what ships with macOS. zsh, Vim and Git are the system versions; completion, key bindings and Vim settings are plain files in this repository.
- Never pipe remote code into a shell. The Homebrew installer is pinned to a commit and checked against a SHA-256.
- Ruby and Go releases must be at least 7 days old (`settings/mise/config.toml`).
- No passwords or tokens in scripts or dotfiles. `gh auth login` keeps the GitHub token in the keychain.

## Testing
| Command | What it checks | Installs anything |
|:--|:--|:--|
|`tests/static.sh`|Syntax, ShellCheck and the dependency policy|No|
|`tests/sandbox.sh`|`setup.sh` in throwaway home directories: new, existing, and moving from YADR|No|
|`tests/packages.sh`|Packages and App Store apps that were renamed or discontinued|No|
|`tests/vm.sh`|Everything from `download.sh` on, in a brand-new macOS VM|Only in the VM|
|`tests/verify.sh`|The result of `setup.sh` on this machine|No|

CI runs all of them except `tests/vm.sh`. Run that one before a clean install or after a macOS release. It needs [Tart](https://tart.run) and tens of GB of disk space:
```
brew trust --formula openai/tools/tart
brew install openai/tools/tart
tests/vm.sh
```

## Moving from the YADR version
No clean install needed. First see what is customized on that Mac. This is read-only, hides credentials and also works if you copy just this one file over:
```
bash inventory.sh > ~/Desktop/inventory.txt
```

Then run `setup.sh`. It carries over:

- lines added to `~/.yadr/zsh/private.zsh`, and to `~/.zshrc`, `~/.zprofile` and `~/.zshenv` by you or by installers
- `~/.zsh.before`, `~/.zsh.after` and `~/.secrets`, which are still loaded from where they are
- Git settings added to `~/.gitconfig`, and `~/.gitconfig.user`
- Ruby and Go versions in `~/.tool-versions` (mise reads the other tools itself)

If something cannot be carried over, such as a token in a dotfile or a changed Vim plugin list, it prints the list and stops before changing anything. Aliases that came with YADR are not carried over; the inventory shows which ones you use.

Old links go to the backup directory. `~/.yadr` is not changed and nothing is uninstalled. Once the new setup works:

1. Revoke any GitHub token that was in `~/.yadr/zsh/private.zsh`.
2. If `echo $SHELL` is not `/bin/zsh`, run `chsh -s /bin/zsh` **before** uninstalling Homebrew's zsh.
3. Uninstall what the inventory lists as only needed by the old setup, and delete `~/.yadr`.

## Apps config file
| Apps | Config | Remarks |
|:----------:|:-----------|:-------------|
|Mail|`~/Library/Mail/V2`<br>`~/Library/Mail/V3`<br>`~/Library/Containers/com.apple.mail`|No save password|
|keychain Access|`~/Library/Keychains/*.keychain`<br>or iCloud|keychain password is login password|
|AddressBook|`~/Library/Application Support/AddressBook/*`<br>or iCloud|-|
|Cyberduck|`~/Library/Application Support/Cyberduck/*`|-|
|SourceTree|`~/Library/Application Support/SourceTree/*`|-|
|SSH|`~/.ssh/config`<br>`~/.ssh/[Key file]`|-|
|VMware Horizon View Client|`~/Library/Preferences/com.vmware.horizon.plist`|-|
|Xcode|`Preference > Fonts & Colors > Dusk`<br>`Preference > Accounts import *.developerprofile`|-|
|Slack|`~/Library/Containers/com.tinyspeck.slackmacgap/Data/Library/Application Support/Slack/storage/*`|-|

# License
mac-auto-setup is available under the MIT license. See the LICENSE file for more info.
