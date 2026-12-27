#requires -Version 7.0
param(
    [string]$Game = $env:JV_GAME_DIR,
    [switch]$WithChinese, [switch]$WithTactics, [switch]$Installed, [switch]$InstalledTactics,
    [switch]$Render, [switch]$Sweep, [switch]$TacticsOnly, [switch]$Baseline,
    [string]$Probe, [int]$Frames = 10500, [int]$Fps = 15
)
$ErrorActionPreference='Stop'
$root = Split-Path $PSScriptRoot
$repo = Join-Path (Split-Path $root) 'VolleyTactics'
# The native opening/loading screens depend on rendered frames. Dedicated
# physics probes can skip the menu transition and use the dummy renderer.
if (!$Probe -or $Sweep -or $Baseline -or $TacticsOnly) { $Render = $true }
$lab = if ($Render) { "$root/lab/render" } else { "$root/lab" }
if ($InstalledTactics) {
    $WithTactics = $true
    $lab += '-pair'
}
if (!$Game) { throw 'Specify -Game or JV_GAME_DIR.' }
$Game = (Get-Item -LiteralPath $Game).FullName
if (!$Probe) { $Probe = "$root/tests/practice.gd" }
if ((Get-Process -Name volleyball -ErrorAction SilentlyContinue | Where-Object { !$_.Path -or $_.Path -in @("$lab\volleyball.exe","$Game\volleyball.exe") })) { throw 'Close Just Volleyball before testing.' }
$pck=(Get-FileHash -LiteralPath "$Game/volleyball.pck").Hash
if (![IO.File]::ReadAllText("$root/src/bootstrap.gd").Contains($pck.ToLowerInvariant())) {throw 'Unverified game build'}
foreach ($part in '','APPDATA','LOCALAPPDATA','USERPROFILE'){[IO.Directory]::CreateDirectory("$lab/$part")|Out-Null}
foreach ($name in 'volleyball.exe','volleyball.pck','steam_api64.dll'){
    if (!(Test-Path -LiteralPath "$lab/$name") -or ((Get-FileHash -LiteralPath "$Game/$name").Hash -ne (Get-FileHash -LiteralPath "$lab/$name").Hash)) {
        Copy-Item -LiteralPath "$Game/$name" -Destination $lab -Force
    }
}
Copy-Item -LiteralPath $Probe -Destination "$lab/probe.gd" -Force
$cfg = @('[application]', 'config/name="JVPracticeLab"', 'config/use_custom_user_dir=false','[display]','window/size/mode=0','[autoload]')

if ($WithChinese) { $cfg += 'JVLocalization="*'+$Game+'/zh-localization/localize.gd"' }
function Get-VerifiedSource([string]$folder,[string]$product) {
    # A separate practice worktree can lag behind the user's tactics version.
    # Check its own manifest and load a private copy, independent of this checkout.
    if ($InstalledTactics -and $product -eq 'FixedSetter') {
        $installedMod = Get-Content -Raw -LiteralPath "$Game/FixedSetter/installed.json" | ConvertFrom-Json
        if ($installedMod.id -ne 'JVFixedSetter') { throw 'Incompatible tactics manifest' }
        $copy = [IO.Directory]::CreateDirectory("$lab/FixedSetter").FullName
        foreach ($name in 'bootstrap.gd','selector.gd','attributes.gd','brain.gd','team.gd','tactics.gd') {
            Copy-Item -LiteralPath "$Game/FixedSetter/$name" -Destination $copy -Force
            if ((Get-FileHash -LiteralPath "$copy/$name").Hash -ne $installedMod.hashes.$name) {
                throw "Installed FixedSetter/$name differs from its manifest"
            }
        }
        Write-Host "Isolated VolleyTactics $($installedMod.version)"
        return $copy
    }
    if (!$Installed) { return "$folder/src" }
    foreach ($s in Get-ChildItem -LiteralPath "$folder/src" -Filter '*.gd') {
        if ((Get-FileHash -LiteralPath "$Game/$product/$($s.Name)").Hash -ne (Get-FileHash -LiteralPath $s.FullName).Hash) {throw "Installed $product/$($s.Name) differs"}
    }
    "$Game/$product"
}
if ($WithTactics -or $TacticsOnly) { $cfg += 'JVFixedSetter="*'+(Get-VerifiedSource $repo 'FixedSetter')+'/bootstrap.gd"' }
if (!$TacticsOnly -and !$Baseline) { $cfg += 'JVVolleyPractice="*'+(Get-VerifiedSource $root 'VolleyPractice')+'/bootstrap.gd"' }
$cfg += 'Lab="*'+$lab+'/probe.gd"'
[IO.File]::WriteAllLines("$lab/override.cfg",($cfg -replace '\\','/'))
$vars = 'APPDATA','LOCALAPPDATA','USERPROFILE'
$before = @{}
Push-Location -LiteralPath $lab
try {
    foreach ($v in $vars) {
        $before[$v] = [Environment]::GetEnvironmentVariable($v)
        [Environment]::SetEnvironmentVariable($v,"$lab/$v",'Process')
    }
    Set-Content report.txt 'starting'
    $params = @('--fixed-fps',$Fps,'--quit-after',$Frames,'--log-file','run.log','--audio-driver','Dummy')
    if ($Render) {
        $params += @('--windowed','--resolution','1600x900','--position','-3000,-1900','--disable-vsync','--rendering-driver','d3d12')
    } else {
        $params += @('--headless','--single-threaded-scene','--render-thread','safe','--disable-render-loop')
    }
    $params += '--'
    if ($Sweep) { $params += '--sweep' }
    if ($Baseline) { $params += '--baseline' }
    if ($TacticsOnly) { $params += '--tactics-only' }
    if ($WithTactics) { $params += '--both' }
    if ($Render) {
        $proc = Start-Process -FilePath "$lab/volleyball.exe" -WorkingDirectory $lab -ArgumentList $params -WindowStyle Hidden -PassThru
        if (!$proc.WaitForExit(240000)) {
            $proc.Kill()
            throw "Practice lab timeout"
        }
        $rc=$proc.ExitCode
    } else {
        & .\volleyball.exe @params 2>&1 | Out-Null
        $rc=$LASTEXITCODE
    }
    Get-Content report.txt
    $bad = Select-String -Path run.log -Pattern 'SCRIPT ERROR|Failed to load script|Parse Error'
    if ($bad -or $rc -or !(Select-String -Path report.txt -Pattern '^TEST OK practice$')) {
        Get-Content run.log -Tail 45
        throw "Practice failed, exit $($rc). See $lab/run.log"
    }
    if ($WithChinese -and !(Select-String -Path run.log -Pattern 'JV localization: zh_CN')) {throw 'Chinese localization failed'}
} finally {
    foreach ($v in $vars) { [Environment]::SetEnvironmentVariable($v,$before[$v],'Process') }
    Pop-Location
}
