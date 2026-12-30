# Setup on Windows: tools from winget, links to the configs, Neovim plugins.
# Safe to run repeatedly: anything already in place is skipped.
#
#   .\install.ps1           everything
#   .\install.ps1 -Links    only the links (no winget or npm)
#   .\install.ps1 -Trackers github,redmine
#                           where your tickets and PRs/MRs are (github, gitlab, redmine, jira, or none), for the
#                           /ticket skill: their tools are installed (gh, glab). Without it the script asks once and
#                           remembers the answer in ~\.config\dotfiles\install.conf.
#
# The links are junctions, so neither admin rights nor developer mode are needed.

param([switch]$Links, [string]$Trackers)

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

# The trackers you use: -Trackers, else install.conf, else a question (not in CI: there github)
function Choose-Trackers($Given) {
    $conf = Join-Path $HOME '.config\dotfiles\install.conf'
    $known = @('github', 'gitlab', 'redmine', 'jira')
    if (-not $Given -and (Test-Path $conf)) {
        $Given = ((Get-Content $conf) -match '^trackers=' | Select-Object -First 1) -replace '^trackers=', ''
    }
    if (-not $Given) {
        if (-not $env:CI -and -not [Console]::IsInputRedirected) {
            $Given = Read-Host "Where are your tickets and PRs/MRs, for /ticket? ($($known -join ', '), or none; e.g. redmine,gitlab) [github]"
        }
        if (-not $Given) { $Given = 'github' }
    }
    $list = @()
    foreach ($t in ($Given -split '[,\s]+' | Where-Object { $_ })) {
        if ($known -contains $t) { $list += $t }
        elseif ($t -ne 'none') { Warn "unknown tracker '$t' (known: $($known -join ' '))" }
    }
    New-Item -ItemType Directory -Force (Split-Path $conf) | Out-Null
    $value = if ($list.Count) { $list -join ' ' } else { 'none' }
    [IO.File]::WriteAllText($conf, "trackers=$value`n")
    return $list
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
        'jqlang.jq'               # /ticket skill: the Redmine adapter
    )
    # The trackers' tools: gh (GitHub issues and PRs), glab (GitLab merge requests); Redmine needs only curl and jq
    if ($script:TrackerList -contains 'github') { $packages += 'GitHub.cli' }
    if ($script:TrackerList -contains 'gitlab') { $packages += 'GLab.GLab' }
    if ($script:TrackerList -contains 'jira') { Warn '/ticket has no Jira adapter yet (claude\skills\ticket\trackers\)' }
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
    # With 'Stop', Windows PowerShell 5.1 turns the ImportError py writes to stderr into a terminating error,
    # even when redirected, so the check runs with 'Continue' in its own scope
    & { $ErrorActionPreference = 'Continue'; py -3 -c 'import curses' *> $null }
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
    foreach ($pkg in @('tree-sitter-cli', '@fsouza/prettierd')) {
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

# Claude Code, added to ~/.claude/settings.json without touching the other settings (a second run changes nothing):
# - hooks: Claude's state per WezTerm pane (working / waiting / done) for the tab colors, the counts in the bar and
#   notifications (wezterm/claude-notify.ps1, wezterm/attention.lua). Hooks from older versions of this script
#   are replaced;
# - status line: model, context, 5-hour and weekly limits (claude/statusline.ps1). It replaces the old
#   "ccusage statusline"; any other statusLine of your own is not overwritten.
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
    $before = $settings | ConvertTo-Json -Depth 20 -Compress
    # powershell (5.1) ships with every Windows; -File with Bypass, because the default policy blocks scripts
    $script = Join-Path $HOME '.config\wezterm\claude-notify.ps1'
    $run = "powershell -NoProfile -ExecutionPolicy Bypass -File"
    # event, matcher ('' = none), state for claude-notify.ps1; same list as in install.sh
    $spec = @(
        @('SessionStart', '', 'reset'), @('SessionEnd', '', 'end'),
        @('UserPromptSubmit', '', 'working'), @('PostToolUse', '', 'working'),
        @('PermissionRequest', '', 'waiting'), @('PreToolUse', 'AskUserQuestion', 'waiting'),
        @('Notification', 'permission_prompt|elicitation_dialog', 'waiting'),
        @('Stop', '', 'done'), @('StopFailure', '', 'done')
    )
    # Drop the hooks of this script (also older versions), keep everything else
    $hooks = [pscustomobject]@{}
    if ($settings.PSObject.Properties['hooks']) {
        foreach ($prop in $settings.hooks.PSObject.Properties) {
            $kept = @($prop.Value | Where-Object { -not ($_.hooks | Where-Object { "$($_.command)" -like '*claude-notify*' }) })
            if ($kept.Count) { $hooks | Add-Member -NotePropertyName $prop.Name -NotePropertyValue $kept }
        }
    }
    foreach ($entry in $spec) {
        $hookEvent, $matcher, $state = $entry
        $item = [ordered]@{}
        if ($matcher) { $item.matcher = $matcher }
        $item.hooks = @([pscustomobject]@{ type = 'command'; command = "$run `"$script`" $state"; async = $true })
        $list = @()
        if ($hooks.PSObject.Properties[$hookEvent]) { $list = @($hooks.$hookEvent) }
        $hooks | Add-Member -Force -NotePropertyName $hookEvent -NotePropertyValue ($list + [pscustomobject]$item)
    }
    $settings | Add-Member -Force -NotePropertyName hooks -NotePropertyValue $hooks
    $current = if ($settings.PSObject.Properties['statusLine']) { "$($settings.statusLine.command)" } else { '' }
    if (-not $current -or $current -like 'ccusage statusline*') {
        $statusline = Join-Path $Dotfiles 'claude\statusline.ps1'
        $settings | Add-Member -Force -NotePropertyName statusLine -NotePropertyValue `
            ([pscustomobject]@{ type = 'command'; command = "$run `"$statusline`""; padding = 0 })
    }
    if (($settings | ConvertTo-Json -Depth 20 -Compress) -ne $before) {
        if (Test-Path $file) { Copy-Item $file "$file.bak-$Stamp" }
        # No BOM: Windows PowerShell 5.1 would add one with -Encoding UTF8
        [IO.File]::WriteAllText($file, ($settings | ConvertTo-Json -Depth 20))
        Info "Claude Code hooks and status line in $file"
    }
}

# The Figma MCP server (claude\mcp\figma-components): packages, build, and registered in Claude Code for all projects.
# Only when you gave it a token; a failure here does not stop the rest.
function Setup-FigmaMcp {
    $dir = Join-Path $Dotfiles 'claude\mcp\figma-components'
    if (-not (Test-Path (Join-Path $dir '.env'))) {
        Info "Figma MCP server skipped: no $dir\.env with your token (see its README.md)"
        return
    }
    if (-not (Get-Command node -ErrorAction SilentlyContinue)) {
        Warn 'Figma MCP server skipped: Node is missing (open a new terminal and run the script again)'
        return
    }
    node (Join-Path $dir 'scripts\setup.mjs') --user
    if ($LASTEXITCODE -ne 0) { Warn 'Figma MCP server not set up (the reason is above)' }
}

Link 'nvim' (Join-Path $env:LOCALAPPDATA 'nvim')
Link 'wezterm' (Join-Path $HOME '.config\wezterm')
Link 'claude\skills\ticket' (Join-Path $HOME '.claude\skills\ticket') # /ticket: from a ticket to a draft PR/MR
Link 'claude\skills\figma-build-component' (Join-Path $HOME '.claude\skills\figma-build-component') # a React component from Figma
Setup-Claude

if (-not $Links) {
    $script:TrackerList = @(Choose-Trackers $Trackers)
    Info "trackers: $(if ($TrackerList.Count) { $TrackerList -join ' ' } else { 'none' }) (another choice: .\install.ps1 -Trackers github,redmine)"
    Install-Tools
    Setup-FigmaMcp
    Info 'Neovim plugins pinned by lazy-lock.json'
    nvim --headless '+Lazy! restore' +qa
}

Info 'Done. Open WezTerm and run nvim, then :Doctor'
