<#
dev-env bootstrap for Windows (physical PC, Hyper-V/VMware VM, Azure Virtual Desktop).
Safe to re-run: installs what's missing, offers updates for what's too old.
Runs in Windows PowerShell 5.1 or PowerShell 7.

  powershell -ExecutionPolicy Bypass -File .\bootstrap.ps1             normal run
  powershell -ExecutionPolicy Bypass -File .\bootstrap.ps1 -Yes        accept all updates
  powershell -ExecutionPolicy Bypass -File .\bootstrap.ps1 -Check      report only, change nothing
  ... -SkipDocker | -ForceDocker
#>
param(
    [switch]$Yes,
    [switch]$Check,
    [switch]$SkipDocker,
    [switch]$ForceDocker
)
# Native tools write to stderr normally; don't treat that as fatal.
$ErrorActionPreference = 'Continue'
$DevEnvDir = $PSScriptRoot
try { [Console]::OutputEncoding = [Text.Encoding]::UTF8 } catch {}

# ---------------------------------------------------------------------------
# Tools. min = minimum version; older installs prompt for an update.
# cmd = command used to read the version ('' = check with winget instead).
# Runtimes (Node, Java, Python) are pinned in mise\config.toml instead.
# ---------------------------------------------------------------------------
$Tools = @(
    @{ Name = 'git';              Id = 'Git.Git';                             Cmd = 'git';      Min = '2.45'   }
    @{ Name = 'mise';             Id = 'jdx.mise';                            Cmd = 'mise';     Min = '2026.1' }
    @{ Name = 'gh';               Id = 'GitHub.cli';                          Cmd = 'gh';       Min = '2.60'   }
    @{ Name = 'starship';         Id = 'Starship.Starship';                   Cmd = 'starship'; Min = '1.20'   }
    @{ Name = 'jq';               Id = 'jqlang.jq';                           Cmd = 'jq';       Min = '1.7'    }
    @{ Name = 'PowerShell 7';     Id = 'Microsoft.PowerShell';                Cmd = 'pwsh';     Min = '7.4'    }
    @{ Name = 'Windows Terminal'; Id = 'Microsoft.WindowsTerminal';           Cmd = '';         Min = ''       }
    @{ Name = 'VS Code';          Id = 'Microsoft.VisualStudioCode';          Cmd = 'code';     Min = ''       }
    @{ Name = 'SSMS';             Id = 'Microsoft.SQLServerManagementStudio'; Cmd = '';         Min = ''       }
    @{ Name = 'Nerd font';        Id = 'DEVCOM.JetBrainsMonoNerdFont';        Cmd = '';         Min = ''       }
)
$DockerTool  = @{ Name = 'Docker Desktop'; Id = 'Docker.DockerDesktop'; Cmd = ''; Min = '' }
$DotnetMajor = '10'
$DotnetId    = 'Microsoft.DotNet.SDK.10'

# --- Helpers -----------------------------------------------------------------
$Results = New-Object System.Collections.ArrayList
function Step($m) { Write-Host "`n==> $m" -ForegroundColor Cyan }
function Info($m) { Write-Host "    $m" -ForegroundColor DarkGray }
$Symbols = @{ ok = @('+', 'Green'); warn = @('!', 'Yellow'); skip = @('-', 'DarkGray'); fail = @('x', 'Red') }
function Mark($status, $name, $note) {
    [void]$Results.Add([pscustomobject]@{ Status = $status; Name = $name; Note = $note })
    $sc = $Symbols[$status]
    Write-Host ("    {0} {1,-20} {2}" -f $sc[0], $name, $note) -ForegroundColor $sc[1]
}
# Run a native tool without letting its stderr warnings become PowerShell errors
function Quiet([scriptblock]$sb) { & { $ErrorActionPreference = 'SilentlyContinue'; & $sb 2>&1 | Out-Null } }
function Have($c) { [bool](Get-Command $c -ErrorAction SilentlyContinue) }
function Refresh-Path {
    $env:Path = [Environment]::GetEnvironmentVariable('Path', 'Machine') + ';' +
                [Environment]::GetEnvironmentVariable('Path', 'User')
    $shims = Join-Path $env:LOCALAPPDATA 'mise\shims'
    if ($env:Path -notlike "*$shims*") { $env:Path = "$shims;$env:Path" }
}
function Add-UserPath($dir) {
    $p = [Environment]::GetEnvironmentVariable('Path', 'User')
    if (-not (($p -split ';') -contains $dir)) {
        [Environment]::SetEnvironmentVariable('Path', ($p.TrimEnd(';') + ";$dir"), 'User')
    }
}
function Get-Ver($cmd) {
    $out = (& $cmd --version 2>$null | Out-String)
    if ($out -match '(\d+(\.\d+)+)') { return $Matches[1] } return ''
}
function Test-Older($have, $min) {
    if (-not $have -or -not $min) { return $false }
    try { return ([version]($have -replace '^(\d+(\.\d+){0,3}).*', '$1')) -lt [version]$min } catch { return $false }
}
function Is-Interactive { [Environment]::UserInteractive -and -not [Console]::IsInputRedirected }
# Returns 'yes', 'no', or 'unattended'
function Ask($q, $default = 'Y') {
    if ($Yes) { return 'yes' }
    if (-not (Is-Interactive)) { return 'unattended' }
    $hint = if ($default -eq 'Y') { '[Y/n]' } else { '[y/N]' }
    $r = Read-Host "    $q $hint"
    if (-not $r) { $r = $default }
    if ($r -match '^[Yy]') { 'yes' } else { 'no' }
}
function Winget-Installed($id) {
    winget list --id $id -e --accept-source-agreements 2>$null | Out-Null
    return ($LASTEXITCODE -eq 0)
}
function Winget-Install($id) {
    $wargs = @('install', '--id', $id, '-e', '--silent', '--accept-package-agreements',
               '--accept-source-agreements', '--disable-interactivity')
    if (-not $IsAdmin) { $wargs += @('--scope', 'user') }
    winget @wargs
    return ($LASTEXITCODE -eq 0)
}
function Winget-Upgrade($id) {
    winget upgrade --id $id -e --silent --accept-package-agreements --accept-source-agreements --disable-interactivity
    return ($LASTEXITCODE -eq 0)
}
function Ensure-Tool($t) {
    $installed = if ($t.Cmd) { Have $t.Cmd } else { Winget-Installed $t.Id }
    if ($installed) {
        $v = if ($t.Cmd) { Get-Ver $t.Cmd } else { '' }
        if (Test-Older $v $t.Min) {
            if ($Check) { Mark 'warn' $t.Name "$v installed, $($t.Min)+ required"; return }
            switch (Ask "$($t.Name) $v is installed but $($t.Min)+ is required. Update now?") {
                'yes' {
                    if (Winget-Upgrade $t.Id) { Refresh-Path; Mark 'ok' $t.Name "updated $v -> $(Get-Ver $t.Cmd)" }
                    else { Mark 'fail' $t.Name "update failed (still $v)" }
                }
                'no'         { Mark 'warn' $t.Name "$v kept (you declined; $($t.Min)+ required)" }
                'unattended' { Mark 'warn' $t.Name "$v kept (unattended run; $($t.Min)+ required)" }
            }
        } else {
            $note = if ($v) { $v } else { 'installed' }
            Mark 'ok' $t.Name $note
        }
    } else {
        if ($Check) { Mark 'fail' $t.Name 'not installed'; return }
        if (Winget-Install $t.Id) {
            Refresh-Path
            $note = if ($t.Cmd) { "installed $(Get-Ver $t.Cmd)" } else { 'installed' }
            Mark 'ok' $t.Name $note
        } else {
            $why = if ($IsAdmin) { 'install failed' } else { 'install failed (may need an admin account)' }
            Mark 'fail' $t.Name $why
        }
    }
}
function Write-Text($path, $text) {   # UTF-8 without BOM, LF endings (works in PS 5.1)
    [IO.File]::WriteAllText($path, ($text -replace "`r`n", "`n"), (New-Object Text.UTF8Encoding $false))
}
function Set-Block($path, $block, $startMark, $endMark) {
    $dir = Split-Path $path
    if ($dir -and -not (Test-Path $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
    $text = if (Test-Path $path) { [IO.File]::ReadAllText($path) } else { '' }
    $pattern = '(?s)\r?\n?' + [regex]::Escape($startMark) + '.*?' + [regex]::Escape($endMark) + '\r?\n?'
    $text = [regex]::Replace($text, $pattern, "`n")
    Write-Text $path ($text.TrimEnd() + "`n" + $block + "`n")
}

# --- Machine facts ------------------------------------------------------------
Step 'Checking this machine'
$IsAdmin = [bool]((whoami /groups) -match 'S-1-5-32-544')
$cs  = Get-CimInstance Win32_ComputerSystem
$cpu = Get-CimInstance Win32_Processor | Select-Object -First 1
$IsVM = $cs.Model -match 'Virtual Machine|VMware|VirtualBox|KVM|QEMU|Parallels'
$CanVirt = (-not $IsVM) -or [bool]$cpu.VirtualizationFirmwareEnabled
$os = (Get-CimInstance Win32_OperatingSystem).Caption
Info "$os | admin: $IsAdmin | VM: $IsVM | nested virtualization: $CanVirt | PowerShell $($PSVersionTable.PSVersion)"
if ($Check) { Info 'Check-only mode: nothing will be installed or changed.' }

function Ensure-Winget {
    if (Get-Command winget -ErrorAction SilentlyContinue) { return $true }
    Write-Host '==> winget not found; installing it (Windows Sandbox, AVD and Server images often lack it)' -ForegroundColor Cyan
    try {
        $ProgressPreference = 'SilentlyContinue'
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        Install-PackageProvider -Name NuGet -Force -Scope CurrentUser | Out-Null
        Install-Module -Name Microsoft.WinGet.Client -Force -Repository PSGallery -Scope CurrentUser -AllowClobber | Out-Null
        Import-Module Microsoft.WinGet.Client
        Repair-WinGetPackageManager -Force -Latest | Out-Null
    } catch {
        Write-Host "    winget install failed: $($_.Exception.Message)" -ForegroundColor Red
    }
    $apps = Join-Path $env:LOCALAPPDATA 'Microsoft\WindowsApps'
    if ($env:Path -notlike "*$apps*") { $env:Path = "$env:Path;$apps" }
    return [bool](Get-Command winget -ErrorAction SilentlyContinue)
}
if ($Check -and -not (Have 'winget')) { Mark 'fail' 'winget' 'not installed' }
elseif (Ensure-Winget) { Mark 'ok' 'winget' (Get-Ver 'winget') }
else {
    Mark 'fail' 'winget' 'could not install. Install "App Installer" from the Microsoft Store, then re-run.'
    exit 1
}
Refresh-Path

# --- 1. Tools and apps --------------------------------------------------------
Step 'Tools and apps (winget)'
foreach ($t in $Tools) { Ensure-Tool $t }

if ($SkipDocker) { Mark 'skip' 'Docker Desktop' '-SkipDocker' }
elseif (-not $CanVirt -and -not $ForceDocker) {
    Mark 'skip' 'Docker Desktop' 'no nested virtualization here; use a shared/cloud SQL Server'
} else { Ensure-Tool $DockerTool }

# --- 2. .NET SDK --------------------------------------------------------------
Step ".NET SDK $DotnetMajor"
function Dotnet-Latest {
    if (-not (Have 'dotnet')) { return '' }
    $v = dotnet --list-sdks 2>$null | ForEach-Object { ($_ -split ' ')[0] } |
         Where-Object { $_ -like "$DotnetMajor.*" } | Sort-Object { [version]($_ -replace '-.*', '') } | Select-Object -Last 1
    if ($v) { $v } else { '' }
}
$cur = Dotnet-Latest
if ($cur) {
    if (-not $Check) { Winget-Upgrade $DotnetId | Out-Null; Refresh-Path }   # quietly takes the newest 10.x patch
    Mark 'ok' '.NET SDK' (Dotnet-Latest)
} elseif ($Check) { Mark 'fail' '.NET SDK' "$DotnetMajor not installed" }
elseif (Winget-Install $DotnetId) { Refresh-Path; Mark 'ok' '.NET SDK' "installed $(Dotnet-Latest)" }
else { Mark 'fail' '.NET SDK' 'install failed' }

# --- 2b. Projects folder (where your code repos live) --------------------------
Step 'Projects folder'
function Test-CloudSynced($p) {
    $roots = @($env:OneDrive, $env:OneDriveCommercial, $env:OneDriveConsumer) | Where-Object { $_ }
    return [bool](($roots | Where-Object { $p -like "$_*" }) -or $p -match 'OneDrive|Dropbox|Google Drive')
}
$ReposDir = $env:DEVENV_REPOS
if (-not $ReposDir) { $ReposDir = [Environment]::GetEnvironmentVariable('DEVENV_REPOS', 'User') }
if (-not $ReposDir) {
    $defaultRepos = Split-Path $DevEnvDir
    $answer = if ($Check -or $Yes -or -not (Is-Interactive)) { '' } else { Read-Host "    Where do your code projects live? [$defaultRepos]" }
    $ReposDir = if ($answer) { $answer -replace '^~', $HOME } else { $defaultRepos }
}
if (-not $Check) { New-Item -ItemType Directory -Force -Path $ReposDir | Out-Null }
if (Test-CloudSynced $ReposDir) { Mark 'warn' 'projects folder' "$ReposDir is cloud-synced; git repos there can lock or corrupt" }
else { Mark 'ok' 'projects folder' $ReposDir }
if (Test-CloudSynced $DevEnvDir) { Mark 'warn' 'dev-env location' "$DevEnvDir is cloud-synced; consider moving it" }

# --- 3. Environment variables -------------------------------------------------
Step 'Environment variables'
$miseCfg = Join-Path $DevEnvDir 'mise\config.toml'
$starCfg = Join-Path $DevEnvDir 'starship\starship.toml'
if (-not $Check) {
    [Environment]::SetEnvironmentVariable('DEVENV_DIR', $DevEnvDir, 'User')
    [Environment]::SetEnvironmentVariable('DEVENV_REPOS', $ReposDir, 'User')
    [Environment]::SetEnvironmentVariable('MISE_GLOBAL_CONFIG_FILE', $miseCfg, 'User')
    [Environment]::SetEnvironmentVariable('STARSHIP_CONFIG', $starCfg, 'User')
    Add-UserPath (Join-Path $env:LOCALAPPDATA 'mise\shims')
}
$env:DEVENV_DIR = $DevEnvDir; $env:DEVENV_REPOS = $ReposDir; $env:MISE_GLOBAL_CONFIG_FILE = $miseCfg; $env:STARSHIP_CONFIG = $starCfg
Refresh-Path
Mark 'ok' 'env variables' 'DEVENV_DIR, DEVENV_REPOS, MISE_GLOBAL_CONFIG_FILE, STARSHIP_CONFIG'

# --- 4. Shells: PowerShell 7, Windows PowerShell 5.1, Git Bash ----------------
Step 'Shell config'
$docs = [Environment]::GetFolderPath('MyDocuments')
$psBlock = @"
# >>> dev-env >>>
`$env:DEVENV_DIR = '$DevEnvDir'
`$__devenv = Join-Path `$env:DEVENV_DIR 'shell\devenv.ps1'
if (Test-Path `$__devenv) { . `$__devenv }
else { Write-Host "dev-env not found at `$env:DEVENV_DIR. Run bootstrap.ps1 from wherever dev-env lives now." -ForegroundColor Yellow }
# <<< dev-env <<<
"@
# C:\Users\me\source -> /c/Users/me/source  (Git Bash path style)
$bashDir = '/' + $DevEnvDir.Substring(0, 1).ToLower() + ($DevEnvDir.Substring(2) -replace '\\', '/')
$bashBlock = @"
# >>> dev-env >>>
export DEVENV_DIR="$bashDir"
[ -f "`$DEVENV_DIR/shell/devenv.sh" ] && . "`$DEVENV_DIR/shell/devenv.sh"
# <<< dev-env <<<
"@
if ($Check) {
    $p7 = Join-Path $docs 'PowerShell\Microsoft.PowerShell_profile.ps1'
    if ((Test-Path $p7) -and (Select-String -Path $p7 -Pattern '>>> dev-env >>>' -SimpleMatch -Quiet)) { Mark 'ok' 'shell config' 'wired' }
    else { Mark 'fail' 'shell config' 'not wired' }
} else {
    Set-Block (Join-Path $docs 'PowerShell\Microsoft.PowerShell_profile.ps1') $psBlock '# >>> dev-env >>>' '# <<< dev-env <<<'
    Set-Block (Join-Path $docs 'WindowsPowerShell\Microsoft.PowerShell_profile.ps1') $psBlock '# >>> dev-env >>>' '# <<< dev-env <<<'
    Mark 'ok' 'PowerShell profiles' 'PowerShell 7 and 5.1'
    Set-Block (Join-Path $HOME '.bashrc') $bashBlock '# >>> dev-env >>>' '# <<< dev-env <<<'
    $bp = Join-Path $HOME '.bash_profile'
    if (-not (Test-Path $bp) -or -not (Select-String -Path $bp -Pattern '.bashrc' -SimpleMatch -Quiet)) {
        $existing = if (Test-Path $bp) { [IO.File]::ReadAllText($bp).TrimEnd() + "`n" } else { '' }
        Write-Text $bp ($existing + '[ -f ~/.bashrc ] && . ~/.bashrc' + "`n")
    }
    Mark 'ok' 'Git Bash config' '~/.bashrc'
}

# --- 5. Runtimes via mise -----------------------------------------------------
Step 'Runtimes (mise\config.toml)'
if (Have 'mise') {
    mise trust $miseCfg 2>$null | Out-Null
    if ($Check) {
        $missing = mise ls --missing 2>$null
        if (-not $missing) { Mark 'ok' 'runtimes' 'all installed' } else { Mark 'fail' 'runtimes' 'some missing; run bootstrap' }
    } else {
        mise install
        if ($LASTEXITCODE -eq 0) {
            foreach ($t in 'node', 'java', 'python') { Mark 'ok' $t (mise current $t 2>$null) }
        } else { Mark 'fail' 'runtimes' 'mise install failed (see output above)' }
        $outdated = mise outdated 2>$null | Select-Object -Skip 1
        if ($outdated) {
            $outdated | ForEach-Object { Write-Host "      $_" }
            switch (Ask 'Newer patch versions are available for the runtimes above. Upgrade?') {
                'yes'   { mise upgrade; Mark 'ok' 'runtime patches' 'upgraded' }
                default { Mark 'warn' 'runtime patches' 'available; run: mise upgrade' }
            }
        }
        # Flag any other Node on the machine (nodejs.org installer, nvm-windows...)
        $other = Get-Command node -All -ErrorAction SilentlyContinue | Where-Object { $_.Source -notlike '*mise*' } | Select-Object -First 1
        if ($other) { Info "Note: another Node exists at $($other.Source). mise's Node takes priority in dev-env shells." }
    }
} else { Mark 'fail' 'runtimes' 'mise missing, skipped' }

# --- 6. Git -------------------------------------------------------------------
Step 'Git config'
if (Have 'git') {
    if (-not $Check) {
        $inc = (Join-Path $DevEnvDir 'git\gitconfig') -replace '\\', '/'
        if (-not (@(git config --global --get-all include.path 2>$null) -contains $inc)) { git config --global --add include.path $inc }
        if (-not (git config --global user.name 2>$null) -and $env:DEVENV_GIT_NAME)   { git config --global user.name  $env:DEVENV_GIT_NAME }
        if (-not (git config --global user.email 2>$null) -and $env:DEVENV_GIT_EMAIL) { git config --global user.email $env:DEVENV_GIT_EMAIL }
        if (-not (git config --global user.name 2>$null) -and (Ask 'Set your git name and email now?') -eq 'yes') {
            git config --global user.name  (Read-Host '    Git name for commits')
            git config --global user.email (Read-Host '    Git email for commits')
        }
    }
    $em = git config --global user.email 2>$null
    if ($em) { Mark 'ok' 'git identity' "$(git config --global user.name) <$em>" }
    else { Mark 'warn' 'git identity' 'not set; run: git config --global user.email you@example.com' }
} else { Mark 'fail' 'git config' 'git missing' }

# --- 6b. GitHub sign-in (per person, so it's always asked, never stored in the repo)
Step 'GitHub sign-in'
if (Have 'gh') {
    gh auth status 2>$null | Out-Null
    if ($LASTEXITCODE -ne 0 -and -not $Check) {
        if ((Ask 'Sign in to GitHub now? (opens your browser)') -eq 'yes') {
            gh auth login --hostname github.com --git-protocol https --web
            gh auth setup-git 2>$null | Out-Null
        }
        gh auth status 2>$null | Out-Null
    }
    if ($LASTEXITCODE -eq 0) { Mark 'ok' 'GitHub' "signed in as $(gh api user --jq .login 2>$null)" }
    else { Mark 'warn' 'GitHub' 'not signed in; run: gh auth login' }
} else { Mark 'skip' 'GitHub' 'gh missing' }

# --- 7. Claude Code -----------------------------------------------------------
Step 'Claude Code'
if (Have 'claude') { Mark 'ok' 'Claude Code' (Get-Ver 'claude') }
elseif ($Check) { Mark 'fail' 'Claude Code' 'not installed' }
else {
    # Separate process: the installer changes session settings that would otherwise halt this script
    powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "irm https://claude.ai/install.ps1 | iex"
    $ErrorActionPreference = 'Continue'
    Add-UserPath (Join-Path $HOME '.local\bin'); Refresh-Path
    $env:Path = (Join-Path $HOME '.local\bin') + ";$env:Path"
    if (Have 'claude') { Mark 'ok' 'Claude Code' "installed $(Get-Ver 'claude')" } else { Mark 'fail' 'Claude Code' 'install failed' }
}
if (-not $Check) {
    $cd = Join-Path $HOME '.claude'; New-Item -ItemType Directory -Force -Path $cd | Out-Null
    Copy-Item (Join-Path $DevEnvDir 'claude\CLAUDE.md') (Join-Path $cd 'CLAUDE.md') -Force
    Mark 'ok' 'global CLAUDE.md' 'copied (re-run after editing)'
}

# --- 8. VS Code extensions ----------------------------------------------------
Step 'VS Code extensions'
if (Have 'code') {
    $haveExt = @(& { $ErrorActionPreference = 'SilentlyContinue'; code --list-extensions 2>$null } |
                 Where-Object { $_ -is [string] -and $_ -match '^[\w-]+\.[\w-]+$' } | ForEach-Object { $_.ToLower() })
    $want = Get-Content (Join-Path $DevEnvDir 'vscode\extensions.txt') |
            ForEach-Object { $_.Trim().ToLower() } | Where-Object { $_ -and -not $_.StartsWith('#') }
    $missing = @($want | Where-Object { $haveExt -notcontains $_ })
    if ($missing.Count -eq 0) { Mark 'ok' 'VS Code extensions' 'all installed' }
    elseif ($Check) { Mark 'warn' 'VS Code extensions' "$($missing.Count) missing" }
    else { foreach ($e in $missing) { Quiet { code --install-extension $e } }; Mark 'ok' 'VS Code extensions' "added $($missing.Count)" }
} else { Mark 'skip' 'VS Code extensions' 'VS Code not on PATH yet; re-run in a new terminal' }

# --- 9. Optional: Visual Studio for legacy .NET Framework ---------------------
Step 'Optional: Visual Studio (legacy .NET Framework)'
$vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
$vsVer = if (Test-Path $vswhere) { & $vswhere -latest -property catalog_productDisplayVersion 2>$null } else { '' }
if ($vsVer) { Mark 'ok' 'Visual Studio' "$vsVer (updates through Visual Studio Installer)" }
elseif ($Check) { Mark 'skip' 'Visual Studio' 'not installed (optional)' }
else {
    switch (Ask 'Install Visual Studio Community for legacy .NET Framework projects?' 'N') {
        'yes' {
            $vsId = @('Microsoft.VisualStudio.Community', 'Microsoft.VisualStudio.2022.Community') |
                    Where-Object { winget show --id $_ -e 2>$null | Out-Null; $LASTEXITCODE -eq 0 } | Select-Object -First 1
            if (-not $vsId) { Mark 'fail' 'Visual Studio' 'package not found in winget' }
            else {
                winget install --id $vsId -e --accept-package-agreements --accept-source-agreements `
                    --override '--add Microsoft.VisualStudio.Workload.NetWeb --add Microsoft.VisualStudio.Workload.ManagedDesktop --includeRecommended --passive --wait'
                if ($LASTEXITCODE -eq 0) { Mark 'ok' 'Visual Studio' 'installed (ASP.NET + .NET desktop workloads)' }
                else { Mark 'fail' 'Visual Studio' 'install failed' }
            }
        }
        default { Mark 'skip' 'Visual Studio' 'not requested' }
    }
}


# --- Summary ------------------------------------------------------------------
Write-Host "`n================ dev-env summary ================" -ForegroundColor Cyan
foreach ($r in $Results) {
    $sc = $Symbols[$r.Status]
    Write-Host ("  {0} {1,-22} {2}" -f $sc[0], $r.Name, $r.Note) -ForegroundColor $sc[1]
}
$f = @($Results | Where-Object Status -eq 'fail').Count
$w = @($Results | Where-Object Status -eq 'warn').Count
$o = @($Results | Where-Object Status -eq 'ok').Count
$s = @($Results | Where-Object Status -eq 'skip').Count
Write-Host "`n  $o ready, $w need attention, $s skipped, $f failed"
if ($f -eq 0 -and $w -eq 0) {
    Write-Host "`nEnvironment ready. Open a new terminal and start coding." -ForegroundColor Green
} else {
    Write-Host "`nFix the items above, then run the bootstrap again (it is safe to re-run)." -ForegroundColor Yellow
}
$dockerNew = @($Results | Where-Object { $_.Name -eq 'Docker Desktop' -and $_.Note -like 'installed*' }).Count -gt 0
if ($dockerNew) {
    Write-Host 'Docker Desktop was just installed: restart Windows before using it.' -ForegroundColor Yellow
}
