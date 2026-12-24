# run_sim.ps1: compiles and runs one testbench, and logs the result
#
# Usage (from the repository root). Finds the testbench in core/sim, memory/sim or bus/sim.
#   .\tools\run_sim.ps1 regfile_tb
#   .\tools\run_sim.ps1 rv32_core_tb -Waves
#   .\tools\run_sim.ps1 rv32_core_tb -Output core_test
#
# Log
#   records/sim_results.csv   one row per run: time, commit, whether the
#                             working tree had uncommitted changes to tracked
#                             files, testbench, TEST number (if the testbench
#                             has "localparam int TEST"), compile and run
#                             status, checks, result, duration, the summary
#                             lines and the path of the full log
#   records/logs/*.log        full compiler and simulator output of each run
#
# Result: PASS only if the testbench prints its summary with 0 errors and vvp
# exits with 0. Recognised summaries:
#   PASS: <n> checks, 0 errors
#   FAIL: <e> errors in <n> checks
#   <name>: <n> checks, <e> errors      (mdu_div_tb, mdu_mul_tb)

param(
    # Testbench name (<folder>/sim/<name>.sv, file list <folder>/sim/<name>.f)
    [Parameter(Mandatory=$true)]
    [string] $Testbench,

    # Output file name, defaults to the testbench name
    [string] $Output = $Testbench,

    # Waveform
    [switch] $Waves
)

# Native tools write warnings to stderr; with "Stop", Windows PowerShell 5.1
# turns those into terminating errors. Exit codes are checked instead.
$ErrorActionPreference = "Continue"

$csv    = "records/sim_results.csv"
$logDir = "records/logs"
New-Item -ItemType Directory -Force -Path build   | Out-Null
New-Item -ItemType Directory -Force -Path wform   | Out-Null
New-Item -ItemType Directory -Force -Path $logDir | Out-Null

$stamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"

# ---------- git state ----------
# Git_State counts tracked files with uncommitted changes, so a run on a
# modified tree is not mistaken for a run of the commit itself. Untracked
# files (new programs, records/) are not counted.
$gitCommit = "UNKNOWN"
$gitState  = "UNKNOWN"
$g = git rev-parse --short HEAD 2>$null
if ($LASTEXITCODE -eq 0 -and $g) {
    $gitCommit = "$g".Trim()
    $changed = @(git status --porcelain --untracked-files=no 2>$null | Where-Object { $_ })
    if ($changed.Count -eq 0) { $gitState = "clean" }
    else                      { $gitState = "dirty ($($changed.Count) files)" }
}

# ---------- testbench and TEST number ----------
$part = @("core", "memory", "bus" | Where-Object { Test-Path "$_/sim/${Testbench}.sv" })
$tb = "$part/sim/${Testbench}.sv"
if (-not $part) {
    Write-Host "Testbench Not Found: ${Testbench}.sv in core/sim, memory/sim or bus/sim" -ForegroundColor Red
    exit 1
}
Write-Host "Testbench Found: $tb" -ForegroundColor Green

$testNo = ""
$m = Select-String -Path $tb -Pattern '^\s*localparam\s+int\s+TEST\s*=\s*(\d+)' | Select-Object -First 1
if ($m) { $testNo = $m.Matches[0].Groups[1].Value }

$logName = "{0}_{1}{2}.log" -f (Get-Date -Format "yyyyMMdd_HHmmss"), $Testbench, $(if ($testNo) { "_t$testNo" } else { "" })
$logFile = Join-Path $logDir $logName

# one CSV row (the same columns as run_official.ps1 writes)
function Write-SimResult {
    param(
        [string] $CompileStatus,
        [string] $SimStatus,
        [int]    $TotalChecks,
        [int]    $Errors,
        [string] $Result,
        [double] $Duration,
        [string] $Summary
    )
    $passed = $TotalChecks - $Errors
    if ($passed -lt 0) { $passed = 0 }
    if ($Summary.Length -gt 2000) { $Summary = $Summary.Substring(0, 2000) + " ..." }
    $entry = [PSCustomObject]@{
        Timestamp      = $stamp
        Git_Commit     = $gitCommit
        Git_State      = $gitState
        Testbench      = $Testbench
        Test           = $testNo
        Output         = $Output
        Compile_Status = $CompileStatus
        Sim_Status     = $SimStatus
        Total_Checks   = $TotalChecks
        Passed_Checks  = $passed
        Failed_Checks  = $Errors
        Result         = $Result
        Duration_s     = [math]::Round($Duration, 3)
        Summary        = $Summary
        Log_File       = $logFile
    }
    try {
        if (Test-Path $csv) { $entry | Export-Csv -Path $csv -NoTypeInformation -Append -ErrorAction Stop }
        else                { $entry | Export-Csv -Path $csv -NoTypeInformation -ErrorAction Stop }
        Write-Host "Result recorded: $csv (log: $logFile)" -ForegroundColor Cyan
    } catch {
        Write-Host "Could not write ${csv}: $($_.Exception.Message)" -ForegroundColor Red
    }
}

# ---------- file list ----------
$flist = "$part/sim/${Testbench}.f"
if (Test-Path $flist) {
    $files = @(Get-Content $flist | Where-Object { $_.Trim() -and -not $_.Trim().StartsWith('#') })
} else {
    $module  = $Testbench -replace '_tb$', ''
    $rtlFile = Get-ChildItem -Path "$part/rtl" -Recurse -Filter "$module.sv" | Select-Object -First 1
    if (-not $rtlFile) {
        Write-Host "No $flist and no $part/rtl/**/$module.sv found" -ForegroundColor Red
        exit 1
    }
    $files = @($tb, $rtlFile.FullName)
    Write-Host "No file list; using $tb + $($rtlFile.Name)" -ForegroundColor Yellow
}
Write-Host "Using $($files.Count) files:" -ForegroundColor Blue
$files | ForEach-Object { Write-Host "  - $(Split-Path $_ -Leaf)" -ForegroundColor Blue }

# ---------- compile ----------
$out = "build/${Output}.vvp"
Write-Host "Compiling for simulation -> $out" -ForegroundColor Green
$compileOut  = @(& iverilog -g2012 -o $out @files 2>&1 | ForEach-Object { "$_" })
$compileExit = $LASTEXITCODE
$compileText = ($compileOut -join "`r`n")
$header = "run_sim $Testbench  TEST=$testNo  $stamp  commit $gitCommit ($gitState)"
Set-Content -Path $logFile -Value @($header, "---- compile ----", $compileText) -Encoding ASCII

if ($compileExit -ne 0) {
    Write-Host $compileText -ForegroundColor Red
    Write-Host "COMPILE FAILED" -ForegroundColor Red
    Write-SimResult -CompileStatus "FAIL" -SimStatus "NOT RUN" -TotalChecks 0 -Errors 0 `
                    -Result "FAIL" -Duration 0 -Summary $compileText
    exit 1
}
if ($compileText) { Write-Host $compileText -ForegroundColor Yellow }   # warnings
Write-Host "COMPILE PASSED" -ForegroundColor Green

# ---------- run (output shown live and kept) ----------
Write-Host "Running simulation..." -ForegroundColor Green
$timer  = [System.Diagnostics.Stopwatch]::StartNew()
$simOut = New-Object System.Collections.Generic.List[string]
& vvp -n $out 2>&1 | ForEach-Object {
    $l = "$_"
    $simOut.Add($l)
    Write-Host $l
}
$simExit = $LASTEXITCODE
$timer.Stop()
Add-Content -Path $logFile -Value @("---- simulation (vvp exit $simExit) ----") -Encoding ASCII
Add-Content -Path $logFile -Value $simOut -Encoding ASCII
$simText = ($simOut -join "`n")

# ---------- summary ----------
$totalChecks  = 0
$errors       = 0
$summaryFound = $false
if ($simText -match '(?m)^PASS:\s*(\d+)\s+checks,\s*(\d+)\s+errors\s*$') {
    $totalChecks = [int]$Matches[1]; $errors = [int]$Matches[2]; $summaryFound = $true
} elseif ($simText -match '(?m)^FAIL:\s*(\d+)\s+errors\s+in\s+(\d+)\s+checks\s*$') {
    $errors = [int]$Matches[1]; $totalChecks = [int]$Matches[2]; $summaryFound = $true
} elseif ($simText -match '(?m)^\w+:\s*(\d+)\s+checks,\s*(\d+)\s+errors\s*$') {
    $totalChecks = [int]$Matches[1]; $errors = [int]$Matches[2]; $summaryFound = $true
}

if (-not $summaryFound) {
    $simStatus = "NO SUMMARY"; $result = "FAIL"
    Write-Host "WARNING: No recognized testbench summary found." -ForegroundColor Yellow
} elseif ($simExit -ne 0) {
    $simStatus = "FAIL"; $result = "FAIL"
} elseif ($errors -gt 0) {
    $simStatus = "FAIL"; $result = "FAIL"
} else {
    $simStatus = "PASS"; $result = "PASS"
}
$passedChecks = [math]::Max(0, $totalChecks - $errors)

# lines worth keeping in the CSV: results, errors, notes
$summary = ($simOut | Where-Object { $_ -match '^(PASS|FAIL|ERROR|INFO|NOTE|WARNING|TIMEOUT|test \d+ done|\w+: \d+ checks)' }) -join " | "

Write-Host ""
Write-Host "========== SIMULATION SUMMARY ==========" -ForegroundColor Cyan
Write-Host "Testbench       : $Testbench$(if ($testNo) { "  (TEST $testNo)" })"
Write-Host "Git Commit      : $gitCommit ($gitState)"
Write-Host "Total Checks    : $totalChecks"
Write-Host "Passed Checks   : $passedChecks"
Write-Host "Failed Checks   : $errors"
Write-Host "Duration        : $([math]::Round($timer.Elapsed.TotalSeconds, 3)) s"
if ($result -eq "PASS") { Write-Host "Result          : PASS" -ForegroundColor Green }
else                    { Write-Host "Result          : FAIL" -ForegroundColor Red }
Write-Host "========================================" -ForegroundColor Cyan

if ($Waves) {
    $vcd = "wform/${Testbench}.vcd"
    if (Test-Path $vcd) { Start-Process gtkwave $vcd }
    else { Write-Host "No waveform at $vcd (check `$dumpfile in the testbench)" -ForegroundColor Yellow }
}

Write-SimResult -CompileStatus "PASS" -SimStatus $simStatus -TotalChecks $totalChecks -Errors $errors `
                -Result $result -Duration $timer.Elapsed.TotalSeconds -Summary $summary

if ($result -eq "FAIL") {
    Write-Host "SIM FAILED" -ForegroundColor Red
    exit 1
}
Write-Host "SIM PASSED" -ForegroundColor Green
exit 0
