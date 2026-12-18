# SPDX-License-Identifier: GPL-2.0-only
param(
    [Parameter(Mandatory = $true)][string]$InputElf,
    [Parameter(Mandatory = $true)][string]$BridgeBlob,
    [Parameter(Mandatory = $true)][string]$OutputElf
)

$ErrorActionPreference = 'Stop'

$elf = [System.IO.File]::ReadAllBytes((Resolve-Path -LiteralPath $InputElf))
$bridge = [System.IO.File]::ReadAllBytes((Resolve-Path -LiteralPath $BridgeBlob))

$blobOffset = 0x1d7e0
$blobLength = 0x1d0
$lengthWordOffset = $blobOffset + $blobLength

if ($bridge.Length -ne $blobLength) {
    throw "Bridge blob is $($bridge.Length) bytes; expected $blobLength"
}
if ($elf.Length -lt ($lengthWordOffset + 4)) {
    throw 'Input ELF is too short for the DFRoot v4.7 layout'
}

$mutex = [Text.Encoding]::ASCII.GetString($elf, $blobOffset, 8)
$koTarget = [Text.Encoding]::ASCII.GetString($elf, $blobOffset + 0x47, 31)
$startWord = [BitConverter]::ToUInt32($elf, $blobOffset + 0x90)
$firstInst = [BitConverter]::ToUInt32($elf, $blobOffset + 0x1c8)
$blobLen = [BitConverter]::ToUInt32($elf, $lengthWordOffset)
$expectedStartWord = [Convert]::ToUInt32('a9bf07e0', 16)
$expectedFirstInst = [Convert]::ToUInt32('a9be7bfd', 16)

if ($mutex -ne "/dev/df`0") { throw 'The v4.7 mutex is not at the expected offset' }
if ($koTarget -ne '/vendor/lib64/libbinderdebug.so') { throw 'Unexpected KO target layout' }
if ($startWord -ne $expectedStartWord) { throw ('Unexpected libcxx_start: 0x{0:x8}' -f $startWord) }
if ($firstInst -ne $expectedFirstInst) { throw ('Unexpected placeholder: 0x{0:x8}' -f $firstInst) }
if ($blobLen -ne $blobLength) { throw "Unexpected libcxx_len: $blobLen" }

[Array]::Copy($bridge, 0, $elf, $blobOffset, $bridge.Length)
$outDir = Split-Path -Parent $OutputElf
if ($outDir) { [System.IO.Directory]::CreateDirectory($outDir) | Out-Null }
[System.IO.File]::WriteAllBytes($OutputElf, $elf)

$inputHash = (Get-FileHash -Algorithm SHA256 -LiteralPath $InputElf).Hash.ToLowerInvariant()
$outputHash = (Get-FileHash -Algorithm SHA256 -LiteralPath $OutputElf).Hash.ToLowerInvariant()
Write-Output "Patched DFRoot v4.7 libcxx blob at 0x$($blobOffset.ToString('x'))"
Write-Output "Input SHA256 : $inputHash"
Write-Output "Output SHA256: $outputHash"
