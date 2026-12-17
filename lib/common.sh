# Shared helpers for bootstrap.sh (bash). Not meant to be run directly.

C_CYAN=$'\033[1;36m'; C_GREEN=$'\033[0;32m'; C_YELLOW=$'\033[0;33m'
C_RED=$'\033[0;31m'; C_DIM=$'\033[2m'; C_RESET=$'\033[0m'

RESULTS=()
ASSUME_YES=${ASSUME_YES:-false}
CHECK_ONLY=${CHECK_ONLY:-false}

step() { printf '\n%s==> %s%s\n' "$C_CYAN" "$1" "$C_RESET"; }
info() { printf '    %s%s%s\n' "$C_DIM" "$1" "$C_RESET"; }

# mark <ok|warn|skip|fail> <name> <note>
mark() {
  RESULTS+=("$1|$2|$3")
  case $1 in
    ok)   printf '    %s✓ %s%s %s\n' "$C_GREEN"  "$2" "$C_RESET" "$3" ;;
    warn) printf '    %s! %s%s %s\n' "$C_YELLOW" "$2" "$C_RESET" "$3" ;;
    skip) printf '    %s⊘ %s%s %s\n' "$C_DIM"    "$2" "$C_RESET" "$3" ;;
    fail) printf '    %s✗ %s%s %s\n' "$C_RED"    "$2" "$C_RESET" "$3" ;;
  esac
}

have() { command -v "$1" >/dev/null 2>&1; }

has_tty() { { : </dev/tty; } 2>/dev/null; }

# ask "question" [default Y|N]
# returns 0 = yes, 1 = no, 2 = nobody to ask (unattended)
ask() {
  local q=$1 def=${2:-Y} reply hint="[Y/n]"
  [[ $def == N ]] && hint="[y/N]"
  $ASSUME_YES && return 0
  has_tty || return 2
  read -r -p "    $q $hint " reply </dev/tty
  [[ -z $reply ]] && reply=$def
  [[ $reply =~ ^[Yy] ]]
}

ask_text() {  # ask_text "prompt" -> echoes answer, empty if unattended
  has_tty || return 0
  local reply; read -r -p "    $1: " reply </dev/tty; printf '%s' "$reply"
}

# First version number in a command's output
ver_of() { "$@" 2>/dev/null | grep -oE '[0-9]+(\.[0-9]+)+' | head -1; }

# version_lt A B  -> true if A < B
version_lt() {
  [[ -z $1 || -z $2 || $1 == "$2" ]] && return 1
  [[ $(printf '%s\n%s\n' "$1" "$2" | sort -V | head -1) == "$1" ]]
}

# ensure_cli <name> <command> <min-version|-> <install-cmd> <upgrade-cmd>
# Installs if missing; if present but older than min, asks to update.
ensure_cli() {
  local name=$1 cmd=$2 min=$3 install=$4 upgrade=$5 v rc
  [[ $min == - ]] && min=""
  if have "$cmd"; then
    v=$(ver_of "$cmd" --version)
    if [[ -n $min ]] && version_lt "$v" "$min"; then
      if $CHECK_ONLY; then mark warn "$name" "$v installed, $min+ required"; return; fi
      ask "$name $v is installed but $min+ is required. Update now?"; rc=$?
      case $rc in
        0) if eval "$upgrade"; then hash -r; mark ok "$name" "updated $v → $(ver_of "$cmd" --version)"
           else mark fail "$name" "update failed (still $v)"; fi ;;
        1) mark warn "$name" "$v kept (you declined; $min+ required)" ;;
        2) mark warn "$name" "$v kept (unattended run; $min+ required)" ;;
      esac
    else
      mark ok "$name" "$v"
    fi
  else
    if $CHECK_ONLY; then mark fail "$name" "not installed"; return; fi
    if [[ -z $install ]]; then mark skip "$name" "no installer available on this machine"; return; fi
    if eval "$install"; then hash -r; mark ok "$name" "installed $(ver_of "$cmd" --version)"
    else mark fail "$name" "install failed"; fi
  fi
}

# Replace (or add) the dev-env block in a shell rc file
write_rc_block() {
  local rc=$1 dir=$2 repos=$3
  touch "$rc"
  if grep -q '>>> dev-env >>>' "$rc"; then
    sed -i.bak '/# >>> dev-env >>>/,/# <<< dev-env <<</d' "$rc" && rm -f "$rc.bak"
  fi
  cat >> "$rc" <<EOF
# >>> dev-env >>>
export DEVENV_DIR="$dir"
export DEVENV_REPOS="$repos"
[ -f "\$DEVENV_DIR/shell/devenv.sh" ] && . "\$DEVENV_DIR/shell/devenv.sh"
# <<< dev-env <<<
EOF
}

is_cloud_synced() {
  case "$1" in
    *"/Library/CloudStorage/"*|*"/Library/Mobile Documents/"*|*OneDrive*|*Dropbox*|*"Google Drive"*) return 0 ;;
  esac
  return 1
}

summary() {
  local ok=0 warn=0 skip=0 fail=0 r s n note
  printf '\n%s================ dev-env summary ================%s\n' "$C_CYAN" "$C_RESET"
  for r in "${RESULTS[@]}"; do
    IFS='|' read -r s n note <<<"$r"
    case $s in
      ok)   ((ok++));   printf '  %s✓%s %-22s %s\n' "$C_GREEN"  "$C_RESET" "$n" "$note" ;;
      warn) ((warn++)); printf '  %s!%s %-22s %s\n' "$C_YELLOW" "$C_RESET" "$n" "$note" ;;
      skip) ((skip++)); printf '  %s⊘%s %-22s %s\n' "$C_DIM"    "$C_RESET" "$n" "$note" ;;
      fail) ((fail++)); printf '  %s✗%s %-22s %s\n' "$C_RED"    "$C_RESET" "$n" "$note" ;;
    esac
  done
  printf '\n  %d ready, %d need attention, %d skipped, %d failed\n' "$ok" "$warn" "$skip" "$fail"
  if (( fail == 0 && warn == 0 )); then
    printf '\n%sEnvironment ready. Open a new terminal and start coding.%s\n' "$C_GREEN" "$C_RESET"
  else
    printf '\n%sFix the items above, then run the bootstrap again (it is safe to re-run).%s\n' "$C_YELLOW" "$C_RESET"
  fi
}
