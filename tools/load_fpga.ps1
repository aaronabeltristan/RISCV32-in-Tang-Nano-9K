# load_fpga.ps1: loads the bitstream into the Tang Nano 9K with openFPGALoader
# Usage: .\tools\load_fpga.ps1              (SRAM, lost at power-off)
#        .\tools\load_fpga.ps1 -Flash       (internal flash, kept at power-off)
#        .\tools\load_fpga.ps1 -Detect      (only check that the board answers)
# Another file, path from the repository root:
#        .\tools\load_fpga.ps1 fpga\led_test\led_program7.fs
# Close the Gowin Programmer and anything using the board's COM port first:
# the debugger's JTAG does not work while its UART is in use.

param(
    # Bitstream from Gowin place and route
    [string]
    $Bitstream = "fpga/RISCV/RISCV.fs",

    # Write the internal flash instead of SRAM
    [switch] $Flash,

    # Only detect the FPGA, do not program
    [switch] $Detect,

    # openFPGALoader board name
    [string]
    $Board = "tangnano9k",

    # OSS CAD Suite install folder, used when openFPGALoader is not on PATH
    [string]
    $OssCadSuite = "C:\oss-cad-suite"
)

$ErrorActionPreference = "Stop"
Push-Location (Split-Path $PSScriptRoot -Parent)

try {
    # openFPGALoader: PATH first, then the OSS CAD Suite folder
    if (-not (Get-Command openFPGALoader -ErrorAction SilentlyContinue)) {
        $ossBin = Join-Path $OssCadSuite "bin"
        if (Test-Path (Join-Path $ossBin "openFPGALoader.exe")) {
            # Same as environment.bat: bin and lib on PATH (DLLs), this session only
            $env:PATH = "$ossBin;$(Join-Path $OssCadSuite 'lib');$env:PATH"
        }
        else {
            Write-Host "openFPGALoader Not Found on PATH or in $ossBin." -ForegroundColor Red
            exit 1
        }
    }
    Write-Host "openFPGALoader Found: $((Get-Command openFPGALoader).Source)" -ForegroundColor Green

    # Detect only
    if ($Detect) {
        & openFPGALoader -b $Board --detect
        if ($LASTEXITCODE -ne 0) {
            Write-Host "Detect Failed (exit $LASTEXITCODE)" -ForegroundColor Red
            exit $LASTEXITCODE
        }
        Write-Host "Board Detected" -ForegroundColor Green
        exit 0
    }

    # Bitstream
    if (-not (Test-Path $Bitstream)) {
        Write-Host "Bitstream Not Found: $Bitstream. Run place and route in the Gowin IDE first." -ForegroundColor Red
        exit 1
    }
    $fs = Get-Item $Bitstream
    Write-Host "Bitstream Found: $Bitstream ($($fs.LastWriteTime))" -ForegroundColor Green

    # Stale check: RTL or constraints newer than the bitstream
    $newer = Get-ChildItem -Path core/rtl, memory/rtl -Recurse -File -ErrorAction SilentlyContinue |
             Where-Object { $_.LastWriteTime -gt $fs.LastWriteTime }
    if ($newer) {
        Write-Host "Warning: $($newer.Count) source file(s) are newer than the bitstream, for example:" -ForegroundColor Yellow
        $newer | Select-Object -First 5 | ForEach-Object { Write-Host "  $($_.FullName)" -ForegroundColor Yellow }
        Write-Host "Rebuild in the Gowin IDE if those changes should be on the board." -ForegroundColor Yellow
    }

    # Program
    $loaderArgs = @("-b", $Board)
    if ($Flash) {
        $loaderArgs += "-f"
        Write-Host "Target: internal flash (kept at power-off)" -ForegroundColor Cyan
    }
    else {
        Write-Host "Target: SRAM (lost at power-off)" -ForegroundColor Cyan
    }
    $loaderArgs += $fs.FullName

    $timer = [System.Diagnostics.Stopwatch]::StartNew()
    & openFPGALoader @loaderArgs
    $timer.Stop()

    if ($LASTEXITCODE -ne 0) {
        Write-Host "Programming Failed (exit $LASTEXITCODE). Check: Gowin Programmer closed, COM port closed, .\tools\load_fpga.ps1 -Detect" -ForegroundColor Red
        exit $LASTEXITCODE
    }
    Write-Host ("Programming Done in {0:N1} s" -f $timer.Elapsed.TotalSeconds) -ForegroundColor Green
}
finally {
    Pop-Location
}
