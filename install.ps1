# Setup on Windows: tools from winget, links to the configs, Neovim plugins.
# Safe to run repeatedly: anything already in place is skipped.
#
#   .\install.ps1           everything
#   .\install.ps1 -Links    only the links (no winget or npm)
#
# The links are junctions, so neither admin rights nor developer mode are needed.

param([switch]$Links)

$ErrorActionPreference = 'Stop'
$Dotfiles = $PSScriptRoot
$Stamp = Get-Date -Format 'yyyyMMdd-HHmmss'

function Info($msg) { Write-Host "==> $msg" -ForegroundColor Blue }
function Warn($msg) { Write-Host "!!  $msg" -ForegroundColor Yellow }

# Links $Name (from the repo) as $Target. An existing directory is moved to a backup.
function Link($Name, $Target) {
    $src = Join-Path $Dotfiles $Name
    $item = Get-Item $Target -Force -ErrorAction SilentlyContinue
    if ($item -and $item.LinkType -and ($item.Target -eq $src)) {
        Info "$Target already points to the repo"
        return
    }
    New-Item -ItemType Directory -Force (Split-Path $Target) | Out-Null
    if ($item) {
        Rename-Item $Target "$Target.bak-$Stamp"
        Warn "old $Target moved to $Target.bak-$Stamp"
    }
    New-Item -ItemType Junction -Path $Target -Target $src | Out-Null
    Info "$Target -> $src"
}

function Test-Writable($Dir) {
    try {
        New-Item -ItemType Directory -Force $Dir | Out-Null
        $probe = Join-Path $Dir ".write-test-$Stamp"
        New-Item -ItemType File $probe | Out-Null
        Remove-Item $probe
        return $true
    } catch {
        return $false
    }
}

function Refresh-Path {
    $env:Path = [Environment]::GetEnvironmentVariable('Path', 'Machine') + ';' +
                [Environment]::GetEnvironmentVariable('Path', 'User')
}

function Install-Tools {
    $packages = @(
        'Git.Git'
        'wez.wezterm.nightly'
        'Microsoft.PowerShell'
        'Neovim.Neovim'
        'BurntSushi.ripgrep.MSVC'
        'sharkdp.fd'
        'OpenJS.NodeJS.LTS'
        'zig.zig'                 # C compiler for treesitter parsers
        'JohnnyMorganz.StyLua'
        'Rustlang.Rustup'
        'Microsoft.EdgeWebView2Runtime'   # Tauri; usually already present on Windows 11
        'Python.Python.3.12'      # devtop (Ctrl+a m) and stickers/cut.py
    )
    foreach ($id in $packages) {
        winget list --id $id --exact --accept-source-agreements *> $null
        if ($LASTEXITCODE -eq 0) {
            Info "$id is already installed"
        } else {
            Info "winget install $id"
            winget install --id $id --exact --silent --accept-package-agreements --accept-source-agreements
        }
    }

    # Rust on Windows (and Tauri) needs the MSVC linker from Visual Studio Build Tools
    $buildTools = 'Microsoft.VisualStudio.2022.BuildTools'
    winget list --id $buildTools --exact --accept-source-agreements *> $null
    if ($LASTEXITCODE -ne 0) {
        Info "winget install $buildTools (C++, several GB, takes a while)"
        winget install --id $buildTools --exact --silent --accept-package-agreements --accept-source-agreements `
            --override '--wait --passive --add Microsoft.VisualStudio.Workload.VCTools --includeRecommended'
    }
    Refresh-Path

    # devtop draws its UI with curses, which Python on Windows does not ship with
    py -3 -c 'import curses' *> $null
    if ($LASTEXITCODE -ne 0) {
        Info 'pip install windows-curses (devtop)'
        py -3 -m pip install --user --quiet windows-curses
    }

    # When the global npm prefix is not writable (e.g. Node installed for all users),
    # we install into ~\.local\bin instead of requiring admin rights; it is added to PATH below.
    # On Windows npm with --prefix puts binaries directly in the prefix, not in a bin subdirectory.
    $localBin = Join-Path $HOME '.local\bin'
    $npmArgs = @('-g')
    if (-not (Test-Writable (npm config get prefix))) {
        $npmArgs += @('--prefix', $localBin)
    }
    # ccusage: Claude Code usage on Claude's status line (Setup-Claude); installed globally, because the line refreshes often
    foreach ($pkg in @('tree-sitter-cli', '@fsouza/prettierd', 'ccusage')) {
        $bin = ($pkg -split '/')[-1] -replace '-cli$', ''
        if (-not (Get-Command $bin -ErrorAction SilentlyContinue) -and
            -not (Test-Path (Join-Path $localBin "$bin.cmd"))) {
            Info "npm install $npmArgs $pkg"
            npm install @npmArgs $pkg
        }
    }

    if (-not (Get-Command claude -ErrorAction SilentlyContinue) -and
        -not (Test-Path (Join-Path $localBin 'claude.exe'))) {
        Info 'Claude Code'
        Invoke-RestMethod https://claude.ai/install.ps1 | Invoke-Expression
    }

    # Claude Code (and possibly npm packages) lands in ~\.local\bin, which must be in the user PATH
    $userPath = [Environment]::GetEnvironmentVariable('Path', 'User')
    if (($userPath -split ';') -notcontains $localBin) {
        [Environment]::SetEnvironmentVariable('Path', "$userPath;$localBin", 'User')
        Info "$localBin added to the user PATH"
    }
    Refresh-Path
}

# Claude Code, added to ~/.claude/settings.json without touching the other settings (a second run duplicates nothing):
# - hooks: when Claude finishes or waits while you are elsewhere, WezTerm shows a notification
#   and a marker in the bar (wezterm/claude-notify.ps1, wezterm/attention.lua);
# - a ccusage status line: model, cost of the session / day / 5-hour window, time until it ends, context.
#   An existing statusLine of your own is not overwritten.
function Setup-Claude {
    $dir = Join-Path $HOME '.claude'
    $file = Join-Path $dir 'settings.json'
    New-Item -ItemType Directory -Force $dir | Out-Null
    $raw = if (Test-Path $file) { Get-Content $file -Raw } else { '' }
    try {
        $settings = if ($raw -and $raw.Trim()) { $raw | ConvertFrom-Json } else { [pscustomobject]@{} }
    } catch {
        Warn "$file is not valid JSON: Claude Code settings skipped"
        return
    }
    # powershell (5.1) ships with every Windows; -File with Bypass, because the default policy blocks scripts
    $script = Join-Path $HOME '.config\wezterm\claude-notify.ps1'
    $changed = $false
    if (-not $settings.PSObject.Properties['hooks']) {
        $settings | Add-Member -NotePropertyName hooks -NotePropertyValue ([pscustomobject]@{})
    }
    foreach ($event in @(@('Stop', 'done'), @('Notification', 'waiting'))) {
        $name, $status = $event
        $command = "powershell -NoProfile -ExecutionPolicy Bypass -File `"$script`" $status"
        $list = @()
        if ($settings.hooks.PSObject.Properties[$name]) { $list = @($settings.hooks.$name) }
        $exists = $list | Where-Object { $_.hooks | Where-Object { $_.command -eq $command } }
        if (-not $exists) {
            $list += [pscustomobject]@{ hooks = @([pscustomobject]@{ type = 'command'; command = $command; async = $true }) }
            $settings.hooks | Add-Member -Force -NotePropertyName $name -NotePropertyValue $list
            $changed = $true
        }
    }
    if (-not $settings.PSObject.Properties['statusLine']) {
        $settings | Add-Member -NotePropertyName statusLine -NotePropertyValue `
            ([pscustomobject]@{ type = 'command'; command = 'ccusage statusline'; padding = 0 })
        $changed = $true
    }
    if ($changed) {
        if (Test-Path $file) { Copy-Item $file "$file.bak-$Stamp" }
        # No BOM: Windows PowerShell 5.1 would add one with -Encoding UTF8
        [IO.File]::WriteAllText($file, ($settings | ConvertTo-Json -Depth 20))
        Info "Claude Code hooks and status line in $file"
    }
}

Link 'nvim' (Join-Path $env:LOCALAPPDATA 'nvim')
Link 'wezterm' (Join-Path $HOME '.config\wezterm')
Setup-Claude

if (-not $Links) {
    Install-Tools
    Info 'Neovim plugins pinned by lazy-lock.json'
    nvim --headless '+Lazy! restore' +qa
}

Info 'Done. Open WezTerm and run nvim, then :Doctor'
