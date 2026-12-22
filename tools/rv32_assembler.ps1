# rv32_assembler.ps1: assembles an RV32I program with the GNU RISC-V toolchain
# into a $readmemh file for instruction_memory (one 32-bit word per line).
# Usage: .\tools\rv32_assembler.ps1 program\program7.S
#        .\tools\rv32_assembler.ps1 program\program7.S -Output program\test.hex
#        .\tools\rv32_assembler.ps1 program\program7.S -Prefix riscv-none-elf-
#        .\tools\rv32_assembler.ps1 program\program8.S -March rv32im
#
# Steps: as (-March, default rv32im; no relaxation) -> ld (code at 0x0000) -> objcopy (.text
# as binary) -> words, each with its address and disassembly as a comment:
#   800002B7 // 000: _start: lui x5, 0x80000
# Line endings CRLF, ASCII. Intermediate files go to build/asm/.
#
# Notes:
#   - The source is passed straight to the assembler, not through the C
#     preprocessor: '#' starts a comment, #define / #include do not work.
#   - Instruction memory is 1K x 32 (4 KB) by default; pass -ImemWords 8192
#     for a 32 KB build (IMEM_WORDS in the RTL). Loads cannot read it (Harvard),
#     so .data / .rodata are not loaded: the script stops if they are used.

param(
    # Assembly source (.S or .s)
    [Parameter(Mandatory=$true)]
    [string]
    $Source,

    # Output hex file, defaults to the source name with .hex
    [string]
    $Output = "",

    # Toolchain prefix; empty = try riscv-none-elf-, riscv64-unknown-elf-, riscv32-unknown-elf-
    [string]
    $Prefix = "",

    # ISA for the assembler: rv32im = base + multiply / divide (the core
    # implements all of RV32M)
    [string]
    $March = "rv32im",

    # Instruction memory size in words
    [int]
    $ImemWords = 1024
)

$ErrorActionPreference = "Stop"

# Runs a toolchain program, stops on a non-zero exit code
function Invoke-Tool {
    param([string]$Exe, [string[]]$ToolArgs)
    & $Exe @ToolArgs
    if ($LASTEXITCODE -ne 0) {
        Write-Host "$Exe failed (exit $LASTEXITCODE)" -ForegroundColor Red
        exit 1
    }
}

try {
    # Source
    if (-not (Test-Path $Source)) {
        Write-Host "Source Not Found: $Source. Verify and Enter Again." -ForegroundColor Red
        exit 1
    }
    $src = (Resolve-Path $Source).Path
    $name = [System.IO.Path]::GetFileNameWithoutExtension($src)
    if (-not $Output) {
        $Output = Join-Path (Split-Path $src) "$name.hex"
    }
    Write-Host "Source Found: $Source" -ForegroundColor Green

    # Toolchain
    $candidates = if ($Prefix) { @($Prefix) } else { @("riscv-none-elf-", "riscv64-unknown-elf-", "riscv32-unknown-elf-") }
    $tc = $null
    foreach ($p in $candidates) {
        if (Get-Command "${p}as" -ErrorAction SilentlyContinue) { $tc = $p; break }
    }
    if (-not $tc) {
        Write-Host "GNU RISC-V toolchain Not Found on PATH (tried: $($candidates -join ', ')). Install it or pass -Prefix." -ForegroundColor Red
        exit 1
    }
    Write-Host "Toolchain Found: ${tc}as ($((Get-Command "${tc}as").Source))" -ForegroundColor Green

    # Intermediate files
    $dir = Join-Path (Split-Path $PSScriptRoot -Parent) "build/asm"
    New-Item -ItemType Directory -Force -Path $dir | Out-Null
    $obj = Join-Path $dir "$name.o"
    $elf = Join-Path $dir "$name.elf"
    $bin = Join-Path $dir "$name.bin"
    $lst = Join-Path $dir "$name.lst"

    # Assemble and link: RV32I only, no relaxation (addresses stay as written), code at 0
    Invoke-Tool "${tc}as" @("-march=$March", "-mabi=ilp32", "-mno-relax", "-o", $obj, $src)
    Invoke-Tool "${tc}ld" @("-m", "elf32lriscv", "--no-relax", "-Ttext=0", "-e", "_start", "-o", $elf, $obj)

    # Only .text can be loaded
    $sections = & "${tc}objdump" -h $elf
    foreach ($line in $sections) {
        if ($line -match '^\s*\d+\s+(\.s?data\S*|\.rodata\S*|\.bss\S*)\s+([0-9a-fA-F]+)') {
            if ([Convert]::ToInt64($Matches[2], 16) -gt 0) {
                Write-Host "Section $($Matches[1]) is not empty: instruction memory cannot be read by loads; put data in RAM with stores." -ForegroundColor Red
                exit 1
            }
        }
    }

    Invoke-Tool "${tc}objcopy" @("-O", "binary", "-j", ".text", $elf, $bin)

    # Disassembly for the comments: x-register names (numeric), real instructions (no-aliases)
    $dis = & "${tc}objdump" -d -M numeric,no-aliases $elf
    $dis | Set-Content -Path $lst -Encoding ascii
    $text = @{}         # address -> "label: instruction"
    $label = ""
    foreach ($line in $dis) {
        if ($line -match '^([0-9a-f]+) <([^>]+)>:') {
            $label = $Matches[2]
        }
        elseif ($line -match '^\s*([0-9a-f]+):\s+[0-9a-f]{8}\s+(.+)$') {
            $addr = [Convert]::ToInt64($Matches[1], 16)
            $ins = ($Matches[2] -replace '\s+', ' ').Trim() -replace ',', ', '
            # objdump's '# value <symbol+offset>' note: keep the value, drop the symbol
            # (branch / jump targets keep their <label>: they are not after '#')
            $ins = $ins -replace '(#\s*[0-9a-f]+)\s*<[^>]*>', '$1'
            $text[$addr] = if ($label) { "${label}: $ins" } else { $ins }
            $label = ""
        }
    }

    # Words, little-endian
    $bytes = [System.IO.File]::ReadAllBytes($bin)
    if ($bytes.Length % 4 -ne 0) {
        [Array]::Resize([ref]$bytes, $bytes.Length + 4 - $bytes.Length % 4)     # pad with zeros
    }
    $words = $bytes.Length / 4
    if ($words -gt $ImemWords) {
        Write-Host "Program is $words words; instruction memory holds $ImemWords." -ForegroundColor Red
        exit 1
    }

    $out = New-Object System.Collections.Generic.List[string]
    for ($i = 0; $i -lt $words; $i++) {
        $w = [BitConverter]::ToUInt32($bytes, $i * 4)
        $a = $i * 4
        $c = if ($text.ContainsKey([int64]$a)) { $text[[int64]$a] } else { "" }
        $out.Add(("{0:X8} // {1:x3}: {2}" -f $w, $a, $c).TrimEnd())
    }
    $outPath = if ([System.IO.Path]::IsPathRooted($Output)) { $Output } else { Join-Path (Get-Location) $Output }
    [System.IO.File]::WriteAllText($outPath, (($out -join "`r`n") + "`r`n"), [System.Text.Encoding]::ASCII)

    Write-Host ("Hex Written: {0} ({1} words, {2:N1}% of instruction memory)" -f $Output, $words, (100.0 * $words / $ImemWords)) -ForegroundColor Green
    Write-Host "Listing: $lst" -ForegroundColor Cyan
}
catch {
    Write-Host "Error: $_" -ForegroundColor Red
    exit 1
}