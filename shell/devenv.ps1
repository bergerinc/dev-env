# dev-env setup for PowerShell 7 and Windows PowerShell 5.1.
# Dot-sourced from your PowerShell profile (the bootstrap adds the lines). $env:DEVENV_DIR is set there.

if (-not $env:DEVENV_DIR) { return }

$env:MISE_GLOBAL_CONFIG_FILE = Join-Path $env:DEVENV_DIR 'mise\config.toml'
$env:STARSHIP_CONFIG         = Join-Path $env:DEVENV_DIR 'starship\starship.toml'
$__shims = Join-Path $env:LOCALAPPDATA 'mise\shims'
if ($env:Path -notlike "*$__shims*") { $env:Path = "$__shims;$env:Path" }

# Full mise activation in PowerShell 7; 5.1 uses the shims above (same tools, same versions)
if ($PSVersionTable.PSVersion.Major -ge 7 -and (Get-Command mise -ErrorAction SilentlyContinue)) {
    (& mise activate pwsh) | Out-String | Invoke-Expression
}
if (Get-Command starship -ErrorAction SilentlyContinue) {
    Invoke-Expression (& starship init powershell)
}

# ---- Shortcuts (same names in zsh/bash) ----
function gs { git status -sb }
Set-Alias dn dotnet
function repos {
    $r = if ($env:DEVENV_REPOS) { $env:DEVENV_REPOS } else { Join-Path $HOME 'source\repos' }
    Set-Location $r
}

# Pull the latest dev-env from GitHub and re-apply it
function devenv-update {
    git -C $env:DEVENV_DIR pull --ff-only
    if ($LASTEXITCODE -eq 0) {
        powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $env:DEVENV_DIR 'bootstrap.ps1') @args
    }
}

# Status report only: what's installed, what's missing or out of date
function devenv-check { devenv-update -Check }

# Copy the standard project files into the current folder (never overwrites)
function devenv-newproject {
    $src = Join-Path $env:DEVENV_DIR 'templates\project'
    foreach ($f in '.gitattributes', '.editorconfig', '.gitignore', 'CLAUDE.md') {
        if (-not (Test-Path $f)) { Copy-Item (Join-Path $src $f) . }
    }
    Write-Host 'Added: .gitattributes .editorconfig .gitignore CLAUDE.md'
    Write-Host "SQL Server: copy compose.sqlserver.yaml and .env.example from $src"
}
