#requires -Version 7.0
# Read completed, isolated compare.ps1 runs. No game process or player files needed.
[CmdletBinding()]
param([Parameter(Mandatory)][string]$Reports)
$ErrorActionPreference = 'Stop'
$Reports = (Resolve-Path -LiteralPath $Reports).Path
$files = Get-ChildItem -LiteralPath $Reports -Directory | ForEach-Object {
    $file = Join-Path $_.FullName 'report.txt'
    if (Test-Path -LiteralPath $file -PathType Leaf) { $file }
}
if (!$files -or !(Test-Path -LiteralPath "$Reports/results.jsonl")) {
    throw 'Expected a finished tools/compare.ps1 run, including results.jsonl and per-game reports.'
}
if (@($files).Count -ne @(Get-Content -LiteralPath "$Reports/results.jsonl").Count) {
    throw 'Missing or extra game reports.'
}
$matches = @{}
$routes = @{}
$middle = [Collections.Generic.List[object]]::new()
foreach ($file in $files) {
    $lines = [IO.File]::ReadAllLines($file)
    if ($lines[-1] -ne 'TEST OK scrimmage') { throw "Unfinished match in $file" }
    $m = ($lines -cmatch '^METRICS ')[0].Substring(8) | ConvertFrom-Json
    $pair = "$($m.home)$($m.away)"
    if (!$matches.Contains($pair)) {
        $matches[$pair] = [pscustomobject]@{ Pair=$pair; Games=0; Sets=0; Third=0; Spikes=0; JumpSets=0;
            RearSets=0; LegalRearSpikes=0; LineFaults=0; Tips=0; Crossed=0; OtherSeconds=0 }
    }
    $group = $matches[$pair]
    $group.Games++
    $expected = 0
    foreach ($team in $m.teams) {
        $expected += $team.sets
        $group.JumpSets += $team.jump_sets
        $group.RearSets += $team.rear_sets
        $group.LegalRearSpikes += $team.rear_hits
        $group.LineFaults += $team.rear_line
    }
    $starts = $group.Sets
    $side = 0
    $open = @{}
    $tips = @{}
    $quicks = @{}
    # The spike can be logged after ENDPLAY on the same physics tick.
    $shots = @{}
    foreach ($line in ($lines -cmatch '^SHOT ')) {
        $shot = ConvertFrom-Json -InputObject $line.Substring(5) -NoEnumerate
        $shots[[long]$shot[0]] = $shot
    }
    foreach ($line in $lines) {
        if ($line.StartsWith('["score"')) { $side = 0 }
        elseif ($line.StartsWith('["play"')) {
            $p = ConvertFrom-Json -InputObject $line -NoEnumerate
            # A fixed S set counts even without an accelerated route. Exclude
            # relief sets. A teammate's save counts as a contact, not a spike.
            if ($side -and $p[3] -eq $side -and $p[5] -eq 3) {
                $group.Third++
                if ($p[9] -eq 3) { $group.Spikes++ }
            }
            $side = 0
            if ($p[5] -eq 2 -and $p[6] -ceq 'S' -and $p[9] -eq 2) {
                $side = $p[3]
                $group.Sets++
            }
        }
        elseif ($line.StartsWith('QUICK ')) {
            $q = ConvertFrom-Json -InputObject $line.Substring(6) -NoEnumerate
            if ($quicks.ContainsKey($q[0])) { throw "Duplicate middle set in $file" }
            $quicks[$q[0]] = $q
        }
        elseif ($line.StartsWith('ROUTE ')) {
            $v = ConvertFrom-Json -InputObject $line.Substring(6) -NoEnumerate
            if ($open.ContainsKey($v[0])) { throw "Duplicate route in $file" }
            $open[$v[0]] = $v
        }
        elseif ($line.StartsWith('ENDPLAY ')) {
            $e = ConvertFrom-Json -InputObject $line.Substring(8) -NoEnumerate
            $v = $open[$e[0]]
            if (!$v) { throw "Unmatched route in $file" }
            $open.Remove($e[0])
            $mask = $v[7] -ge 0
            $key = "$pair-$($v[3])-$($v[4])-$mask"
            if (!$routes.Contains($key)) {
                $routes[$key] = [pscustomobject]@{ Pair=$pair; Play=$v[3]; Pace=$v[4]; Mask=$mask;
                    Sets=0; SpikesByTarget=0; SpikesByOther=0; Screens=0; NearbyJump=0; SpikeTicks=0 }
            }
            $row = $routes[$key]
            $row.Sets++
            if ($e[3] -eq 3) {
                if ($e[4]) { $row.SpikesByTarget++; $row.SpikeTicks += $e[1] }
                else { $row.SpikesByOther++ }
            }
            if ($e[5] -ge 0) { $row.Screens++ }
            if ($e[6]) { $row.NearbyJump++ }
            if ($quicks.ContainsKey($e[0])) {
                $q = $quicks[$e[0]]
                $quicks.Remove($e[0])
                if ($q[1] -cne $v[3] -or $v[4] -cne 'quick') { throw "Mismatched quick in $file" }
                $hit = $e[3] -eq 3 -and $e[4]
                $shot = $shots[[long]($e[0] + $e[1])]
                if ($hit -and (!$shot -or $shot[2] -ne $v[6])) { throw "Missing middle spike in $file" }
                $middle.Add([pscustomobject]@{
                    Pair=$pair; Seed=$m.seed; Side=$v[1]; Play=$q[1]; SetTick=$q[0]
                    LeadTicks=$q[2]; MiddleHeight=$q[3]; SetterHeight=$q[4]; PlannedTicks=$q[5]
                    SpikeTicks=if ($hit) { $e[1] } else { $null }
                    Charge=if ($hit) { $shot[7] } else { $null }
                    Speed=if ($hit) { $shot[5] } else { $null }
                    FullSwing=$hit -and !$shot[9] -and $shot[11] -lt 0
                })
            }
        }
        elseif ($line.StartsWith('SECOND ')) {
            $s = ConvertFrom-Json -InputObject $line.Substring(7) -NoEnumerate
            if ($s[2] -and $s[3] -and $s[4] -lt 0 -and $s[5] -gt 0) {
                $group.Tips++
                $tips[$s[0]] = $true
            } else { $group.OtherSeconds++ }
        }
        elseif ($line.StartsWith('CROSSED ')) {
            $c = ConvertFrom-Json -InputObject $line.Substring(8) -NoEnumerate
            if ($tips.ContainsKey($c[0])) {
                $group.Crossed++
                $tips.Remove($c[0])
            }
        }
    }
    if ($open.Count -or $quicks.Count -or ($group.Sets - $starts) -ne $expected) { throw "Incomplete tracking in $file" }
}
[pscustomobject]@{
    Matches = @($matches.Values | Sort-Object Pair)
    Routes = @($routes.Values | Sort-Object Pair, Play, Pace, Mask)
    Middle = @($middle | Sort-Object Pair, Seed, SetTick)
}
