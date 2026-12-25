## Install

### Easiest: paste this into Terminal

Terminal is in Applications → Utilities.

```sh
curl -fsSL https://raw.githubusercontent.com/mykolavoronin/cram/main/scripts/install.sh | bash
```

It puts Cram in your Applications folder and opens it, with no security prompts. From then on Cram keeps itself up to date.

### Or download `Cram.dmg` below (`Cram-Intel.dmg` for an Intel Mac)

1. Open it and drag Cram to Applications.
2. Open Cram. macOS says it could not verify the app. Click **Done**.
3. Open **System Settings → Privacy & Security**, scroll down, and click **Open Anyway** next to "Cram was blocked".
4. Confirm with Touch ID or your password, then click **Open Anyway** once more.

You only do this once.

Because this build isn't signed by Apple, passwords and cookies saved in Cram aren't protected by a secret in your Keychain: another program running under your account could read them. Keep important passwords in a password manager such as Apple Passwords.

Cram is an early, independent open-source project built on [Cra](https://github.com/crabrowser/cra) by Victor Kildahl and its contributors (MIT license), and is not notarized by Apple; every line of it is in this repository.
