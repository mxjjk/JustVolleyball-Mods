#requires -Version 7.0
# Exercise the two released installer layouts without starting or changing Steam.
[CmdletBinding()]
param([string]$Game = $env:JV_GAME_DIR, [switch]$WithTactics)
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false
if (!$Game) { $Game = Read-Host 'Paste the Just Volleyball folder from Steam' }
$root = Split-Path -Parent $PSScriptRoot
$lab = [IO.Directory]::CreateDirectory("$root/local/package-$([DateTime]::Now.Ticks)/排球 & Steam [2]").FullName
$cfg = Join-Path $lab 'override.cfg'
$pck = Join-Path $lab 'volleyball.pck'
$scripts = @('bootstrap.gd', 'panel.gd', 'feedback.gd', 'serve.gd')
$site = $lab.Replace('\','/')
$entryP = 'JVVolleyPractice="*' + $site + '/VolleyPractice/bootstrap.gd"'
$entryT = 'JVFixedSetter="*' + $site + '/FixedSetter/bootstrap.gd"'
$prefix = "`u{FEFF}; 保留注释`r`n[autoload]`r`nJVLocalization=`"*zh.gd`"`r`nThirdParty=`"*third.gd`"`r`n"
$tail = "[display]`r`nwindow/size/mode=2"
$oldAppData = $env:APPDATA
Write-Output "Lab $lab"

function Assert-Installer([bool]$Pass, [string]$Label) {
    if (!$Pass) { throw "FAIL $Label" }
    Write-Output "PASS $Label"
}
function Test-Config([string]$Expected) {
    return [IO.File]::Exists($cfg) -and
        [Convert]::ToBase64String([IO.File]::ReadAllBytes($cfg)) -ceq
        [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($Expected))
}
function Invoke-SetupButton([string]$Name, [switch]$Fail) {
    $out = '' | & "$practice/$Name.cmd" 2>&1
    $rc = $LASTEXITCODE
    $out | Add-Content -LiteralPath "$lab/buttons.log"
    if (($rc -ne 0) -ne [bool]$Fail) { throw "$Name ($rc) $out" }
}
function Invoke-Setup([string]$Folder, [switch]$Uninstall) {
    & "$Folder/tools/install.ps1" -Game $lab -Restore:$Uninstall | Add-Content -LiteralPath "$lab/steps.log"
}
function Set-PreviousPractice {
    $old = [IO.File]::ReadAllText($manifest) | ConvertFrom-Json
    $old.version = '1.0.0'
    [IO.File]::WriteAllText($retired, '# previous practice script')
    $old.hashes | Add-Member NoteProperty 'attributes.gd' (Get-FileHash -LiteralPath $retired).Hash
    [IO.File]::WriteAllText($manifest, ($old | ConvertTo-Json -Depth 4))
}

try {
    $env:APPDATA = [IO.Directory]::CreateDirectory("$lab/roaming").FullName
    $profileDir = [IO.Directory]::CreateDirectory("$env:APPDATA/Godot/app_userdata/volleyball").FullName
    $zip = & "$root/tools/package.ps1"
    [IO.Compression.ZipFile]::ExtractToDirectory($zip, $lab)
    $practice = (Get-ChildItem -LiteralPath $lab -Directory -Filter 'VolleyPractice-Setup-*').FullName
    $source = @(Get-ChildItem -LiteralPath "$practice/src" -File | ForEach-Object Name)
    Assert-Installer (!(Compare-Object $source $scripts) -and [IO.File]::Exists("$practice/LICENSE")) 'independent practice source list and license'
    Invoke-SetupButton '1-安装或更新' -Fail
    Assert-Installer (![IO.File]::Exists($cfg)) 'refuses wrong directory'
    # Empty sentinel instead of a game executable. Only the PCK is hashed.
    [IO.File]::WriteAllBytes("$lab/volleyball.exe", [byte[]]@())
    [IO.File]::Copy((Resolve-Path -LiteralPath "$Game/volleyball.pck").Path, $pck)
    Invoke-SetupButton '1-安装或更新'
    $manifest = "$lab/VolleyPractice/installed.json"
    $state = [IO.File]::ReadAllText($manifest) | ConvertFrom-Json
    Assert-Installer ($state.id -ceq 'JVVolleyPractice' -and (Test-Config "[autoload]`n$entryP`n") -and
        ![IO.Directory]::Exists("$lab/FixedSetter")) 'clean practice install with no tactical mod'
    foreach ($name in $scripts) {
        $hash = (Get-FileHash -LiteralPath "$root/src/$name").Hash
        Assert-Installer ($state.hashes.$name -eq $hash -and (Get-FileHash -LiteralPath "$lab/VolleyPractice/$name").Hash -eq $hash) "installed $name"
    }
    $retired = "$lab/VolleyPractice/attributes.gd"
    Set-PreviousPractice
    $oldMarker = (Get-FileHash -LiteralPath $manifest).Hash
    [IO.File]::AppendAllText($retired,' modified')
    Invoke-SetupButton '1-安装或更新' -Fail
    Invoke-SetupButton '2-卸载' -Fail
    Assert-Installer ((Get-FileHash -LiteralPath $manifest).Hash -eq $oldMarker -and
        [IO.File]::ReadAllText($retired).EndsWith(' modified')) 'protect locally modified retired script'
    [IO.File]::WriteAllText($retired,'# previous practice script')
    [IO.File]::SetAttributes($retired,'ReadOnly')
    try { Invoke-SetupButton '1-安装或更新' -Fail } finally { [IO.File]::SetAttributes($retired,'Normal') }
    Assert-Installer ((Get-FileHash -LiteralPath $manifest).Hash -eq $oldMarker -and
        [IO.File]::Exists($retired)) 'failed removal rolls back version and ownership'
    Invoke-SetupButton '1-安装或更新'
    $updated = [IO.File]::ReadAllText($manifest) | ConvertFrom-Json
    $backup = (Get-ChildItem -LiteralPath "$practice/local/backups" -Directory | Sort-Object Name | Select-Object -Last 1).FullName
    Assert-Installer ($updated.version -eq $state.version -and !$updated.hashes.'attributes.gd' -and
        ![IO.File]::Exists($retired) -and [IO.File]::ReadAllText("$backup/attributes.gd") -ceq '# previous practice script' -and
        (Get-FileHash -LiteralPath "$backup/installed.json").Hash -eq $oldMarker) 'upgrade retires only the backed-up v1.0.0 attribute script'
    [IO.File]::WriteAllText($retired, 'foreign')
    Invoke-Setup $practice
    Invoke-Setup $practice -Uninstall
    Assert-Installer ([IO.File]::ReadAllText($retired) -ceq 'foreign') 'leave unowned attributes.gd intact on update and uninstall'
    [IO.File]::Delete($retired)
    [IO.Directory]::Delete("$lab/VolleyPractice", $false)
    Invoke-Setup $practice
    Set-PreviousPractice
    Invoke-SetupButton '2-卸载'
    $backup = (Get-ChildItem -LiteralPath "$practice/local/backups" -Directory | Sort-Object Name | Select-Object -Last 1).FullName
    Assert-Installer (![IO.Directory]::Exists("$lab/VolleyPractice") -and
        [IO.File]::ReadAllText("$backup/attributes.gd") -ceq '# previous practice script') 'direct uninstall backs up all five old scripts'
    Invoke-Setup $practice
    Invoke-SetupButton '2-卸载'
    Invoke-SetupButton '2-卸载'
    Assert-Installer (![IO.File]::Exists($cfg) -and ![IO.Directory]::Exists("$lab/VolleyPractice")) 'idempotent uninstall'

    $conflict = "[autoload]`nJVVolleyPractice=`"*foreign.gd`"`n"
    [IO.File]::WriteAllText($cfg, $conflict)
    Invoke-SetupButton '1-安装或更新' -Fail
    Assert-Installer ((Test-Config $conflict) -and ![IO.Directory]::Exists("$lab/VolleyPractice")) 'protect foreign autoload'
    [IO.File]::WriteAllText($cfg, $prefix + $tail)
    [IO.File]::SetAttributes($cfg,'ReadOnly')
    try { Invoke-SetupButton '1-安装或更新' -Fail } finally { [IO.File]::SetAttributes($cfg,'Normal') }
    Assert-Installer ((Test-Config ($prefix + $tail)) -and ![IO.Directory]::Exists("$lab/VolleyPractice")) 'read-only config rollback'
    Invoke-Setup $practice
    $backup = (Get-ChildItem -LiteralPath "$practice/local/backups" -Directory | Sort-Object Name | Select-Object -Last 1).FullName
    Assert-Installer ([Convert]::ToBase64String([IO.File]::ReadAllBytes("$backup/override.cfg")) -ceq
        [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($prefix + $tail))) 'exact original backup'
    Invoke-Setup $practice
    Assert-Installer (Test-Config "$prefix$entryP`r`n$tail") 'reinstall keeps BOM, comments, other autoloads, CRLF and sections'
    $panel = "$lab/VolleyPractice/panel.gd"
    [IO.File]::AppendAllText($panel,"`n# edit")
    Invoke-SetupButton '1-安装或更新' -Fail
    Invoke-SetupButton '2-卸载' -Fail
    Assert-Installer ([IO.File]::ReadAllText($panel).EndsWith('# edit') -and (Test-Config "$prefix$entryP`r`n$tail")) 'protect edits on upgrade and uninstall'
    [IO.File]::Copy("$practice/src/panel.gd", $panel, $true)

    $stamp = '2026-12-19T00:00:00Z '
    $events = @(
        'practice state=start mode=spike auto=false'
        'feed mode=receive count=1 lane=2 speed=3'
        'result mode=receive count=1 hits=1'
        'error file=serve.gd line=42 type=2 category=Invalid'
        'feed mode=receive count=1 lane=2 speed=PrivateTestValue'
        'levels home=3 away=3'
    )
    [IO.File]::WriteAllLines("$profileDir/volleypractice.log", [string[]]($events | ForEach-Object { $stamp + $_ }))
    [IO.File]::WriteAllText("$profileDir/volleypractice.previous.log", $stamp + 'exit')
    [IO.File]::WriteAllText("$profileDir/fixedsetter.log", $stamp + 'exit')
    Invoke-SetupButton '3-导出诊断包'
    $diag = (Get-ChildItem -LiteralPath $practice -Filter 'VolleyPractice-Diagnostics-*.zip').FullName
    [IO.Compression.ZipFile]::ExtractToDirectory($diag, "$lab/diagnostics")
    $files = Get-ChildItem -LiteralPath "$lab/diagnostics" -File
    $all = ($files | ForEach-Object { [IO.File]::ReadAllText($_.FullName) }) -join "`n"
    Assert-Installer ($files.Count -eq 4 -and $files.Name -notcontains 'fixedsetter.log' -and
        $all -notmatch 'PrivateTestValue|:[\\/]|levels home|ThirdParty|JVLocalization|\[autoload\]' -and
        $all.Contains('entry_matches=True') -and $all.Contains('stage=config result=failed') -and
        $all.Contains($events[0]) -and $all.Contains($events[1]) -and $all.Contains($events[2]) -and
        $all.Contains($events[3])) 'only allowlisted diagnostics for this mod'
    Invoke-Setup $practice -Uninstall
    Assert-Installer (Test-Config ($prefix + $tail)) 'restore existing config'

    if ($WithTactics) {
        $tacticalZip = & "$root/../VolleyTactics/tools/package.ps1"
        [IO.Compression.ZipFile]::ExtractToDirectory($tacticalZip, $lab)
        $tactics = (Get-ChildItem -LiteralPath $lab -Directory -Filter 'VolleyTactics-Setup-*').FullName
        foreach ($first in $practice, $tactics) {
            $second, $firstEntry, $secondEntry = if ($first -eq $practice) {
                $tactics, $entryP, $entryT
            } else { $practice, $entryT, $entryP }
            foreach ($reverse in $true, $false) {
                foreach ($original in $null, '[display]', "[autoload]`nOther=`"*other.gd`"", ($prefix + $tail)) {
                    if ($null -eq $original) { [IO.File]::Delete($cfg) }
                    else { [IO.File]::WriteAllText($cfg, $original) }
                    Invoke-Setup $first
                    Invoke-Setup $second
                    Invoke-Setup $first
                    $both = [IO.File]::ReadAllText($cfg)
                    if ([regex]::Matches($both, '(?m)^JVVolleyPractice=').Count -ne 1 -or
                        [regex]::Matches($both, '(?m)^JVFixedSetter=').Count -ne 1) { throw 'Missing or duplicate autoload' }
                    if ($reverse) { Invoke-Setup $second -Uninstall; $keep = $firstEntry; $last = $first }
                    else { Invoke-Setup $first -Uninstall; $keep = $secondEntry; $last = $second }
                    if (![IO.File]::ReadAllText($cfg).Contains($keep)) { throw 'Other autoload was removed' }
                    Invoke-Setup $last -Uninstall
                    if ($null -eq $original) {
                        if ([IO.File]::Exists($cfg)) { throw 'Unowned config left behind' }
                    } elseif (!(Test-Config $original)) { throw 'Config changed after both uninstalls' }
                }
                Assert-Installer $true "paired install, reinstall and removal, practice first=$($first -eq $practice) reverse=$reverse (4 configs)"
            }
        }
    }
    [IO.File]::WriteAllText($cfg, $prefix + $tail)
    Invoke-Setup $practice
    [IO.File]::WriteAllText("$lab/VolleyPractice/foreign.txt",'keep')
    [IO.File]::WriteAllText($pck, 'simulated patch')
    Invoke-SetupButton '1-安装或更新' -Fail
    Invoke-SetupButton '2-卸载'
    Assert-Installer ((Test-Config ($prefix + $tail)) -and [IO.File]::ReadAllText("$lab/VolleyPractice/foreign.txt") -eq 'keep') 'restore after incompatible game update, keep unrelated files'
    Write-Output 'TEST OK practice-package'
} finally {
    $env:APPDATA = $oldAppData
    [IO.File]::Delete($pck)
}
