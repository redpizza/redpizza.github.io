$ErrorActionPreference = 'Stop'

function Confirm-Option([string]$Prompt, [switch]$DefaultYes) {
    $choices = if ($DefaultYes) { 'Y/n' } else { 'y/N' }
    do {
        $answer = (Read-Host "$Prompt [$choices]").Trim()
    } until ($answer -match '^(y|yes|n|no)?$')
    if (-not $answer) { return [bool]$DefaultYes }
    return ($answer -match '^y')
}

function Get-DataHash([byte[]]$Data) {
    $stream = [IO.MemoryStream]::new($Data, $false)
    try { return (Get-FileHash -InputStream $stream -Algorithm SHA256).Hash }
    finally { $stream.Dispose() }
}

function New-Change($Path, $Data, $Before, $After) {
    if ((Get-DataHash $Data) -ne $After) { throw "Output verification failed for $Path" }
    [pscustomobject]@{ Path = $Path; Data = $Data; Before = $Before }
}

$enteredPath = (Read-Host 'Game folder containing EDF-IA.exe (Steam > Manage > Browse local files)').Trim().Trim('"').Trim("'")
if (-not $enteredPath) { throw 'Enter the game folder path.' }
$game = (Resolve-Path -LiteralPath $enteredPath).ProviderPath
$exe = Join-Path $game 'EDF-IA.exe'
if (-not [IO.File]::Exists($exe)) { throw "EDF-IA.exe was not found in $game" }

$enable60 = Confirm-Option 'Enable the native 59.94 FPS mode?' -DefaultYes
$jet = Confirm-Option 'Halve Jet flight and hover energy use? (For 59.94 FPS)' -DefaultYes
$radar = Confirm-Option 'Show enemy markers without deploying Tactical radar?' -DefaultYes
if (-not ($enable60 -or $jet -or $radar)) { Write-Output 'No patches selected.'; return }

$changes = @()
if ($enable60) {
    $cfgPath = Join-Path $game 'Configurations\0000000100000001.cfg'
    $cfgOriginal = 'D0EFCCDB85D7EB60E695D76F052F8A9FEE2AC9D0DD244B3C7877EEA8EB48E1F3'
    $cfg60 = 'F08593FE616B8E173723CF280FB4EADFA6D168C897C6EB7A3A8ED530DBC3DA89'
    $cfgRepacked = '46B804E3B64009D61C1F972A86256AA68B856D0991477294663F1EA40D6B03EE'
    $cfg = [IO.File]::ReadAllBytes($cfgPath)
    $cfgHash = Get-DataHash $cfg
    if ($cfgHash -eq $cfgOriginal) {
        [Array]::Copy([byte[]]@(0x73, 0x40, 0x07, 0x21), 0, $cfg, 0xF7, 4)
        $changes += New-Change $cfgPath $cfg $cfgHash $cfg60
    } elseif ($cfgHash -notin @($cfg60, $cfgRepacked)) {
        throw "Unsupported CFG (SHA-256 $cfgHash). Expected the Steam build 3623 game data."
    }

    $exeOriginal = '87BA53C92C1377BA50B98CAE00860AFE23E6CDCAD7F95850166C1B83BF83082D'
    $exeLegacy = 'F0C7635DD0762DE9AE6D899A05FA9C1EE7481BA999F9546577A005E0AED62A5E'
    $exeBytes = [IO.File]::ReadAllBytes($exe)
    $exeHash = Get-DataHash $exeBytes
    if ($exeHash -eq $exeLegacy) {
        if (-not (Confirm-Option 'Old EXE patch found. Restore its three original bytes and use the CFG instead?')) { return }
        [Array]::Copy([byte[]]@(0x54, 0x24, 0x24), 0, $exeBytes, 0x24BA6, 3)
        $changes += New-Change $exe $exeBytes $exeHash $exeOriginal
    } elseif ($exeHash -ne $exeOriginal) {
        throw "Unsupported EDF-IA.exe (SHA-256 $exeHash). Restore the original Steam build 3623 EXE first."
    }
}

if ($jet -or $radar) {
    $gamPath = Join-Path $game 'Games\0000000100000001.gam'
    $gamHashes = @(
        '660638D10992A17B239A6A625205B6E71D8085637F0F830E20903E5127F161E2',
        'E19164302988157B0C5EE59D2A9DB46148F6413904D9306203D58BB7C98DE3D2',
        '587AFFF1F16EC27BC1C70C283882D2F213AB4DBAEF6F50C18F25B2C3147D40FB',
        '2FA2E38483D4950288CF9AC6437CEEC95771DCECFD7109E8CAF5CC858C699450'
    )
    $gam = [IO.File]::ReadAllBytes($gamPath)
    $gamHash = Get-DataHash $gam
    $before = [Array]::IndexOf($gamHashes, $gamHash)
    if ($before -lt 0) { throw "Unsupported GAM (SHA-256 $gamHash). Expected Steam build 3623 game data." }
    $after = $before
    if ($jet) {
        $gam[0x01213C99] = 0x44
        $gam[0x01213C9D] = 0xC4
        $gam[0x01213C9E] = 0x3A
        $after = $after -bor 1
    }
    if ($radar) {
        $gam[0x00433BB5] = 0xFD
        $gam[0x00433BB7] = 0x2F
        $after = $after -bor 2
    }
    if ($after -ne $before) { $changes += New-Change $gamPath $gam $gamHash $gamHashes[$after] }
}

if (-not $changes.Count) { Write-Output 'All selected patches are already active.'; return }
if (Get-Process -Name 'EDF-IA' -ErrorAction SilentlyContinue) { throw 'Exit EDF-IA before patching.' }

$stamp = (Get-Date -Format 'yyyyMMdd-HHmmss') + '-' + [guid]::NewGuid().ToString('N').Substring(0, 8)
$applied = @()
try {
    foreach ($change in $changes) {
        $path = $change.Path
        $backup = "$path.edfia-$stamp.bak"
        $temporary = "$path.edfia-$stamp.tmp"
        try {
            [IO.File]::WriteAllBytes($temporary, $change.Data)
            if ((Get-FileHash -LiteralPath $path).Hash -ne $change.Before) { throw "Input changed while preparing $path" }
            [IO.File]::Replace($temporary, $path, $backup)
            $applied += [pscustomobject]@{ Path = $path; Backup = $backup }
        } finally {
            if ([IO.File]::Exists($temporary)) { [IO.File]::Delete($temporary) }
        }
    }
} catch {
    for ($index = $applied.Count - 1; $index -ge 0; $index--) {
        $item = $applied[$index]
        try { [IO.File]::Replace($item.Backup, $item.Path, "$($item.Path).edfia-$stamp.failed") }
        catch { Write-Warning "Restore $($item.Path) from $($item.Backup). $($_.Exception.Message)" }
    }
    throw
}

foreach ($item in $applied) {
    Write-Output "Patched: $($item.Path)"
    Write-Output "Backup:  $($item.Backup)"
}
