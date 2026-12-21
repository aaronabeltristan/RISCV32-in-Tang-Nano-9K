# run_official.ps1: runs all official riscv-tests (rv32ui) on rv32_core.
# Usage (from the project root):  .\tests\official\run_official.ps1
#        one test with a waveform:   .\tests\official\run_official.ps1 -Test add -Waves

param(
    [string] $Test = "",        # run only this test (name from tests.txt)
    [switch] $Waves             # dump wform/official.vcd and open GTKWave (needs -Test)
)

New-Item -ItemType Directory -Force -Path build | Out-Null
New-Item -ItemType Directory -Force -Path wform | Out-Null

# Compile
$files = Get-Content core/tests/official/rv32_official_tb.f | Where-Object { $_.Trim() }
iverilog -g2012 -o build/official.vvp @files
if ($LASTEXITCODE -ne 0) {
    Write-Host "COMPILE FAILED" -ForegroundColor Red
    exit 1
}

# Which tests
if ($Test) { $tests = @($Test) } else { $tests = Get-Content core/tests/official/tests.txt | Where-Object { $_.Trim() } }

$pass = 0
$fail = @()
$tot = @{ cycles = 0; instr = 0; redirect = 0; loaduse = 0; hold = 0 }
foreach ($t in $tests) {
    $simArgs = @("-n", "build/official.vvp", "+TEST=$t")
    if ($Waves) { $simArgs += "+VCD" }
    $line = vvp @simArgs | Select-String "^(PASS|FAIL|TIMEOUT)"
    if ("$line" -match "^PASS") {
        Write-Host $line -ForegroundColor Green
        $pass++
        if ("$line" -match "\((\d+) cycles, (\d+) instr, (\d+) redirect, (\d+) load-use, (\d+) hold\)") {
            $tot.cycles   += [int]$Matches[1]
            $tot.instr    += [int]$Matches[2]
            $tot.redirect += [int]$Matches[3]
            $tot.loaduse  += [int]$Matches[4]
            $tot.hold     += [int]$Matches[5]
        }
    } else {
        if ($line) { Write-Host $line -ForegroundColor Red } else { Write-Host "NO RESULT $t" -ForegroundColor Red }
        $fail += $t
    }
}

Write-Host ""
Write-Host "$pass / $($tests.Count) passed"
if ($tot.instr -gt 0) {
    $lost  = $tot.cycles - $tot.instr
    $redir = 3 * $tot.redirect
    $other = $lost - $redir - $tot.loaduse - $tot.hold
    Write-Host ("Passed tests: {0} cycles, {1} instr, CPI {2:N3}" -f $tot.cycles, $tot.instr, ($tot.cycles / $tot.instr))
    Write-Host ("Lost cycles {0}: redirects {1} x 3 = {2}, load-use {3}, mul/div hold {4}, other {5} (pipeline fill / end)" -f $lost, $tot.redirect, $redir, $tot.loaduse, $tot.hold, $other)
}
if ($fail.Count -gt 0) {
    Write-Host "Failed: $($fail -join ', ')" -ForegroundColor Red
}
if ($Waves -and $Test) { Start-Process gtkwave "wform/official.vcd" }
if ($fail.Count -gt 0) { exit 1 } else { exit 0 }
