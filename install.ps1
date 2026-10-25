# Instalacja na Windowsie: narzędzia z wingeta, linki do configów, wtyczki Neovima.
# Można uruchamiać wielokrotnie: to, co już jest, zostaje pominięte.
#
#   .\install.ps1           wszystko
#   .\install.ps1 -Links    tylko linki (bez wingeta i npm)
#
# Linki to junctions, więc nie trzeba uprawnień administratora ani trybu dewelopera.

param([switch]$Links)

$ErrorActionPreference = 'Stop'
$Dotfiles = $PSScriptRoot
$Stamp = Get-Date -Format 'yyyyMMdd-HHmmss'

function Info($msg) { Write-Host "==> $msg" -ForegroundColor Blue }
function Warn($msg) { Write-Host "!!  $msg" -ForegroundColor Yellow }

# Podlinkowuje $Name (z repo) jako $Target. Istniejący katalog trafia do kopii zapasowej.
function Link($Name, $Target) {
    $src = Join-Path $Dotfiles $Name
    $item = Get-Item $Target -Force -ErrorAction SilentlyContinue
    if ($item -and $item.LinkType -and ($item.Target -eq $src)) {
        Info "$Target już wskazuje na repo"
        return
    }
    New-Item -ItemType Directory -Force (Split-Path $Target) | Out-Null
    if ($item) {
        Rename-Item $Target "$Target.bak-$Stamp"
        Warn "stary $Target przeniesiony do $Target.bak-$Stamp"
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
        'zig.zig'                 # kompilator C dla parserów treesittera
        'JohnnyMorganz.StyLua'
        'Rustlang.Rustup'
        'Microsoft.EdgeWebView2Runtime'   # Tauri; na Windowsie 11 zwykle już jest
    )
    foreach ($id in $packages) {
        winget list --id $id --exact --accept-source-agreements *> $null
        if ($LASTEXITCODE -eq 0) {
            Info "$id już jest"
        } else {
            Info "winget install $id"
            winget install --id $id --exact --silent --accept-package-agreements --accept-source-agreements
        }
    }

    # Rust na Windowsie (i Tauri) potrzebuje linkera MSVC z Visual Studio Build Tools
    $buildTools = 'Microsoft.VisualStudio.2022.BuildTools'
    winget list --id $buildTools --exact --accept-source-agreements *> $null
    if ($LASTEXITCODE -ne 0) {
        Info "winget install $buildTools (C++, kilka GB, potrwa)"
        winget install --id $buildTools --exact --silent --accept-package-agreements --accept-source-agreements `
            --override '--wait --passive --add Microsoft.VisualStudio.Workload.VCTools --includeRecommended'
    }
    Refresh-Path

    # Gdy globalny prefix npm nie jest zapisywalny (np. Node zainstalowany dla wszystkich użytkowników),
    # zamiast uprawnień administratora instalujemy do ~\.local\bin, które niżej trafia do PATH.
    # Na Windowsie npm z --prefix kładzie binarki bezpośrednio w prefiksie, nie w podkatalogu bin.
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

    # Claude Code (i ewentualnie pakiety npm) ląduje w ~\.local\bin, które musi być w PATH użytkownika
    $userPath = [Environment]::GetEnvironmentVariable('Path', 'User')
    if (($userPath -split ';') -notcontains $localBin) {
        [Environment]::SetEnvironmentVariable('Path', "$userPath;$localBin", 'User')
        Info "$localBin dopisane do PATH użytkownika"
    }
    Refresh-Path
}

Link 'nvim' (Join-Path $env:LOCALAPPDATA 'nvim')
Link 'wezterm' (Join-Path $HOME '.config\wezterm')

if (-not $Links) {
    Install-Tools
    Info 'Wtyczki Neovima według lazy-lock.json'
    nvim --headless '+Lazy! restore' +qa
}

Info 'Gotowe. Otwórz WezTerma i uruchom nvim, potem :Doctor'
