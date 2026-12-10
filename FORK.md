# OpenOats: solah fork

This is `burhvn/OpenOats`, a fork of [yazinsai/OpenOats](https://github.com/yazinsai/OpenOats). It replaces Granola as the meeting recorder. Each finished Meeting goes to Butler on solah, which:

1. **Files it into ILM** under `~/ILM/BRAIN/Meetings/<Solah|Teaching|Read Academy|Vision Reality|Community|Personal>/`, named `YYYY-MM-DD - <Party> - <Topic>.md`. The routing rules come from the `meeting-sync` skill. A note you've edited, moved, or already had from Granola is never overwritten.
2. **Posts a review card** in Discord: pick which action items go to the tracker, then **Draft follow-up** (saves a draft in Mail, never sends it), **Note in CRM** (adds a note to the matching Notion CRM account) or **Done**.

Both steps are switches in **Settings › General › solah**.

## Pieces

| Where | What |
|---|---|
| `OpenOats/Sources/OatsCore/Solah.swift` | Settings, the HTTP client, which Meetings are pending |
| `AppModel.syncSolah()` | Sends at launch, after each Meeting, and after Rename / Re-process (mirrors the Drive copy) |
| `SettingsView.swift` › `SolahSection` | Address, token, the two switches, Test |
| Butler `src/oats.js` | `POST /ea/api/oats/meeting`, `GET /ea/api/oats/ping` (header `x-oats-token` = Butler's `OATS_TOKEN`) |

## Setup on the Mac

1. Install Xcode 26, then run `git clone https://github.com/burhvn/OpenOats ~/Projects/oats && cd ~/Projects/oats && git checkout solah-integration`.
2. In Xcode › Settings › Accounts, sign in with your Apple ID (this gives you a free "Apple Development" certificate). Then run `./scripts/build_swift_app.sh`. It finds the certificate, signs the app and installs it to /Applications. With a stable signature, macOS keeps the microphone, system-audio and Keychain permissions between rebuilds; `SKIP_SIGN=1` works too, but expect the permission prompts again after each rebuild. This fork switches off automatic update checks (`SUEnableAutomaticChecks` in Info.plist). Upstream's updater would install the upstream app over this build, so don't use "Check for Updates"; rebuild from this repo instead.
3. Settings › AI › Notes: pick **Ollama** (the Mac's own, `http://localhost:11434`) and a model such as `qwen3.6:35b`.
4. Settings › General › solah: turn it on. The address is `https://solah.tailc6220f.ts.net/ea`. Paste the token from `OATS_TOKEN` in `~/Projects/executive-assistant/.env` on solah, then press **Test**.

## Keeping up with upstream

```sh
git fetch upstream && git checkout main && git merge upstream/main && git push
git checkout solah-integration && git rebase main && git push --force-with-lease
```

The fork's changes are kept to `Solah.swift` plus small hooks next to the Google Drive copy, so conflicts should be rare.
