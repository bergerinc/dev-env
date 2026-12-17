#!/usr/bin/env bash
# dev-env bootstrap for macOS (Apple Silicon or Intel, physical or VM).
# Safe to re-run: installs what's missing, offers updates for what's too old.
#
#   ./bootstrap.sh              normal run (asks before updating anything)
#   ./bootstrap.sh --yes        accept all updates without asking
#   ./bootstrap.sh --check      report status only, change nothing
#   ./bootstrap.sh --skip-docker | --force-docker

DEVENV_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SKIP_DOCKER=false; FORCE_DOCKER=false
for arg in "$@"; do
  case $arg in
    --yes|-y)       ASSUME_YES=true ;;
    --check)        CHECK_ONLY=true ;;
    --skip-docker)  SKIP_DOCKER=true ;;
    --force-docker) FORCE_DOCKER=true ;;
    -h|--help)      sed -n '2,9p' "$0"; exit 0 ;;
  esac
done
. "$DEVENV_DIR/lib/common.sh"

if [[ "$(uname -s)" != "Darwin" ]]; then
  echo "This script is for macOS. On Windows run bootstrap.ps1."; exit 1
fi

# ---------------------------------------------------------------------------
# Minimum versions. If an installed tool is older, you'll be asked to update.
# Runtimes (Node, Java, Python) are pinned in mise/config.toml instead.
# ---------------------------------------------------------------------------
MIN_GIT=2.45
MIN_MISE=2026.1
MIN_GH=2.60
MIN_STARSHIP=1.20
MIN_JQ=1.7
DOTNET_CHANNEL=10.0

# --- Machine facts ----------------------------------------------------------
step "Checking this machine"
IS_ADMIN=false; id -Gn | grep -qw admin && IS_ADMIN=true
IS_VM=false;    [[ "$(sysctl -n kern.hv_vmm_present 2>/dev/null)" == 1 ]] && IS_VM=true
CAN_VIRT=false; [[ "$(sysctl -n kern.hv_support 2>/dev/null)" == 1 ]] && CAN_VIRT=true
info "macOS $(sw_vers -productVersion) on $(uname -m) | admin: $IS_ADMIN | VM: $IS_VM | virtualization: $CAN_VIRT"
$CHECK_ONLY && info "Check-only mode: nothing will be installed or changed."

# --- 1. Command-line tools (provides git) -----------------------------------
step "Xcode command-line tools"
if xcode-select -p >/dev/null 2>&1; then
  mark ok "Xcode CLT" "installed"
elif $CHECK_ONLY; then
  mark fail "Xcode CLT" "not installed"
else
  xcode-select --install >/dev/null 2>&1
  info "Click Install in the popup. Waiting for it to finish…"
  until xcode-select -p >/dev/null 2>&1; do sleep 10; done
  mark ok "Xcode CLT" "installed"
fi

# --- 2. Homebrew ------------------------------------------------------------
step "Homebrew"
for b in /opt/homebrew/bin/brew /usr/local/bin/brew; do [[ -x $b ]] && eval "$($b shellenv)" && break; done
if have brew; then
  mark ok "Homebrew" "$(ver_of brew --version)"
elif $CHECK_ONLY; then
  mark fail "Homebrew" "not installed"
elif $IS_ADMIN; then
  info "Installing Homebrew (it will ask for your Mac password)…"
  if has_tty && sudo -v </dev/tty && NONINTERACTIVE=1 /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"; then
    for b in /opt/homebrew/bin/brew /usr/local/bin/brew; do [[ -x $b ]] && eval "$($b shellenv)" && break; done
    mark ok "Homebrew" "installed"
  else
    mark fail "Homebrew" "install failed"
  fi
else
  mark skip "Homebrew" "needs an admin account; using per-user installers instead"
fi
BREW_OK=false; have brew && BREW_OK=true
brew_or() { $BREW_OK && echo "brew install $1" || echo "$2"; }
brew_up() { $BREW_OK && echo "brew upgrade $1 || brew install $1" || echo "$2"; }

# --- 3. CLI tools -----------------------------------------------------------
step "Command-line tools"
mkdir -p "$HOME/.local/bin"; export PATH="$HOME/.local/bin:$PATH"
ensure_cli "git"      git      $MIN_GIT      "$(brew_or git '')"      "$(brew_up git 'false')"
ensure_cli "mise"     mise     $MIN_MISE     "$(brew_or mise 'curl -fsSL https://mise.run | sh')" \
                                             "$(brew_up mise 'mise self-update -y')"
ensure_cli "gh"       gh       $MIN_GH       "$(brew_or gh '')"       "$(brew_up gh 'false')"
ensure_cli "starship" starship $MIN_STARSHIP "$(brew_or starship 'curl -fsSL https://starship.rs/install.sh | sh -s -- -y -b $HOME/.local/bin')" \
                                             "$(brew_up starship 'curl -fsSL https://starship.rs/install.sh | sh -s -- -y -b $HOME/.local/bin')"
ensure_cli "jq"       jq       $MIN_JQ       "$(brew_or jq '')"       "$(brew_up jq 'false')"

# --- 4. Apps ----------------------------------------------------------------
step "Apps"
# ensure_app <name> <cask> <.app name>
ensure_app() {
  if [[ -d "/Applications/$3.app" || -d "$HOME/Applications/$3.app" ]]; then
    mark ok "$1" "installed (updates itself)"
  elif $CHECK_ONLY; then mark fail "$1" "not installed"
  elif $BREW_OK; then
    if brew install --cask "$2"; then mark ok "$1" "installed"; else mark fail "$1" "install failed"; fi
  else mark skip "$1" "no Homebrew; install manually"
  fi
}
ensure_app "VS Code" visual-studio-code "Visual Studio Code"

if $SKIP_DOCKER; then
  mark skip "Docker Desktop" "--skip-docker"
elif ! $CAN_VIRT && ! $FORCE_DOCKER; then
  mark skip "Docker Desktop" "no nested virtualization on this machine; use a shared/cloud SQL Server"
else
  ensure_app "Docker Desktop" docker-desktop "Docker"
fi

if ls "$HOME/Library/Fonts" /Library/Fonts 2>/dev/null | grep -qi 'JetBrainsMonoNerd'; then
  mark ok "Nerd font" "installed"
elif $BREW_OK && ! $CHECK_ONLY; then
  brew install --cask font-jetbrains-mono-nerd-font >/dev/null && mark ok "Nerd font" "installed" || mark warn "Nerd font" "install failed (prompt icons only)"
else
  mark skip "Nerd font" "optional; only affects prompt icons"
fi

# --- 5. .NET SDK (user-level, no admin needed) ------------------------------
step ".NET SDK $DOTNET_CHANNEL"
export DOTNET_ROOT="$HOME/.dotnet"; export PATH="$DOTNET_ROOT:$PATH"
dotnet_latest() { dotnet --list-sdks 2>/dev/null | grep -oE "^${DOTNET_CHANNEL%%.*}\.[0-9.]+" | sort -V | tail -1; }
install_dotnet() {
  curl -fsSL https://dot.net/v1/dotnet-install.sh -o /tmp/dotnet-install.sh &&
  bash /tmp/dotnet-install.sh --channel "$DOTNET_CHANNEL" --install-dir "$DOTNET_ROOT" >/dev/null
}
current=$(dotnet_latest)
if [[ -n $current ]]; then
  if $CHECK_ONLY; then mark ok ".NET SDK" "$current"
  else
    before=$current; install_dotnet; after=$(dotnet_latest)   # pulls the newest 10.x patch if there is one
    if [[ $after != "$before" ]]; then mark ok ".NET SDK" "patched $before → $after"; else mark ok ".NET SDK" "$after"; fi
  fi
elif $CHECK_ONLY; then mark fail ".NET SDK" "$DOTNET_CHANNEL not installed"
else
  if install_dotnet; then mark ok ".NET SDK" "installed $(dotnet_latest)"; else mark fail ".NET SDK" "install failed"; fi
fi

# --- 5b. Projects folder (where your code repos live) ----------------------
step "Projects folder"
REPOS_DIR="${DEVENV_REPOS:-}"
if [[ -z $REPOS_DIR ]]; then
  REPOS_DIR=$(grep -h 'export DEVENV_REPOS=' "$HOME/.zshrc" 2>/dev/null | head -1 | sed 's/.*="\(.*\)"/\1/')
fi
if [[ -z $REPOS_DIR ]]; then
  default_repos=$(dirname "$DEVENV_DIR")
  answer=$($CHECK_ONLY || ask_text "Where do your code projects live? [$default_repos]")
  REPOS_DIR="${answer:-$default_repos}"
fi
REPOS_DIR="${REPOS_DIR/#\~/$HOME}"
$CHECK_ONLY || mkdir -p "$REPOS_DIR"
if is_cloud_synced "$REPOS_DIR"; then
  mark warn "projects folder" "$REPOS_DIR is cloud-synced; git repos there can lock or corrupt"
else
  mark ok "projects folder" "$REPOS_DIR"
fi
is_cloud_synced "$DEVENV_DIR" && mark warn "dev-env location" "$DEVENV_DIR is cloud-synced; consider moving it"

# --- 6. Shells (zsh + bash) -------------------------------------------------
step "Shell config"
if $CHECK_ONLY; then
  grep -q '>>> dev-env >>>' "$HOME/.zshrc" 2>/dev/null && mark ok "zsh config" "wired" || mark fail "zsh config" "not wired"
else
  write_rc_block "$HOME/.zshrc" "$DEVENV_DIR" "$REPOS_DIR";  mark ok "zsh config" "~/.zshrc"
  write_rc_block "$HOME/.bashrc" "$DEVENV_DIR" "$REPOS_DIR"; mark ok "bash config" "~/.bashrc"
  grep -q '.bashrc' "$HOME/.bash_profile" 2>/dev/null || echo '[ -f ~/.bashrc ] && . ~/.bashrc' >> "$HOME/.bash_profile"
fi

# --- 7. Runtimes via mise (Node, Java, Python, uv, global npm CLIs) ---------
step "Runtimes (mise/config.toml)"
export MISE_GLOBAL_CONFIG_FILE="$DEVENV_DIR/mise/config.toml"
export PATH="$HOME/.local/share/mise/shims:$PATH"
if have mise; then
  mise trust "$MISE_GLOBAL_CONFIG_FILE" >/dev/null 2>&1
  if $CHECK_ONLY; then
    missing=$(mise ls --missing 2>/dev/null)
    [[ -z $missing ]] && mark ok "runtimes" "all installed" || mark fail "runtimes" "missing: $(echo "$missing" | awk '{print $1}' | xargs)"
  else
    if mise install; then
      for t in node java python; do mark ok "$t" "$(mise current "$t" 2>/dev/null)"; done
    else
      mark fail "runtimes" "mise install failed (see output above)"
    fi
    outdated=$(mise outdated 2>/dev/null | tail -n +2)
    if [[ -n $outdated ]]; then
      echo "$outdated" | sed 's/^/      /'
      ask "Newer patch versions are available for the runtimes above. Upgrade?"; rc=$?
      case $rc in
        0) mise upgrade && mark ok "runtime patches" "upgraded" ;;
        *) mark warn "runtime patches" "available; run: mise upgrade" ;;
      esac
    fi
  fi
  # Another Node on the machine (nodejs.org installer, nvm…) is fine, but flag it
  sysnode=$(PATH=$(echo "$PATH" | tr ':' '\n' | grep -v mise | paste -sd: -) command -v node 2>/dev/null)
  [[ -n $sysnode ]] && info "Note: another Node exists at $sysnode ($(ver_of "$sysnode" --version)). mise's Node takes priority in dev-env shells."
else
  mark fail "runtimes" "mise missing, skipped"
fi

# --- 8. Git -----------------------------------------------------------------
step "Git config"
if ! $CHECK_ONLY; then
  inc="$DEVENV_DIR/git/gitconfig"
  git config --global --get-all include.path 2>/dev/null | grep -qF "$inc" || git config --global --add include.path "$inc"
  [[ -z $(git config --global user.name) && -n ${DEVENV_GIT_NAME:-} ]]  && git config --global user.name  "$DEVENV_GIT_NAME"
  [[ -z $(git config --global user.email) && -n ${DEVENV_GIT_EMAIL:-} ]] && git config --global user.email "$DEVENV_GIT_EMAIL"
  [[ -z $(git config --global user.name) ]]  && { n=$(ask_text "Git name for commits");  [[ -n $n ]] && git config --global user.name "$n"; }
  [[ -z $(git config --global user.email) ]] && { e=$(ask_text "Git email for commits"); [[ -n $e ]] && git config --global user.email "$e"; }
fi
if [[ -n $(git config --global user.email) ]]; then
  mark ok "git identity" "$(git config --global user.name) <$(git config --global user.email)>"
else
  mark warn "git identity" "not set; run: git config --global user.email you@example.com"
fi

# --- 8b. GitHub sign-in (per person, so it's always asked, never stored in the repo)
step "GitHub sign-in"
if have gh; then
  if ! gh auth status >/dev/null 2>&1 && ! $CHECK_ONLY; then
    ask "Sign in to GitHub now? (opens your browser)"
    if [[ $? == 0 ]]; then gh auth login --hostname github.com --git-protocol https --web </dev/tty; gh auth setup-git >/dev/null 2>&1; fi
  fi
  if gh auth status >/dev/null 2>&1; then mark ok "GitHub" "signed in as $(gh api user --jq .login 2>/dev/null)"
  else mark warn "GitHub" "not signed in; run: gh auth login"; fi
else
  mark skip "GitHub" "gh missing"
fi

# --- 9. Claude Code ---------------------------------------------------------
step "Claude Code"
ensure_cli "Claude Code" claude - "curl -fsSL https://claude.ai/install.sh | bash" "claude update"
if ! $CHECK_ONLY; then
  mkdir -p "$HOME/.claude"
  ln -sf "$DEVENV_DIR/claude/CLAUDE.md" "$HOME/.claude/CLAUDE.md"
  mark ok "global CLAUDE.md" "linked"
fi

# --- 10. VS Code extensions -------------------------------------------------
step "VS Code extensions"
CODE_BIN=$(command -v code || echo "/Applications/Visual Studio Code.app/Contents/Resources/app/bin/code")
if [[ -x $CODE_BIN ]]; then
  have_ext=$("$CODE_BIN" --list-extensions 2>/dev/null | tr 'A-Z' 'a-z')
  missing=0
  while IFS= read -r ext; do
    ext=$(echo "$ext" | tr 'A-Z' 'a-z' | xargs); [[ -z $ext || $ext == \#* ]] && continue
    echo "$have_ext" | grep -qx "$ext" && continue
    missing=$((missing+1))
    $CHECK_ONLY || "$CODE_BIN" --install-extension "$ext" >/dev/null 2>&1
  done < "$DEVENV_DIR/vscode/extensions.txt"
  if $CHECK_ONLY && (( missing > 0 )); then mark warn "VS Code extensions" "$missing missing"
  else mark ok "VS Code extensions" "all installed"; fi
else
  mark skip "VS Code extensions" "VS Code not found"
fi

summary
