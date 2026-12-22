# check_core.ps1: compiles core/rtl on its own with Icarus Verilog, to prove
# that the core uses no file from outside core/rtl.
# Usage (from the repository root): .\tools\check_core.ps1

Push-Location (Split-Path $PSScriptRoot -Parent)
New-Item -ItemType Directory -Force -Path build | Out-Null
$files = @(Get-ChildItem -Path core/rtl -Recurse -Filter *.sv | ForEach-Object { $_.FullName })
$log   = iverilog -g2012 -o build/check.vvp -s rv32_core @files 2>&1
$ok    = ($LASTEXITCODE -eq 0)
Pop-Location
if ($ok) { Write-Host "core: OK ($($files.Count) files)" -ForegroundColor Green }
else {
    Write-Host "core: FAILED" -ForegroundColor Red
    $log | Select-String "error" | Select-Object -First 5 | ForEach-Object { Write-Host "  $_" }
    exit 1
}
