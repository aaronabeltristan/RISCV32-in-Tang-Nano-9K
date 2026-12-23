# split_hex.ps1: splits a program into the four files that main_memory loads,
# one per byte.
# Usage: .\tools\split_hex.ps1 program\program11.hex
#        .\tools\split_hex.ps1 program\program11.hex -OutDir build -Words 2048
#
# Input : one 32-bit word per line, as rv32_assembler.ps1 writes it
#         00000E13 // 000: _start: addi x28, x0, 0
# Output: build/program11_byte0.hex (bits 7:0) .. build/program11_byte3.hex
#         (bits 31:24), one byte per line. They always fill the whole memory:
#         the words after the program are 00.

param(
    # Program, one 32-bit word per line
    [Parameter(Mandatory=$true)]
    [string]
    $Source,

    # Folder of the four files
    [string]
    $OutDir = "build",

    # Memory size in words (WORDS of main_memory)
    [int]
    $Words = 2048,

    # Largest program in words: the code region 0x0000-0x0FFF
    [int]
    $CodeWords = 1024
)

$ErrorActionPreference = "Stop"

try {
    if (-not (Test-Path $Source)) {
        Write-Host "Source Not Found: $Source" -ForegroundColor Red
        exit 1
    }

    # Read the words: comments and empty lines are skipped, anything else is an error
    $code = New-Object System.Collections.Generic.List[uint32]
    $n = 0
    foreach ($line in [System.IO.File]::ReadAllLines((Resolve-Path $Source).Path)) {
        $n++
        $t = ($line -replace '//.*$', '').Trim()
        if (-not $t) { continue }
        if ($t -notmatch '^[0-9a-fA-F]{8}$') {
            Write-Host "Line ${n}: '$t' is not a 32-bit hex word." -ForegroundColor Red
            exit 1
        }
        $code.Add([Convert]::ToUInt32($t, 16))
    }
    if ($code.Count -eq 0) {
        Write-Host "No words in $Source" -ForegroundColor Red
        exit 1
    }
    if ($code.Count -gt $CodeWords -or $code.Count -gt $Words) {
        Write-Host "Program is $($code.Count) words; the code region holds $CodeWords, the memory $Words." -ForegroundColor Red
        exit 1
    }

    # Write one file per byte
    New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
    $dir  = (Resolve-Path $OutDir).Path
    $name = [System.IO.Path]::GetFileNameWithoutExtension($Source)
    for ($b = 0; $b -lt 4; $b++) {
        $text = New-Object System.Text.StringBuilder
        for ($i = 0; $i -lt $Words; $i++) {
            $w = if ($i -lt $code.Count) { $code[$i] } else { [uint32]0 }
            [void]$text.Append((($w -shr (8 * $b)) -band 0xFF).ToString("X2")).Append("`n")
        }
        [System.IO.File]::WriteAllText((Join-Path $dir "${name}_byte$b.hex"), $text.ToString(), [System.Text.Encoding]::ASCII)
    }
    Write-Host "Written: $OutDir/${name}_byte0.hex .. _byte3.hex ($($code.Count) words of code)" -ForegroundColor Green
}
catch {
    Write-Host "Error: $_" -ForegroundColor Red
    exit 1
}
