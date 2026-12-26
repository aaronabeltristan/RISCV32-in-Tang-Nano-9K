# run_performance.ps1: runs the programs in programs.txt on rv32_core and
# prints, in percent of all cycles, where the cycles go.
# Usage (from the repository root):  .\core\tests\performance\run_performance.ps1
#        one program:                .\core\tests\performance\run_performance.ps1 -Program crc32
# The exact counts go to build/performance_results.csv.

param([string] $Program = "")

$ErrorActionPreference = "Continue"
$dir = "core/tests/performance"
New-Item -ItemType Directory -Force -Path build | Out-Null

$files = Get-Content "$dir/rv32_performance_tb.f" | Where-Object { $_.Trim() }
$out = @(& iverilog -g2012 -o build/performance.vvp @files 2>&1 | ForEach-Object { "$_" })
if ($LASTEXITCODE -ne 0) { Write-Host ($out -join "`r`n") -ForegroundColor Red; exit 1 }

if ($Program) { $programs = @($Program) } else { $programs = @(Get-Content "$dir/programs.txt" | Where-Object { $_.Trim() }) }

$rows = @()
$bad  = 0
Write-Host ("{0,-10} {1,9} {2,9} {3,6} {4,7} {5,7} {6,7} {7,7}" -f "program", "cycles", "instr", "CPI", "jump %", "wait %", "mul %", "div %")
foreach ($p in $programs) {
    $line = "$(vvp -n build/performance.vvp "+PROGRAM=$p" | Select-String '^(PASS|FAIL|TIMEOUT)' | Select-Object -First 1)".Trim()
    $n = [ordered]@{ Program = $p; Result = $(if ($line) { ($line -split '\s+')[0] } else { "NO RESULT" }) }
    foreach ($m in [regex]::Matches($line, '(\w+)=(-?\d+)')) { $n[$m.Groups[1].Value] = [int64] $m.Groups[2].Value }
    if ($n.Result -ne "PASS" -or $n.other -ne 0) { $bad++; Write-Host "$p $line" -ForegroundColor Red; continue }
    $c = $n.cycles
    $wait = $n.word + $n.sub + $n.shift + $n.slt + $n.waitmul + $n.waitdiv
    Write-Host ("{0,-10} {1,9} {2,9} {3,6:N3} {4,7:N1} {5,7:N1} {6,7:N1} {7,7:N1}" -f $p, $c, $n.instr, ($c / $n.instr),
                (300 * $n.jumps / $c), (100 * $wait / $c), (100 * $n.mul / $c), (100 * $n.div / $c))
    $rows += [PSCustomObject] $n
}
if ($rows.Count -gt 0) { $rows | Export-Csv -Path build/performance_results.csv -NoTypeInformation }
if ($bad -gt 0) { Write-Host "$bad program(s) failed" -ForegroundColor Red; exit 1 }
Write-Host "$($programs.Count) / $($programs.Count) programs correct, every lost cycle has a cause" -ForegroundColor Green
exit 0
