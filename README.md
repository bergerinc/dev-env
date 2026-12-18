# dev-env

One repo that turns any Mac or Windows machine (physical, VM, or Azure Virtual Desktop) into a ready-to-code environment.

```
Mac  →  GitHub  →  clone  →  ./bootstrap.sh   →  ready
PC   →  GitHub  →  clone  →  bootstrap.ps1    →  ready
```

The bootstrap is **safe to re-run**. Every run:
- installs anything missing
- **asks before updating** anything that's installed but older than the required version
- skips what the machine can't support (e.g. Docker on a VM without nested virtualization) and says why
- ends with a checklist: `✓ ready`  `! needs attention`  `⊘ skipped`  `✗ failed`

---

## Set up a machine

### Fastest: paste one line (fresh or existing machine)

Nothing to edit: it asks for the GitHub user name.

**Mac** (Terminal):
```bash
printf 'GitHub user: '; read u; DEVENV_REPO="$u/dev-env" bash -c "$(curl -fsSL https://raw.githubusercontent.com/$u/dev-env/main/install.sh)"
```

**Windows** (PowerShell, not as admin):
```powershell
$u = Read-Host 'GitHub user'; $env:DEVENV_REPO = "$u/dev-env"; irm "https://raw.githubusercontent.com/$u/dev-env/main/install.ps1" | iex
```

It installs git if needed, **asks where to put the files** (default `~/source/repos/dev-env`), clones the repo there, and runs the bootstrap. The bootstrap then asks where your code projects live (default: the folder this repo is in).

The download needs the repo to be **public** (it contains no secrets by design). If your copy of the repo has a different name, run the `install` script directly and answer `user/repo` when asked.

> **Keep code out of OneDrive / iCloud / Dropbox.** Sync engines fight with git, `node_modules` and build output (locked files, "conflicted copy" duplicates, corrupted repos). GitHub is your backup. The scripts warn if you pick a synced folder.

### Manual: clone, then run

```bash
# Mac
printf 'GitHub user: '; read u; git clone "https://github.com/$u/dev-env" ~/source/repos/dev-env
~/source/repos/dev-env/bootstrap.sh
```
```powershell
# Windows
$u = Read-Host 'GitHub user'; git clone "https://github.com/$u/dev-env" $HOME\source\repos\dev-env
powershell -ExecutionPolicy Bypass -File $HOME\source\repos\dev-env\bootstrap.ps1
```

**Private repo?** Windows signs you in through the browser automatically. On a Mac, run `gh auth login` first or use a GitHub personal access token as the password.

### Bootstrap options
| Mac | Windows | What it does |
|---|---|---|
| `--check` | `-Check` | Report status only. Changes nothing. |
| `--yes` | `-Yes` | Accept all updates without asking |
| `--skip-docker` | `-SkipDocker` | Don't install Docker Desktop |
| `--force-docker` | `-ForceDocker` | Install Docker even if virtualization wasn't detected |

Every run asks for anything account-specific that isn't set yet: git name/email and GitHub sign-in (`gh auth login`). For hands-off runs, preset `DEVENV_REPO`, `DEVENV_DIR` (install folder), `DEVENV_REPOS` (projects folder), `DEVENV_GIT_NAME` and `DEVENV_GIT_EMAIL`.

---

## What gets installed

| | Mac | Windows | Min version / pin |
|---|---|---|---|
| git, gh, jq | Homebrew | winget | git 2.45, gh 2.60, jq 1.7 |
| mise (runtime manager) | Homebrew or per-user | winget | 2026.1 |
| **Node.js** | mise | mise | 26 LTS |
| Java (for Firebase emulators) | mise | mise | Temurin 21 |
| Python + uv | mise | mise | 3.14 |
| Firebase CLI, Angular CLI | mise (npm) | mise (npm) | latest |
| .NET SDK | Microsoft installer (per-user) | winget | 10.x, latest patch |
| VS Code + extensions | Homebrew | winget | updates itself |
| Docker Desktop | Homebrew | winget | if the machine supports it |
| Starship prompt + Nerd font | Homebrew | winget | starship 1.20 |
| PowerShell 7, Windows Terminal, SSMS | — | winget | pwsh 7.4 |
| Claude Code + global CLAUDE.md | installer | installer | updates itself |
| **Visual Studio** (legacy .NET Framework) | — | **asks first (default No)** | ASP.NET + desktop workloads |

### Shells
Every shell gets the same setup and shortcuts. Use whichever you like:
- **Mac:** zsh (default) and bash, in Terminal or any terminal app
- **Windows:** PowerShell 7, Windows PowerShell 5.1, and Git Bash, in Windows Terminal

---

## Day to day

| Shortcut (all shells) | What it does |
|---|---|
| `devenv-update` | Pull the latest dev-env from GitHub and re-apply it |
| `devenv-check` | Status report: what's missing or out of date |
| `devenv-newproject` | Add `.gitattributes`, `.editorconfig`, `.gitignore`, `CLAUDE.md` to the current folder |
| `repos` | Jump to your projects folder (`$DEVENV_REPOS`) |
| `gs` / `dn` | `git status -sb` / `dotnet` |

Other common commands:

| Task | Command |
|---|---|
| Start SQL Server for a project | copy `templates/project/compose.sqlserver.yaml` + `.env.example`, rename to `.env`, then `docker compose -f compose.sqlserver.yaml up -d` |
| Pin a Node version for one project | `mise use node@24` (in the project folder) |
| Pin the .NET SDK for one project | `dotnet new globaljson --sdk-version 10.0.100 --roll-forward latestFeature` |
| Local Firebase | `firebase emulators:start` |
| AI agent | `claude` |

---

## Testing from scratch

### Windows: Windows Sandbox (free, disposable, repeatable)
1. One-time, in an **admin** PowerShell, then restart:
   ```powershell
   Enable-WindowsOptionalFeature -Online -FeatureName Containers-DisposableClientVM -All
   ```
2. Double-click `tests/windows-sandbox.wsb`. A clean Windows desktop opens.
3. In the sandbox, open **Windows PowerShell** and paste the Windows one-liner from the top of this file.
4. Expected: winget gets installed first (the sandbox has none), Docker is ⊘ skipped (no nested virtualization), and everything else is ✓.
5. Close the sandbox and it's all gone. Repeat any time.

### Mac
Use a macOS VM (UTM or Tart, both free on Apple Silicon) or a fresh **new user account** on the Mac. A new account gets a clean home folder, but apps already in /Applications are shared, so a VM is the purer test.

---

## Changing the environment

Edit → commit → push → `devenv-update` on your other machines.

| To change… | Edit |
|---|---|
| A required minimum version | top of `bootstrap.sh` (`MIN_*`) and the `$Tools` list in `bootstrap.ps1` |
| An app or CLI tool | the same two places |
| Node / Java / Python versions | `mise/config.toml` |
| VS Code extensions | `vscode/extensions.txt` |
| Claude Code rules | `claude/CLAUDE.md` (Mac links it; Windows copies it on each run) |
| Prompt look | `starship/starship.toml` |
| Git settings | `git/gitconfig` |

## Layout
```
install.sh / install.ps1     one-line installers (clone + bootstrap)
bootstrap.sh / bootstrap.ps1 the setup itself
lib/common.sh                shared helpers for bootstrap.sh
shell/devenv.sh              zsh, bash, Git Bash setup
shell/devenv.ps1             PowerShell 7 and 5.1 setup
mise/config.toml             runtime versions
git/gitconfig                shared git settings
claude/CLAUDE.md             global Claude Code instructions
vscode/extensions.txt        VS Code extensions
starship/starship.toml       prompt
templates/project/           starter files for new projects
tests/windows-sandbox.wsb    disposable Windows for from-scratch testing
```

## Not in this repo (on purpose)
- **Secrets.** Use `.env` (gitignored) or `dotnet user-secrets`.
- **Your git name/email.** Stored in your own `~/.gitconfig`; asked once per machine.
