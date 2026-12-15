# run_official.ps1: runs all official riscv-tests (rv32ui) on rv32i_core.
# Usage (from the RISCV32I folder):  .\tests\official\run_official.ps1
#        one test with a waveform:   .\tests\official\run_official.ps1 -Test add -Waves

param(
    [string] $Test = "",        # run only this test (name from tests.txt)
    [switch] $Waves             # dump wform/official.vcd and open GTKWave (needs -Test)
)

New-Item -ItemType Directory -Force -Path build | Out-Null
New-Item -ItemType Directory -Force -Path wform | Out-Null

# Compile
$files = Get-Content core/tests/official/rv32i_official_tb.f | Where-Object { $_.Trim() }
iverilog -g2012 -o build/official.vvp @files
if ($LASTEXITCODE -ne 0) {
    Write-Host "COMPILE FAILED" -ForegroundColor Red
    exit 1
}

# Which tests
if ($Test) { $tests = @($Test) } else { $tests = Get-Content core/tests/official/tests.txt | Where-Object { $_.Trim() } }

$pass = 0
$fail = @()
foreach ($t in $tests) {
    $simArgs = @("-n", "build/official.vvp", "+TEST=$t")
    if ($Waves) { $simArgs += "+VCD" }
    $line = vvp @simArgs | Select-String "^(PASS|FAIL|TIMEOUT)"
    if ("$line" -match "^PASS") {
        Write-Host $line -ForegroundColor Green
        $pass++
    } else {
        if ($line) { Write-Host $line -ForegroundColor Red } else { Write-Host "NO RESULT $t" -ForegroundColor Red }
        $fail += $t
    }
}

Write-Host ""
Write-Host "$pass / $($tests.Count) passed"
if ($fail.Count -gt 0) {
    Write-Host "Failed: $($fail -join ', ')" -ForegroundColor Red
}
if ($Waves -and $Test) { Start-Process gtkwave "wform/official.vcd" }
if ($fail.Count -gt 0) { exit 1 } else { exit 0 }
