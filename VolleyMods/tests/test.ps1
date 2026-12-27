#requires -Version 7.0
# Real cold starts of independent copies. Never run an installer against -Game.
[CmdletBinding()]
param([Parameter(Mandatory)][string]$Game,
      [ValidateSet('both','single','empty')][string]$Set='both',
      [switch]$WithChinese,
      [string]$Package)
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot -Parent
if (!$Package) { $Package = "$root/dist/VolleyMods-v1.0.0-Windows.zip" }
$test=[IO.Directory]::CreateDirectory("$root/local/check-$Set-$([datetime]::Now.Ticks)").FullName
Write-Output "Lab $test"
$folder=$test.Replace('\','/')
$cfg="[threading]`nworker_pool/max_threads=1`n[application]`nconfig/name=`"JVModMenuLab`"`nconfig/use_custom_user_dir=false`n[autoload]`r`n; 保留这行与其他插件`r`n"
$files=@('volleyball.exe','volleyball.pck','steam_api64.dll')
foreach($id in 'zh-localization','FixedSetter','VolleyPractice'){
    if($id -eq 'zh-localization' -and !$WithChinese){continue}
    if($id -eq 'VolleyPractice' -and $Set -ne 'both'){continue}
    if($id -eq 'FixedSetter' -and $Set -eq 'empty'){continue}
    $files+=$id
    if($id -eq 'zh-localization'){
        $cfg+="JVLocalization=`"*$folder/zh-localization/localize.gd`"`r`n"
    }else{
        $cfg+="JV$id=`"*$folder/$id/bootstrap.gd`"`r`n"
    }
}
foreach($f in $files){Copy-Item -LiteralPath "$Game/$f" -Destination $test -Recurse}
Copy-Item -LiteralPath "$PSScriptRoot/menu.gd" -Destination "$test/probe.gd"
[IO.File]::WriteAllText("$test/other.gd","extends Node`n")
[IO.File]::WriteAllText("$test/test-only.flag",'sandbox')
$cfg+="ExtraMod=`"*$folder/other.gd`"`nLab=`"*$folder/probe.gd`"`n`n[custom]`r`nuntouched=1"
[IO.File]::WriteAllText("$test/override.cfg",$cfg,[Text.UTF8Encoding]::new($true))
function Get-ConfigDigest { (Get-FileHash -LiteralPath "$test/override.cfg").Hash }
$before=Get-ConfigDigest
[IO.Compression.ZipFile]::ExtractToDirectory((Resolve-Path -LiteralPath $Package).Path,$test)
$dir=(Get-ChildItem -LiteralPath $test -Directory -Filter 'VolleyMods-Setup-v*').FullName
$installer=Join-Path $dir 'tools/install.ps1'
& $installer -Game $test
$installed=Get-ConfigDigest
if($installed -eq $before){throw 'Manager entry not installed'}
& $installer -Game $test
if((Get-ConfigDigest) -ne $installed){throw 'Duplicate registration'}
$cases=switch($Set){
    both {'tactics','neither','practice','both','undo','confirm'}
    single {'single','restore'}
    empty {'empty'}
}
foreach($name in $cases){
    $info=[Diagnostics.ProcessStartInfo]::new("$test/volleyball.exe")
    $info.WorkingDirectory=$test
    $info.UseShellExecute=$false
    $info.CreateNoWindow=$true
    $info.WindowStyle='Hidden'
    foreach($key in 'APPDATA','LOCALAPPDATA','USERPROFILE'){
        $info.Environment[$key]=[IO.Directory]::CreateDirectory("$test/$key").FullName
    }
    $graphics='--headless --single-threaded-scene --render-thread safe --disable-render-loop'
    $info.Arguments="$graphics --fixed-fps 60 --quit-after 450 --log-file $name.log --audio-driver Dummy -- --test-modmenu --case=$name"
    $process=[Diagnostics.Process]::Start($info)
    if(!$process.WaitForExit(95000)){ $process.Kill(); throw "Timeout $name" }
    $log=Get-Content -LiteralPath "$test/$name.log" -Raw
    if($WithChinese -and $log -notmatch 'JV localization: zh_CN'){throw 'Chinese mod missing'}
    if($process.ExitCode -or $log -match 'SCRIPT ERROR|Failed to load script' -or
        !(Select-String -LiteralPath "$test/$name.txt" -Pattern "^TEST OK $name$")){
        Select-String -LiteralPath "$test/$name.log" -Pattern 'SCRIPT ERROR|Failed to load script' -Context 0,1|Select-Object -First 3
        Get-Content "$test/$name.txt" -Tail 12
        throw "Failed $name, game exit $($process.ExitCode)"
    }
    Write-Output "PASS $name"
}
if((Get-ConfigDigest) -ne $installed){throw 'Toggle roundtrip changed other bytes'}
& $installer -Game $test -Restore
if((Get-ConfigDigest) -ne $before -or (Test-Path -LiteralPath "$test/VolleyMods")){throw 'Uninstall did not restore original'}
Write-Output "TEST OK $Set"
