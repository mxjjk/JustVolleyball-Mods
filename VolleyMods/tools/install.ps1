#requires -Version 5.1
[CmdletBinding()]
param(
    [string]$Game,
    [switch]$Restore,
    [switch]$Diagnose,
    [switch]$Practice
)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
# The packaged installer has a fixed product. Only the source wrapper uses -Practice.
$product = 'VolleyMods'
if ($Practice) {
    $product = 'VolleyPractice'
    $root = Join-Path $root $product
    if (![IO.File]::Exists("$root/tools/install.ps1")) { throw 'The -Practice switch requires the development tree.' }
}
$isPractice = $product -eq 'VolleyPractice'
$isManager = $product -eq 'VolleyMods'
if ($isManager) {
    $runtime = 'VolleyMods'
    $peer = 'FixedSetter'
    $scripts = @('bootstrap.gd', 'registry.gd')
} elseif ($isPractice) {
    $runtime = 'VolleyPractice'
    $peer = 'FixedSetter'
    $scripts = @('bootstrap.gd', 'panel.gd', 'feedback.gd', 'serve.gd')
} else {
    $runtime = 'FixedSetter'
    $peer = 'VolleyPractice'
    $scripts = @('bootstrap.gd', 'brain.gd', 'selector.gd', 'team.gd', 'attributes.gd', 'tactics.gd')
}
$id = "JV$runtime"
$operation = if ($Restore) { 'uninstall' } else { 'install' }
$stage = 'locate'
function Write-SetupEvent([string]$Result, [int]$Line = 0, [string]$Type = 'none') {
    # Logging must not block installation. No exception messages or local paths.
    if ($Diagnose) { return }
    try {
        $null = [IO.Directory]::CreateDirectory("$root\local")
        $path = "$root\local\setup.log"
        if ([IO.File]::Exists($path) -and (Get-Item -LiteralPath $path).Length -gt 16384) {
            [IO.File]::WriteAllText($path, '')
        }
        $stamp = [DateTime]::UtcNow.ToString("yyyy-MM-ddTHH:mm:ssZ")
        [IO.File]::AppendAllText($path, "$stamp $operation stage=$stage result=$Result line=$Line type=$Type`n")
    } catch { Write-Warning '无法写入安装日志。' }
}
trap {
    Write-SetupEvent failed $_.InvocationInfo.ScriptLineNumber $_.Exception.GetType().Name
    if ($PSBoundParameters.ContainsKey('Game')) { break }
    [Console]::Error.WriteLine("$product 操作失败。$($_.Exception.Message)")
    exit 1
}
Write-SetupEvent begin
if (!$Game) {
    # The player ZIP has one setup folder. Explorer can add one more on extraction.
    $Game = Split-Path -Parent $root
    if (![IO.File]::Exists("$Game\volleyball.exe") -and ![IO.File]::Exists("$Game\volleyball.pck")) {
        $outer = Split-Path -Parent $Game
        if ($outer -and [IO.File]::Exists("$outer\volleyball.exe")) { $Game = $outer }
    }
    if (!$Game -or (!$Diagnose -and ![IO.File]::Exists("$Game\volleyball.exe"))) {
        throw '找不到 volleyball.exe。请通过 Steam → 管理 → 浏览本地文件，将 ZIP 完整解压到游戏目录，再打开安装器文件夹。'
    }
}
$Game = (Get-Item -LiteralPath $Game).FullName.TrimEnd('\')
Write-Output "Just Volleyball   $Game"
$exe = Join-Path $Game 'volleyball.exe'
$cfg = Join-Path $Game 'override.cfg'
$mod = Join-Path $Game $runtime
$marker = Join-Path $mod 'installed.json'
$previous = @()
$retired = @()
$utf8 = [Text.UTF8Encoding]::new($false, $true)
$build = @(
    '5427B9905694AEBA0B0130C7756696FF00553082B1804AAC4C4EC790806DE27D'
    'A41D15091196FE3CA73CDD326AFE62B3CAFFB3FB693F04C6058B82C92442B62E'
)

function Get-SetterHash([string]$Path) {
    # Windows PowerShell launched from a different shell may lack Get-FileHash.
    $stream = [IO.File]::OpenRead($Path)
    try {
        $sha = [Security.Cryptography.SHA256]::Create()
        try { [BitConverter]::ToString($sha.ComputeHash($stream)).Replace('-', '') }
        finally { $sha.Dispose() }
    } finally { $stream.Dispose() }
}
function Assert-GameClosed {
    foreach ($p in Get-Process -Name volleyball -ErrorAction SilentlyContinue) {
        if (!$p.Path -or $p.Path -eq $exe) { throw '请完全退出 Just Volleyball 后重试。' }
    }
}

if ($Diagnose) {
    & "$PSScriptRoot\report.ps1"
    return
}
$stage = 'game'
Assert-GameClosed
if (![IO.File]::Exists($exe)) { throw "Missing $exe" }
$stage = 'build'
if (!$Restore -and (![IO.File]::Exists("$Game\volleyball.pck") -or (Get-SetterHash "$Game\volleyball.pck") -notin $build)) {
    throw '游戏资源不匹配。此版仅支持 Just Volleyball Steam Build 27415229 和 27531346，未安装。'
}
$stage = 'ownership'
foreach ($path in @($cfg, $mod, $marker) + @($scripts | ForEach-Object { "$mod\$_" })) {
    if ($path -ne $mod -and [IO.Directory]::Exists($path)) { throw "路径 $path 已被目录占用，未做改动。" }
    if ((Test-Path -LiteralPath $path) -and ((Get-Item -LiteralPath $path -Force).Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        throw "Refusing to change a link at $path"
    }
}
$managed = [IO.File]::Exists($marker)
if ($managed) {
    $state = [IO.File]::ReadAllText($marker) | ConvertFrom-Json
    if ($state.id -ne $id) { throw "Unknown owner of $mod" }
    $installedHashes = $state.hashes
    # Only the original practice build owned this file. The tactical mod has
    # its own attributes.gd, and unrelated files must survive all operations.
    if ($isPractice -and $state.version -eq '1.0.0' -and $state.hashes.'attributes.gd' -and
        (Test-Path -LiteralPath "$mod\attributes.gd")) {
        $oldFile = Get-Item -LiteralPath "$mod\attributes.gd" -Force
        if ($oldFile.PSIsContainer -or ($oldFile.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
            throw '原有练习属性文件已被目录或链接替换，未做改动。'
        }
        $retired += 'attributes.gd'
    }
    foreach ($name in ($scripts + $retired)) {
        # Earlier releases may lack these features. Never overwrite an unrelated file.
        if (!$isPractice -and !$state.hashes.$name -and $name -in @('selector.gd', 'team.gd', 'attributes.gd', 'tactics.gd')) {
            if (Test-Path -LiteralPath "$mod\$name") { throw "Unmanaged file at $mod\$name" }
            continue
        }
        if ((Get-SetterHash "$mod\$name") -ne $state.hashes.$name) {
            throw "已安装的 $name 被改动，为保留你的修改已停止操作。"
        }
        $previous += $name
    }
} elseif (Test-Path -LiteralPath $mod) {
    throw "目录 $mod 已存在，无法确认归属，未做改动。"
}

# Preserve comments, section order, existing translations, BOM and line endings.
$stage = 'config'
$hadFile = [IO.File]::Exists($cfg)
$text = ''
if ($hadFile) { $text = $utf8.GetString([IO.File]::ReadAllBytes($cfg)) }
$bom = ''
if ($text.Length -and $text[0] -eq [char]0xFEFF) { $bom = [string][char]0xFEFF; $text = $text.Substring(1) }
$nl = "`n"
if ($text.Contains("`r`n")) { $nl = "`r`n" }
$entry = $id + '="*' + $mod.Replace('\','/') + '/bootstrap.gd"'
$sections = [regex]::Matches($text, '(?m)^[ \t]*\[autoload\][^\r\n]*(?:\r?\n|$)')
if ($sections.Count -gt 1) { throw 'override.cfg 有多个 [autoload] 段，未做改动。' }
$offset = $text.Length
if ($sections.Count) {
    $start = $sections[0].Index + $sections[0].Length
    $next = [regex]::Match($text.Substring($start), '(?m)^[ \t]*\[')
    if ($next.Success) { $offset = $start + $next.Index }
}
$key = [regex]::Matches($text, ('(?m)^[ \t]*(?:{0}|"{0}")[ \t]*=[^\r\n]*(?:\r?\n|$)' -f $id))
if ($key.Count -gt 1 -or ($key.Count -and (!$managed -or !$sections.Count -or
    $key[0].Index -lt $start -or $key[0].Index -ge $offset -or $key[0].Value.Trim() -cne $entry))) {
    throw "override.cfg 的 $id 条目冲突，未做改动。"
}
if ($Restore -and !$managed) {
    Write-SetupEvent absent
    Write-Output "$product 已卸载，无需重复操作。"
    return
}
$after = $text
$deleteConfig = $false
$allowedSuffix = '\A(?:\r?\n|(?:\r?\n)?\[autoload\]\r?\n)\z'
# When both mods share a generated final header, either can be the last to go.
# Remember only its location and provenance. Never write the other manifest.
$peerState = $null
$peerDir = Join-Path $Game $peer
$peerFile = Join-Path $peerDir 'installed.json'
if (!$Restore -and [IO.File]::Exists($peerFile)) {
    try {
        $info = Get-Item -LiteralPath $peerFile -Force
        if ($info.Length -lt 16KB -and !(($info.Attributes -bor $info.Directory.Attributes) -band [IO.FileAttributes]::ReparsePoint)) {
            $candidate = [IO.File]::ReadAllText($peerFile) | ConvertFrom-Json
            if ($candidate.id -ceq "JV$peer") { $peerState = $candidate }
        }
    } catch { } # An unknown peer cannot confer ownership of any config text.
    if ($isPractice -and $peerState.version -eq '1.4.2') {
        Write-Warning '检测到旧版 VolleyTactics v1.4.2。请先更新到 v1.4.3 或卸载旧版，避免两套练习同时运行。'
    }
}
if ($Restore) {
    if ($key.Count) {
        $after = $after.Remove($key[0].Index, $key[0].Length)
        # Only undo a separator/header we inserted directly before a final entry.
        # A later mod may now depend on it or have added its own trailing newline.
        $suffix = [string]$state.appended
        if ($key[0].Index -eq $after.Length -and $suffix -cmatch $allowedSuffix -and
            ($null -eq $state.prefixLength -or $state.prefixLength -eq $after.Length) -and
            $after.EndsWith($suffix, [StringComparison]::Ordinal)) {
            $after = $after.Substring(0, $after.Length - $suffix.Length)
        }
    }
    $deleteConfig = $hadFile -and !$state.hadFile -and !$bom -and $after.Length -eq 0
} else {
    if (!$managed) { $state = [pscustomobject]@{id=$id; hadFile=$hadFile; appended=''; hashes=$null} }
    if (!$key.Count) {
        $suffix = ''
        if (!$sections.Count) {
            if ($text.Length -and !$text.EndsWith("`n")) { $suffix += $nl }
            $suffix += '[autoload]' + $nl
        } elseif ($offset -eq $text.Length -and !$text.EndsWith("`n")) {
            $suffix = $nl
        }
        $after = $text.Insert($offset, $suffix + $entry + $nl)
        $state.hadFile = $hadFile
        $state.appended = $suffix
        $prefixLength = $offset + $suffix.Length
        $peerEntry = "JV$peer" + '="*' + $peerDir.Replace('\','/') + '/bootstrap.gd"' + $nl
        if (!$suffix -and $offset -eq $text.Length -and $peerState.appended -cmatch $allowedSuffix -and
            $text.EndsWith(($peerState.appended + $peerEntry), [StringComparison]::Ordinal) -and
            ($null -eq $peerState.prefixLength -or $peerState.prefixLength -eq ($text.Length - $peerEntry.Length))) {
            $state.appended = $peerState.appended
            $state.hadFile = $peerState.hadFile
            $prefixLength -= $peerEntry.Length
        }
        $state | Add-Member -MemberType NoteProperty -Name prefixLength -Value $prefixLength -Force
    }
    $stage = 'source'
    $hashes = @{}
    foreach ($name in $scripts) {
        if (![IO.File]::Exists("$root\src\$name")) { throw "缺少 $name，请重新完整解压安装包。" }
        $hashes[$name] = Get-SetterHash "$root\src\$name"
    }
    $version = [regex]::Match([IO.File]::ReadAllText("$root\src\bootstrap.gd"), '(?m)^const VERSION := "(\d+\.\d+\.\d+)"').Groups[1].Value
    if (!$version) {throw "Missing $product version."}
    $state | Add-Member -MemberType NoteProperty -Name version -Value $version -Force
    $state.hashes = $hashes
}

# Snapshot every managed file before writing. Only roll back this installer's files.
$stage = 'backup'
$backup = Join-Path $root ('local\backups\' + (Get-Date -Format 'yyyyMMdd-HHmmss-fffffff'))
[IO.Directory]::CreateDirectory($backup) | Out-Null
Write-Output "备份目录  $backup"
$paths = @($cfg, $marker) + @(($scripts + $retired) | ForEach-Object { "$mod\$_" })
foreach ($path in $paths) {
    if ([IO.File]::Exists($path)) { Copy-Item -LiteralPath $path -Destination $backup }
}
Assert-GameClosed
$changed = @()
try {
    if (!$Restore) {
        $stage = 'copy'
        [IO.Directory]::CreateDirectory($mod) | Out-Null
        foreach ($name in $scripts) {
            $changed += "$mod\$name"
            Copy-Item -LiteralPath "$root\src\$name" -Destination "$mod\$name" -Force
            if ((Get-SetterHash "$mod\$name") -ne $hashes[$name]) { throw "Failed to verify $name" }
        }
        $changed += $marker
        [IO.File]::WriteAllText($marker, ($state | ConvertTo-Json -Depth 4), $utf8)
    }
    $stage = 'write_config'
    if ($hadFile -ne [IO.File]::Exists($cfg) -or
        ($hadFile -and !$utf8.GetString([IO.File]::ReadAllBytes($cfg)).Equals($bom + $text))) {
        throw 'override.cfg 已被其他程序修改，请关闭其他安装器或切换器后重试。'
    }
    if ($deleteConfig) {
        Remove-Item -LiteralPath $cfg -ErrorAction Stop
        $changed += $cfg
    } elseif ($after -cne $text) {
        # Acquire the writer before marking the config for rollback. An open failure
        # leaves a read-only file alone; a partial write restores the original bytes.
        $mode = if ($hadFile) { [IO.FileMode]::Open } else { [IO.FileMode]::CreateNew }
        $writer = [IO.File]::Open($cfg, $mode, [IO.FileAccess]::ReadWrite, [IO.FileShare]::None)
        try {
            if ($hadFile) {
                $reader = [IO.StreamReader]::new($writer, $utf8, $false, 4096, $true)
                try {
                    if (!$reader.ReadToEnd().Equals($bom + $text)) { throw 'override.cfg 已被修改，请重试。' }
                } finally { $reader.Dispose() }
            }
            $changed += $cfg
            $bytes = $utf8.GetBytes($bom + $after)
            $writer.Position = 0
            $writer.Write($bytes, 0, $bytes.Length)
            $writer.SetLength($bytes.Length)
        } finally { $writer.Dispose() }
        if (!$utf8.GetString([IO.File]::ReadAllBytes($cfg)).Equals($bom + $after)) { throw 'Config verification failed.' }
    }
    $stage = 'remove'
    $remove = if ($Restore) { $previous } else { $retired }
    foreach ($name in $remove) {
        if ((Get-SetterHash "$mod\$name") -ne $installedHashes.$name -or
            (Get-SetterHash "$backup\$name") -ne $installedHashes.$name) {
            throw "文件 $name 在安装过程中被修改，已停止操作。"
        }
        Remove-Item -LiteralPath "$mod\$name"
        $changed += "$mod\$name"
    }
    if ($Restore) {
        Remove-Item -LiteralPath $marker
        $changed += $marker
        if (!(Get-ChildItem -LiteralPath $mod -Force)) { [IO.Directory]::Delete($mod, $false) }
    }
} catch {
    $failure = $_
    $failedStage = $stage
    Write-SetupEvent rollback $_.InvocationInfo.ScriptLineNumber $_.Exception.GetType().Name
    $stage = 'rollback'
    if ($managed) { [IO.Directory]::CreateDirectory($mod) | Out-Null }
    foreach ($path in $changed) {
        $copy = Join-Path $backup (Split-Path -Leaf $path)
        if ([IO.File]::Exists($copy)) { Copy-Item -LiteralPath $copy -Destination $path -Force }
        elseif ([IO.File]::Exists($path)) { Remove-Item -LiteralPath $path }
    }
    if (!$managed -and [IO.Directory]::Exists($mod) -and !(Get-ChildItem -LiteralPath $mod -Force)) {
        [IO.Directory]::Delete($mod, $false)
    }
    Write-SetupEvent restored
    $stage = $failedStage
    throw $failure
}
Write-SetupEvent ok
if ($Restore) {
    Write-Output "$product 已卸载。"
} elseif ($isManager) {
    Write-Output "Mod 设置 v$version 安装成功。请从 Steam 启动游戏，在主菜单右上角打开「Mod 设置」。"
} elseif ($isPractice) {
    Write-Output "VolleyPractice v$version 安装成功。请从 Steam 启动游戏，进入离线单人自由练习，点击「专项训练」或按 F6。联网前请卸载本 Mod 并重启。"
} else {
    Write-Output "VolleyTactics v$version 安装成功。请从 Steam 启动游戏，在「本地 → 标准 → 本地比赛」点「二传设置」选位并确认。仅限离线 6v6，联网前请卸载本 Mod。"
}
