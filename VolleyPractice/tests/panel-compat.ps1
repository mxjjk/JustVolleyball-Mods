#requires -Version 7.0
# Use the shipped practice installer, a snapshot of the panel and optionally a
# verified installed tactics package. All three launches share a new test profile.
param(
    [Parameter(Mandatory)][string]$Game,
    [Parameter(Mandatory)][string]$Panel,
    [Parameter(Mandatory)][string]$Archive,
    [string]$Tactics,
    [switch]$Render, [switch]$WithChinese
)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$lab = [IO.Directory]::CreateDirectory("$root/local/panel-compat-$([DateTime]::Now.Ticks)").FullName
Write-Output "Lab $lab"
$site = $lab.Replace('\','/')
foreach ($name in 'volleyball.exe','volleyball.pck','steam_api64.dll') {
    Copy-Item -LiteralPath "$Game/$name" -Destination $lab
}
if (Test-Path -LiteralPath "$Panel/src/registry.gd") { $Panel = Join-Path $Panel 'src' }
$dest = [IO.Directory]::CreateDirectory("$lab/VolleyMods").FullName
foreach ($name in 'bootstrap.gd','registry.gd') {
    Copy-Item -LiteralPath "$Panel/$name" -Destination $dest
}
Copy-Item -LiteralPath "$PSScriptRoot/panel-compat.gd" -Destination $lab
$lines = @(
    '[threading]', 'worker_pool/max_threads=1',
    '[application]', 'config/name="JVPanelCompat"', 'config/use_custom_user_dir=false',
    '[display]', 'window/size/mode=0', '[autoload]', '; 保留其他模块和注释'
    ('JVVolleyMods="*' + $site + '/VolleyMods/bootstrap.gd"')
)
if ($Tactics) {
    $dest = [IO.Directory]::CreateDirectory("$lab/FixedSetter").FullName
    Copy-Item -LiteralPath "$Tactics/installed.json" -Destination $dest
    $state = Get-Content -LiteralPath "$dest/installed.json" -Raw | ConvertFrom-Json
    if ($state.id -cne 'JVFixedSetter' -or !$state.hashes.'bootstrap.gd') { throw 'Unexpected tactics package' }
    foreach ($name in $state.hashes.PSObject.Properties.Name) {
        if ($name -cnotin 'bootstrap.gd','selector.gd','attributes.gd','brain.gd','team.gd','tactics.gd') {
            throw "Unexpected tactics module $name"
        }
        Copy-Item -LiteralPath "$Tactics/$name" -Destination $dest
        if ((Get-FileHash -LiteralPath "$dest/$name").Hash -ne $state.hashes.$name) { throw "Modified tactics module $name" }
    }
    $lines += 'JVFixedSetter="*' + $site + '/FixedSetter/bootstrap.gd"'
    Write-Output "VolleyTactics $($state.version)"
}
$lines += 'PanelCompat="*' + $site + '/panel-compat.gd"'
$cfg = "$lab/override.cfg"
[IO.File]::WriteAllLines($cfg, $lines)
[IO.Compression.ZipFile]::ExtractToDirectory((Get-Item -LiteralPath $Archive).FullName, "$lab/setup")
$packages = @(Get-ChildItem -LiteralPath "$lab/setup" -Filter 'VolleyPractice-Setup-*' -Directory)
if ($packages.Count -ne 1) { throw 'Expected one VolleyPractice setup folder' }
& "$($packages[0].FullName)/tools/install.ps1" -Game $lab
$manifest = Get-Content -LiteralPath "$lab/VolleyPractice/installed.json" -Raw | ConvertFrom-Json
if ($manifest.id -cne 'JVVolleyPractice') { throw 'Unexpected practice package' }
Write-Output "VolleyPractice $($manifest.version)"
$original = [IO.File]::ReadAllText($cfg)
$paused = $original.Replace('JVVolleyPractice="*',';VVolleyPractice="*')
if ($paused -ceq $original) { throw 'Missing practice registration' }

function Confirm-RegistryBytes([string]$Path, [string]$Expected) {
    if ([Convert]::ToBase64String([IO.File]::ReadAllBytes($Path)) -cne
        [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($Expected))) {
        throw "Unexpected bytes in $Path"
    }
}

$info = [Diagnostics.ProcessStartInfo]::new("$lab/volleyball.exe")
$info.WorkingDirectory = $lab
$info.UseShellExecute = $false
$info.CreateNoWindow = $true
$info.WindowStyle = 'Hidden'
foreach ($v in 'APPDATA','LOCALAPPDATA','USERPROFILE') {
    $info.Environment[$v] = [IO.Directory]::CreateDirectory("$lab/$v").FullName
}
foreach ($phase in 'disable','enable','verify') {
    $info.Arguments = "--fixed-fps 60 --quit-after 500 --log-file $phase.log --audio-driver Dummy " +
        "--headless --single-threaded-scene --render-thread safe --disable-render-loop -- $phase $($manifest.version)"
    if ($Tactics) { $info.Arguments += ' --both' }
    $proc = [Diagnostics.Process]::Start($info)
    if (!$proc.WaitForExit(180000)) {
        $proc.Kill()
        throw "Timeout in $phase"
    }
    $report = Get-Content -LiteralPath "$lab/$phase.txt"
    $report
    $bad = Select-String -LiteralPath "$lab/$phase.log" -Pattern 'SCRIPT ERROR|Failed to load script|Parse Error'
    if ($bad -or $proc.ExitCode -or $report -cnotcontains "TEST OK $phase") {
        $bad | Select-Object -First 5
        throw "Panel compatibility failed in $phase, exit $($proc.ExitCode)"
    }
    Confirm-RegistryBytes $cfg $(if ($phase -eq 'disable') { $paused } else { $original })
    Confirm-RegistryBytes "$lab/APPDATA/Godot/app_userdata/JVPanelCompat/VolleyMods/override.cfg.bak" $(if ($phase -eq 'disable') { $original } else { $paused })
}
Write-Output 'PASS three starts, manager backups and byte-identical config restoration'

if ($Render) {
    # Start the unmodified game menu, open the actual manager and then use
    # practice in the same process. Keep the three-start profile isolated.
    Copy-Item -LiteralPath "$PSScriptRoot/practice.gd" -Destination $lab
    $entries = @('[application]', 'config/name="JVPanelCompat"', 'config/use_custom_user_dir=false',
        '[display]', 'window/size/mode=0', '[autoload]')
    if ($WithChinese) {
        $language = (Get-Item -LiteralPath "$Game/zh-localization/localize.gd").FullName.Replace('\','/')
        $entries += 'JVLocalization="*' + $language + '"'
    }
    $entries += Get-Content -LiteralPath $cfg | Where-Object { $_ -match '^JV' }
    $entries += 'Lab="*' + $site + '/practice.gd"'
    [IO.File]::WriteAllLines($cfg,$entries)
    $info.Arguments = '--fixed-fps 15 --quit-after 16500 --log-file run.log --audio-driver Dummy ' +
        '--windowed --resolution 1600x900 --position -3000,-1900 --disable-vsync --rendering-driver d3d12 -- --check-manager --sweep'
    if ($Tactics) { $info.Arguments += ' --both' }
    $proc = [Diagnostics.Process]::Start($info)
    if (!$proc.WaitForExit(240000)) {
        $proc.Kill()
        throw 'Full menu test timeout'
    }
    $report = Get-Content -LiteralPath "$lab/report.txt"
    $report
    $bad = Select-String -LiteralPath "$lab/run.log" -Pattern 'SCRIPT ERROR|Failed to load script|Parse Error'
    if ($bad -or $proc.ExitCode -or $report -cnotcontains 'TEST OK practice') {
        throw "Full menu test failed, exit $($proc.ExitCode)"
    }
    if ($WithChinese -and !(Select-String -LiteralPath "$lab/run.log" -Pattern 'JV localization: zh_CN')) {
        throw 'Missing localization'
    }
}
