#requires -Version 7.0
# Build one standalone installer. The release tree contains each tested installer
# verbatim, including its product ID, game build list and Windows PowerShell BOM.
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [ValidateSet('VolleyTactics','VolleyPractice','VolleyMods')]
    [string]$Product
)
$ErrorActionPreference = 'Stop'
$root = Join-Path $PSScriptRoot $Product
$license = Join-Path $PSScriptRoot 'LICENSE'
$scripts = switch ($Product) {
    'VolleyTactics'  { 'bootstrap.gd','brain.gd','selector.gd','team.gd','attributes.gd','tactics.gd' }
    'VolleyPractice' { 'bootstrap.gd','panel.gd','feedback.gd','serve.gd' }
    'VolleyMods'     { 'bootstrap.gd','registry.gd' }
}
$bootstrap = [IO.File]::ReadAllText("$root/src/bootstrap.gd")
$version = [regex]::Match($bootstrap, '(?m)^const VERSION := "(\d+\.\d+\.\d+)"').Groups[1].Value
$pck = [regex]::Matches($bootstrap, '(?m)^\s*"([a-fA-F0-9]{64})",') | ForEach-Object { $_.Groups[1].Value }
$installer = [IO.File]::ReadAllText("$root/tools/install.ps1")
$installHash = [regex]::Matches($installer, '(?m)^\s*''([a-fA-F0-9]{64})''\s*$') | ForEach-Object { $_.Groups[1].Value }
if (!$version -or !$pck -or ($installHash -join ',') -ne ($pck -join ',')) {
    throw 'Check VERSION and the game hash in bootstrap.gd and install.ps1.'
}
$folder = "$product-Setup-v$version"
$dist = [IO.Directory]::CreateDirectory("$root/dist").FullName
$output = Join-Path $dist "$product-v$version-Windows.zip"
$files = [ordered]@{
    'LICENSE' = $license
    'tools/report.ps1' = "$root/tools/report.ps1"
}
foreach ($name in $scripts) { $files["src/$name"] = "$root/src/$name" }
if (!$installer.Contains(('$product = ''' + $Product + ''''))) { throw "Wrong installer under $Product." }
foreach ($file in Get-ChildItem -LiteralPath "$root/src" -Filter '*.gd' -File -Recurse) {
    if (!$files.Contains("src/$($file.Name)") -or $file.DirectoryName -ne (Join-Path $root src)) {
        throw "Review new source file $file and update the package and installer lists."
    }
}

# Both buttons run only the adjacent script. The policy applies to this process only.
$launcher = @'
@echo off
setlocal DisableDelayedExpansion
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "%~dp0tools\install.ps1"{0}
set "rc=%errorlevel%"
if not "%rc%"=="0" echo VolleyTactics failed. Check the message above.
pause
exit /b %rc%
'@
$launcher = ($launcher -replace '\r?\n', "`r`n") + "`r`n"
$launcher = $launcher.Replace('VolleyTactics', $product)
$instructions = [IO.File]::ReadAllText("$root/docs/player.txt").Replace('{version}', $version)
$generated = [ordered]@{
    'tools/install.ps1' = [char]0xFEFF + $installer
    '1-安装或更新.cmd' = $launcher -f ''
    '2-卸载.cmd' = $launcher -f ' -Restore'
    '3-导出诊断包.cmd' = $launcher -f ' -Diagnose'
    '使用说明.txt' = [char]0xFEFF + ($instructions -replace '\r?\n', "`r`n")
}

# Finish and close the new archive before replacing an earlier build of this version.
$temp = "$output.$([guid]::NewGuid()).tmp"
try {
    $zip = [IO.Compression.ZipFile]::Open($temp, 'Create', [Text.Encoding]::UTF8)
    try {
        foreach ($item in $files.GetEnumerator()) {
            [IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip, $item.Value, "$folder/$($item.Key)") | Out-Null
        }
        foreach ($item in $generated.GetEnumerator()) {
            $stream = $zip.CreateEntry("$folder/$($item.Key)").Open()
            try { $stream.Write([Text.Encoding]::UTF8.GetBytes($item.Value)) } finally { $stream.Dispose() }
        }
    } finally { $zip.Dispose() }
    [IO.File]::Move($temp, $output, $true)
} finally {
    if ([IO.File]::Exists($temp)) { [IO.File]::Delete($temp) }
}
Write-Host "SHA256  $((Get-FileHash -LiteralPath $output).Hash)"
Write-Output $output
