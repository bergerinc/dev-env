# dev-env shell setup for zsh and bash: macOS, Linux, and Git Bash on Windows.
# Sourced from ~/.zshrc / ~/.bashrc (the bootstrap adds the lines). DEVENV_DIR is set there.

[ -n "$DEVENV_DIR" ] || return 0

case "$(uname -s)" in
  MINGW*|MSYS*|CYGWIN*) DEVENV_OS=windows ;;
  Darwin)               DEVENV_OS=mac ;;
  *)                    DEVENV_OS=linux ;;
esac
if [ -n "$ZSH_VERSION" ]; then DEVENV_SH=zsh; else DEVENV_SH=bash; fi

if [ "$DEVENV_OS" = windows ]; then
  # Windows: tools are native .exe files. MISE_GLOBAL_CONFIG_FILE and STARSHIP_CONFIG
  # are already set as Windows user environment variables by bootstrap.ps1.
  export PATH="$(cygpath -u "$LOCALAPPDATA")/mise/shims:$PATH"
else
  export MISE_GLOBAL_CONFIG_FILE="$DEVENV_DIR/mise/config.toml"
  export STARSHIP_CONFIG="$DEVENV_DIR/starship/starship.toml"
  export DOTNET_ROOT="$HOME/.dotnet"
  export PATH="$HOME/.local/share/mise/shims:$DOTNET_ROOT:$DOTNET_ROOT/tools:$HOME/.local/bin:$PATH"
  command -v mise >/dev/null 2>&1 && eval "$(mise activate $DEVENV_SH)"
fi
command -v starship >/dev/null 2>&1 && eval "$(starship init $DEVENV_SH)"

# ---- Shortcuts (same names in PowerShell) ----
alias gs='git status -sb'
alias dn='dotnet'
repos() { cd "${DEVENV_REPOS:-$HOME/source/repos}" || return; }

# Pull the latest dev-env from GitHub and re-apply it
devenv-update() {
  git -C "$DEVENV_DIR" pull --ff-only || return
  if [ "$DEVENV_OS" = windows ]; then
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$(cygpath -w "$DEVENV_DIR/bootstrap.ps1")" "$@"
  else
    "$DEVENV_DIR/bootstrap.sh" "$@"
  fi
}

# Status report only: what's installed, what's missing or out of date
devenv-check() { devenv-update --check; }

# Copy the standard project files into the current folder (never overwrites)
devenv-newproject() {
  for f in .gitattributes .editorconfig .gitignore CLAUDE.md; do
    [ -e "$f" ] || cp "$DEVENV_DIR/templates/project/$f" .
  done
  echo "Added: .gitattributes .editorconfig .gitignore CLAUDE.md"
  echo "SQL Server: cp \"$DEVENV_DIR/templates/project/\"{compose.sqlserver.yaml,.env.example} ."
}
