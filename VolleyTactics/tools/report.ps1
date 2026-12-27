#requires -Version 5.1
# Called by install.ps1 -Diagnose with the same resolved paths and build checks.
# Generate fresh text only. Do not add arbitrary files or exception text to the ZIP.
if (!$Diagnose) { throw '请双击「3-导出诊断包.cmd」。' }
Add-Type -AssemblyName System.IO.Compression
function Get-ScriptVersion([string]$Path) {
    if (![IO.File]::Exists($Path)) { return 'missing' }
    try {
        if ([IO.File]::ReadAllText($Path) -cmatch '(?m)^const VERSION := "(\d+\.\d+\.\d+)"') { return $Matches[1] }
    } catch { return 'unreadable' }
    return 'unknown'
}
function Get-FileStatus([string]$Path, [string[]]$Expected) {
    if (![IO.File]::Exists($Path)) { return 'missing' }
    try {
        if ((Get-SetterHash $Path) -in $Expected) { return 'match' }
        return 'different'
    } catch { return 'unreadable' }
}
$report = @(
    "$product diagnostics UTC $([DateTime]::UtcNow.ToString('s'))Z"
    "Windows $([Environment]::OSVersion.Version) PowerShell $($PSVersionTable.PSVersion)"
    "package=$(Get-ScriptVersion "$root\src\bootstrap.gd") installed=$(Get-ScriptVersion "$mod\bootstrap.gd")"
    "exe=$([IO.File]::Exists($exe)) pck=$(Get-FileStatus "$Game\volleyball.pck" $build) manifest=$([IO.File]::Exists($marker))"
)
foreach ($name in $scripts) {
    try { $status = Get-FileStatus "$mod\$name" (Get-SetterHash "$root\src\$name") }
    catch { $status = 'source_unavailable' }
    $report += "$name=$status"
}
if ([IO.File]::Exists($cfg)) {
    try {
        $config = [IO.File]::ReadAllText($cfg, $utf8)
        $report += "autoload_sections=$([regex]::Matches($config, '(?m)^[ \t]*\[autoload\]').Count)"
        $report += ($id + "_entries=$([regex]::Matches($config, ('(?m)^[ \t]*{0}[ \t]*=' -f $id)).Count)")
        $expected = $id + '="*' + $mod.Replace('\','/') + '/bootstrap.gd"'
        $report += "entry_matches=$($config.Contains($expected))"
        $report += "localization_entry=$($config -cmatch '(?m)^[ \t]*JVLocalization[ \t]*=')"
    } catch { $report += 'override.cfg=unreadable' }
} else { $report += 'override.cfg=absent' }

# Only export known event formats even if other programs write to those filenames.
$profileDir = Join-Path $env:APPDATA 'Godot\app_userdata\volleyball'
$basename = $runtime.ToLowerInvariant()
$logs = [ordered]@{'setup.log' = "$root\local\setup.log"}
foreach ($name in "$basename.previous.log", "$basename.log") { $logs[$name] = "$profileDir\$name" }
$event = @(
    '(install|uninstall) stage=[a-z_]+ result=(begin|ok|absent|failed|rollback|restored) line=\d+ type=[A-Za-z0-9]+'
    'start version=[0-9.]+ godot=[0-9.]+'
    'exit'
)
if ($isPractice) {
    $event += @(
        'practice state=(start|stop) mode=(spike|receive)( role=(OH|OP|MB|S|stock))? auto=(true|false)'
        'feed mode=(spike|receive) count=\d+ lane=-?\d+ speed=\d+'
        'result mode=(spike|receive) count=\d+ hits=\d+'
        'disabled reason=(game_build|panel|feedback|attributes|serve|legacy)'
        'error file=(bootstrap|panel|feedback|serve|attributes)\.gd line=-?\d+ type=\d+ category=(Parse|Compile|Invalid|null|freed|index|load|other)'
    )
} else {
    $event += @(
        'mode fixed=(true|false) requested=(auto|S|OH1|MB1|OP) setters_only=(true|false)'
        'levels home=[0-3] away=[0-3]( side=-?1)?'
        'rear enabled=(true|false)'
        'tempo preference=[0-3]'
        'route side=-?1 play=(left|right|middle|near|shoot|back|pipe|d|tandem) pace=(high|half|flat|quick) grade=[012] role=(OH[12]|MB[12]|OP) mask=(true|false)'
        'first side=-?1 play=(near|shoot|back) lead=[1-9][0-9]? flight=[1-9][0-9]?'
        'player_quick side=-?1 play=(near|shoot|back) lead=[0-9]{1,2} flight=[1-9][0-9]?'
        'screen side=-?1 play=(tandem|pipe|d) stage=jump'
        'second side=-?1 stage=(takeoff|hit)'
        'rear stage=(plan|set|hit|end) side=-?1 lane=[23] role=(OH[12]|OP)'
        'call status=(requested|target|sent|late|wait|role|back|line|rescue|far|expired)'
        'intro skipped'
        'attributes enabled=(true|false)'
        'preview kind=(high|quick|back|adjust) lane=[234] role=(S|OH[12]|MB[12]|OP)'
        'preview kind=rear lane=[23] role=(OH[12]|OP)'
        'preview (lead|ready|cue)_ticks=\d+'
        'jump_attempt side=-?1'
        'pin stage=(hold|rescue) side=-?1 role=OH[12]'
        'approach start side=-?1 role=(OH[12]|OP) sprint=(true|false) gap10=\d{1,3}'
        'approach fallback side=-?1 role=(OH[12]|OP) gap10=\d{1,3} locked=(true|false)'
        'spike side=-?1 role=(S|OH[12]|MB[12]|OP) level=[0-3] charge100=\d{1,3} power100=\d{1,3} momentum100=\d{1,3} speed10=\d{1,4}'
        'serve side=-?1 type=(standing|drive|float) speed10=\d{1,4}'
        'jump_set side=-?1 height100=\d{1,4}'
        'attach mode=6v6 bots=\d+ role=(S|OH[12]|MB[12]|OP|none) setter_plus=\d setter_minus=\d'
        'touch set=\d+ plus=\d+ minus=\d+ side=-?1 role=(S|OH[12]|MB[12]|OP) zone=\d count=\d+ kind=-?\d+'
        'toggle fixed=(true|false) markers=(true|false)'
        '(disabled|waiting) reason=(game_build|selector|team|brain|attributes|tactics|lineup|nonstandard_bot)'
        'error file=(bootstrap|brain|team|selector|attributes|tactics)\.gd line=-?\d+ type=\d+ category=(Parse|Compile|Invalid|null|freed|index|load|other)'
        'detach|match leaving'
    )
}
$pattern = '^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ (' + ($event -join '|') + ')$'
$contents = [ordered]@{}
foreach ($item in $logs.GetEnumerator()) {
    if (![IO.File]::Exists($item.Value)) { $report += "$($item.Key)=absent"; continue }
    try {
        $info = Get-Item -LiteralPath $item.Value -Force
        if ($info.Length -gt 140KB -or ($info.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
            $report += "$($item.Key)=skipped"
            continue
        }
        $lines = @([IO.File]::ReadAllLines($item.Value) -cmatch $pattern)
        $report += "$($item.Key) events=$($lines.Count)"
        if ($lines.Count) { $contents[$item.Key] = $lines -join "`r`n" }
    } catch { $report += "$($item.Key)=unreadable" }
}
$contents['report.txt'] = $report -join "`r`n"
$output = Join-Path $root ("$product-Diagnostics-{0}.zip" -f (Get-Date -Format 'yyyyMMdd-HHmmss-fff'))
$file = [IO.File]::Open($output, [IO.FileMode]::CreateNew)
try {
    $archive = [IO.Compression.ZipArchive]::new($file, [IO.Compression.ZipArchiveMode]::Create)
    try {
        foreach ($item in $contents.GetEnumerator()) {
            $stream = $archive.CreateEntry($item.Key).Open()
            try {
                $bytes = $utf8.GetBytes($item.Value + "`r`n")
                $stream.Write($bytes, 0, $bytes.Length)
            } finally { $stream.Dispose() }
        }
    } finally { $archive.Dispose() }
} finally { $file.Dispose() }
Write-Output "诊断包已保存到安装器文件夹：$output"
if (!$contents.Contains("$basename.log")) { Write-Output '没有读取到本次运行记录。若刚刚复现了问题，请退出游戏后再导出。' }
Write-Output '未自动上传。请检查 ZIP 内容后，将诊断包、问题出现时间和复现步骤一起发给作者。'
