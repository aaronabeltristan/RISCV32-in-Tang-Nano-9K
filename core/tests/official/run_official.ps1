# run_official.ps1: runs all official riscv-tests (rv32ui, rv32um) on rv32_core,
# and logs the result.
# Usage (from the repository root):  .\core\tests\official\run_official.ps1
#        one test with a waveform:   .\core\tests\official\run_official.ps1 -Test add -Waves
#
# Log
#   records/official_results.csv  one row per test and run: time, run id,
#                                 commit, working-tree state, test, result,
#                                 cycles, instructions and lost-cycle counters
#   records/sim_results.csv       one summary row per run (same columns as
#                                 run_sim.ps1): Testbench = rv32_official_tb,
#                                 Total_Checks = tests run, Passed / Failed =
#                                 tests passed / failed, Summary = the totals
#   records/logs/*_official.log   every result line and the totals

param(
    [string] $Test = "",        # run only this test (name from tests.txt)
    [switch] $Waves             # dump wform/official.vcd and open GTKWave (needs -Test)
)

# Native tools write warnings to stderr; with "Stop", Windows PowerShell 5.1
# turns those into terminating errors. Exit codes are checked instead.
$ErrorActionPreference = "Continue"

$csvRuns  = "records/official_results.csv"
$csvSum   = "records/sim_results.csv"
$logDir   = "records/logs"
New-Item -ItemType Directory -Force -Path build   | Out-Null
New-Item -ItemType Directory -Force -Path wform   | Out-Null
New-Item -ItemType Directory -Force -Path $logDir | Out-Null

$stamp   = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
$runId   = Get-Date -Format "yyyyMMdd_HHmmss"
$logFile = Join-Path $logDir "${runId}_official.log"

# ---------- git state (see run_sim.ps1) ----------
$gitCommit = "UNKNOWN"
$gitState  = "UNKNOWN"
$g = git rev-parse --short HEAD 2>$null
if ($LASTEXITCODE -eq 0 -and $g) {
    $gitCommit = "$g".Trim()
    $changed = @(git status --porcelain --untracked-files=no 2>$null | Where-Object { $_ })
    if ($changed.Count -eq 0) { $gitState = "clean" }
    else                      { $gitState = "dirty ($($changed.Count) files)" }
}

function Add-CsvRow([string] $path, $row) {
    try {
        if (Test-Path $path) { $row | Export-Csv -Path $path -NoTypeInformation -Append -ErrorAction Stop }
        else                 { $row | Export-Csv -Path $path -NoTypeInformation -ErrorAction Stop }
    } catch {
        Write-Host "Could not write ${path}: $($_.Exception.Message)" -ForegroundColor Red
    }
}

# summary row with the same columns as run_sim.ps1
function Write-Summary([string] $compile, [string] $simStatus, [int] $total, [int] $failed,
                       [string] $result, [double] $duration, [string] $summary) {
    $row = [PSCustomObject]@{
        Timestamp      = $stamp
        Git_Commit     = $gitCommit
        Git_State      = $gitState
        Testbench      = "rv32_official_tb"
        Test           = $(if ($Test) { $Test } else { "all" })
        Output         = "official"
        Compile_Status = $compile
        Sim_Status     = $simStatus
        Total_Checks   = $total
        Passed_Checks  = [math]::Max(0, $total - $failed)
        Failed_Checks  = $failed
        Result         = $result
        Duration_s     = [math]::Round($duration, 3)
        Summary        = $summary
        Log_File       = $logFile
    }
    Add-CsvRow $csvSum $row
}

Set-Content -Path $logFile -Value "run_official  test=$(if ($Test) { $Test } else { 'all' })  $stamp  commit $gitCommit ($gitState)" -Encoding ASCII

# ---------- compile ----------
$files = Get-Content core/tests/official/rv32_official_tb.f | Where-Object { $_.Trim() }
$compileOut = @(& iverilog -g2012 -o build/official.vvp @files 2>&1 | ForEach-Object { "$_" })
if ($LASTEXITCODE -ne 0) {
    $compileText = $compileOut -join "`r`n"
    Write-Host $compileText -ForegroundColor Red
    Write-Host "COMPILE FAILED" -ForegroundColor Red
    Add-Content -Path $logFile -Value @("---- compile ----", $compileText) -Encoding ASCII
    Write-Summary "FAIL" "NOT RUN" 0 0 "FAIL" 0 $compileText
    exit 1
}
if ($compileOut.Count -gt 0) { Write-Host ($compileOut -join "`r`n") -ForegroundColor Yellow }   # warnings

# ---------- which tests ----------
if ($Test) { $tests = @($Test) } else { $tests = @(Get-Content core/tests/official/tests.txt | Where-Object { $_.Trim() }) }

$timer = [System.Diagnostics.Stopwatch]::StartNew()
$pass  = 0
$fail  = @()
$tot   = @{ cycles = 0; instr = 0; redirect = 0; loaduse = 0; hold = 0 }
foreach ($t in $tests) {
    $simArgs = @("-n", "build/official.vvp", "+TEST=$t")
    if ($Waves) { $simArgs += "+VCD" }
    $line = vvp @simArgs | Select-String "^(PASS|FAIL|TIMEOUT|FETCH)" | Select-Object -First 1
    $text = "$line".Trim()
    $c = @{ cycles = ""; instr = ""; redirect = ""; loaduse = ""; hold = "" }
    if ($text -match "^PASS") {
        Write-Host $text -ForegroundColor Green
        $pass++
        $res = "PASS"
        if ($text -match "\((\d+) cycles, (\d+) instr, (\d+) redirect, (\d+) load-use, (\d+) hold\)") {
            $c = @{ cycles = [int]$Matches[1]; instr = [int]$Matches[2]; redirect = [int]$Matches[3];
                    loaduse = [int]$Matches[4]; hold = [int]$Matches[5] }
            $tot.cycles   += $c.cycles
            $tot.instr    += $c.instr
            $tot.redirect += $c.redirect
            $tot.loaduse  += $c.loaduse
            $tot.hold     += $c.hold
        }
    } else {
        if ($text) { Write-Host $text -ForegroundColor Red; $res = ($text -split '\s+')[0] }
        else       { $text = "NO RESULT $t"; Write-Host $text -ForegroundColor Red; $res = "NO RESULT" }
        $fail += $t
    }
    Add-Content -Path $logFile -Value $text -Encoding ASCII
    Add-CsvRow $csvRuns ([PSCustomObject]@{
        Timestamp  = $stamp
        Run_Id     = $runId
        Git_Commit = $gitCommit
        Git_State  = $gitState
        Test       = $t
        Result     = $res
        Cycles     = $c.cycles
        Instr      = $c.instr
        Redirect   = $c.redirect
        Load_Use   = $c.loaduse
        Hold       = $c.hold
        Line       = $text
    })
}
$timer.Stop()

# ---------- totals ----------
$lines = @("", "$pass / $($tests.Count) passed")
$summary = "$pass / $($tests.Count) passed"
if ($tot.instr -gt 0) {
    $lost  = $tot.cycles - $tot.instr
    $redir = 3 * $tot.redirect
    $other = $lost - $redir - $tot.loaduse - $tot.hold
    $l1 = "Passed tests: {0} cycles, {1} instr, CPI {2:N3}" -f $tot.cycles, $tot.instr, ($tot.cycles / $tot.instr)
    $l2 = "Lost cycles {0}: redirects {1} x 3 = {2}, load-use {3}, mul/div hold {4}, other {5} (pipeline fill / end)" -f $lost, $tot.redirect, $redir, $tot.loaduse, $tot.hold, $other
    $lines += @($l1, $l2)
    $summary += "; " + $l1 + "; " + $l2
}
if ($fail.Count -gt 0) {
    $lines += "Failed: $($fail -join ', ')"
    $summary += "; Failed: $($fail -join ', ')"
}
foreach ($l in $lines) {
    if ($l -like "Failed:*") { Write-Host $l -ForegroundColor Red } else { Write-Host $l }
}
Add-Content -Path $logFile -Value $lines -Encoding ASCII

$result = $(if ($fail.Count -gt 0) { "FAIL" } else { "PASS" })
Write-Summary "PASS" $result $tests.Count $fail.Count $result $timer.Elapsed.TotalSeconds $summary
Write-Host "Results recorded: $csvRuns, $csvSum (log: $logFile)" -ForegroundColor Cyan

if ($Waves -and $Test) { Start-Process gtkwave "wform/official.vcd" }
if ($fail.Count -gt 0) { exit 1 } else { exit 0 }
