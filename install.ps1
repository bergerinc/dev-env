# dev-env one-line installer for Windows (works on a brand-new machine, VM or AVD):
#   irm https://raw.githubusercontent.com/<owner>/dev-env/main/install.ps1 | iex
#
# Asks which GitHub repo to clone. Skip the question with $env:DEVENV_REPO = 'owner/dev-env'.
# Asks where to put it (default ~\source\repos\dev-env). Skip with $env:DEVENV_DIR = 'D:\code\dev-env'.

$Repo = $env:DEVENV_REPO
$Dest = $env:DEVENV_DIR

if (-not $Repo) { $Repo = Read-Host 'GitHub account or repo to clone (e.g. jsmith or jsmith/dev-env)' }
if (-not $Repo) { Write-Host 'No repo given. Re-run, or set $env:DEVENV_REPO.' -ForegroundColor Yellow; return }
if ($Repo -notlike '*/*') { $Repo = "$Repo/dev-env" }

# Where should dev-env live?
$defaultDest = Join-Path $HOME ('source\repos\' + ($Repo -split '/')[-1])
if (-not $Dest) {
    $Dest = Read-Host "Install folder [$defaultDest]"
    if (-not $Dest) { $Dest = $defaultDest }
}
$Dest = $Dest -replace '^~', $HOME
$cloud = @($env:OneDrive, $env:OneDriveCommercial, $env:OneDriveConsumer) | Where-Object { $_ }
if (($cloud | Where-Object { $Dest -like "$_*" }) -or $Dest -match 'OneDrive|Dropbox|Google Drive') {
    Write-Host "WARNING: $Dest is inside a cloud-synced folder. Git repos there can lock or corrupt during sync." -ForegroundColor Yellow
    if ((Read-Host 'Use it anyway? [y/N]') -notmatch '^[Yy]') { Write-Host 'Re-run and choose a local folder.'; return }
}
Write-Host "==> dev-env: $Repo -> $Dest" -ForegroundColor Cyan

if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
    if (-not (Get-Command winget -ErrorAction SilentlyContinue)) {
        Write-Host 'winget not found. Install "App Installer" from the Microsoft Store, then run this again.' -ForegroundColor Red
        return
    }
    Write-Host '==> Installing git' -ForegroundColor Cyan
    winget install --id Git.Git -e --silent --accept-package-agreements --accept-source-agreements
    $env:Path = [Environment]::GetEnvironmentVariable('Path', 'Machine') + ';' + [Environment]::GetEnvironmentVariable('Path', 'User')
}

New-Item -ItemType Directory -Force -Path (Split-Path $Dest) | Out-Null
if (Test-Path (Join-Path $Dest '.git')) {
    Write-Host '==> Already cloned; pulling latest' -ForegroundColor Cyan
    git -C $Dest pull --ff-only
} else {
    # Private repo? Git Credential Manager will open a browser to sign in to GitHub.
    git clone "https://github.com/$Repo.git" $Dest
}
if ($LASTEXITCODE -ne 0) { Write-Host 'Clone failed.' -ForegroundColor Red; return }

powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $Dest 'bootstrap.ps1')
