# SPDX-License-Identifier: GPL-2.0-only
param(
    [Parameter(Mandatory = $true)][string]$NdkRoot,
    [string]$Source = (Join-Path $PSScriptRoot '..\src\dfroot_trace_bridge.S'),
    [string]$OutputObject = (Join-Path $PSScriptRoot '..\out\dfroot_trace_bridge.o'),
    [string]$OutputBlob = (Join-Path $PSScriptRoot '..\out\dfroot_trace_bridge.bin')
)

$ErrorActionPreference = 'Stop'
$NdkRoot = (Resolve-Path -LiteralPath $NdkRoot).Path
$Source = (Resolve-Path -LiteralPath $Source).Path
$hostTag = if ($IsWindows -or $env:OS -eq 'Windows_NT') { 'windows-x86_64' } elseif ($IsMacOS) { 'darwin-x86_64' } else { 'linux-x86_64' }
$bin = Join-Path $NdkRoot "toolchains\llvm\prebuilt\$hostTag\bin"
$clang = Join-Path $bin $(if ($hostTag -eq 'windows-x86_64') { 'clang.exe' } else { 'clang' })
$objcopy = Join-Path $bin $(if ($hostTag -eq 'windows-x86_64') { 'llvm-objcopy.exe' } else { 'llvm-objcopy' })
if (-not (Test-Path -LiteralPath $clang)) { throw "clang not found: $clang" }
if (-not (Test-Path -LiteralPath $objcopy)) { throw "llvm-objcopy not found: $objcopy" }

$objectDir = Split-Path -Parent $OutputObject
$blobDir = Split-Path -Parent $OutputBlob
[IO.Directory]::CreateDirectory($objectDir) | Out-Null
[IO.Directory]::CreateDirectory($blobDir) | Out-Null

& $clang --target=aarch64-linux-android24 -c $Source -o $OutputObject
if ($LASTEXITCODE -ne 0) { throw "clang failed: $LASTEXITCODE" }
& $objcopy -O binary --only-section=.data $OutputObject $OutputBlob
if ($LASTEXITCODE -ne 0) { throw "llvm-objcopy failed: $LASTEXITCODE" }

$blob = Get-Item -LiteralPath $OutputBlob
if ($blob.Length -ne 0x1d0) { throw "blob length is $($blob.Length), expected 464" }
$hash = (Get-FileHash -Algorithm SHA256 -LiteralPath $OutputBlob).Hash.ToLowerInvariant()
$expected = '9a184de176756cc4ba6da3f6fba8fb036bc7ab5f7ac3b15f5c8e9ab85f80c269'
if ($hash -ne $expected) { throw "unexpected bridge SHA-256: $hash" }
Write-Output "Bridge verified: $hash ($($blob.Length) bytes)"
