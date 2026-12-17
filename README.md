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

### Fastest: one line (fresh or existing machine)

**Mac** (Terminal):
```bash
curl -fsSL https://raw.githubusercontent.com/<owner>/dev-env/main/install.sh | bash
```

**Windows** (PowerShell, not as admin):
```powershell
irm https://raw.githubusercontent.com/<owner>/dev-env/main/install.ps1 | iex
```

The one-liner installs git if needed, **asks where to put dev-env** (default `~/source/repos/dev-env`), clones it there, and runs the bootstrap. The bootstrap then asks where your code projects live (default: the folder dev-env is in).

> **Keep code out of OneDrive / iCloud / Dropbox.** Sync engines fight with git, `node_modules` and build output (locked files, "conflicted copy" duplicates, corrupted repos). GitHub is your backup. The scripts warn if you pick a synced folder.
It asks which GitHub account/repo to clone, so anyone can use it with their own copy. The one-line download needs the repo to be **public** (it contains no secrets by design).

### Manual: clone, then run

```bash
# Mac
git clone https://github.com/<owner>/dev-env ~/source/repos/dev-env
~/source/repos/dev-env/bootstrap.sh
```
```powershell
# Windows
git clone https://github.com/<owner>/dev-env $HOME\source\repos\dev-env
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
```

## Not in this repo (on purpose)
- **Secrets.** Use `.env` (gitignored) or `dotnet user-secrets`.
- **Your git name/email.** Stored in your own `~/.gitconfig`; asked once per machine.
