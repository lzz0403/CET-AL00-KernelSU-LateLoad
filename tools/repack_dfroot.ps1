# SPDX-License-Identifier: GPL-2.0-only
param(
    [Parameter(Mandatory = $true)][string]$OfficialApk,
    [Parameter(Mandatory = $true)][string]$BridgeBlob,
    [Parameter(Mandatory = $true)][string]$BuildTools,
    [Parameter(Mandatory = $true)][string]$Keystore,
    [Parameter(Mandatory = $true)][string]$KeyAlias,
    [string]$OutputApk = (Join-Path $PSScriptRoot '..\out\DFRoot-4.7-CET-trace-signed.apk')
)

$ErrorActionPreference = 'Stop'
if (-not $env:CET_KEYSTORE_PASS) {
    throw 'Set CET_KEYSTORE_PASS in this process; no password is written to disk.'
}
$officialHash = (Get-FileHash -Algorithm SHA256 -LiteralPath $OfficialApk).Hash.ToLowerInvariant()
if ($officialHash -ne '9e193ffdaada8577e14a04fb19403256b3fa4991fae1331c7956e083c098a7b1') {
    throw "Official DFRoot v4.7 APK SHA-256 mismatch: $officialHash"
}

$tools = (Resolve-Path -LiteralPath $BuildTools).Path
$aapt = Join-Path $tools $(if ($env:OS -eq 'Windows_NT') { 'aapt.exe' } else { 'aapt' })
$zipalign = Join-Path $tools $(if ($env:OS -eq 'Windows_NT') { 'zipalign.exe' } else { 'zipalign' })
$apksigner = Join-Path $tools $(if ($env:OS -eq 'Windows_NT') { 'apksigner.bat' } else { 'apksigner' })
foreach ($tool in @($aapt, $zipalign, $apksigner)) {
    if (-not (Test-Path -LiteralPath $tool)) { throw "Android build tool not found: $tool" }
}

$tempRoot = Join-Path ([IO.Path]::GetTempPath()) ("cet-dfroot-" + [guid]::NewGuid().ToString('N'))
$stage = Join-Path $tempRoot 'stage'
$libDir = Join-Path $stage 'lib\arm64-v8a'
[IO.Directory]::CreateDirectory($libDir) | Out-Null
$unsigned = Join-Path $tempRoot 'unsigned.apk'
$aligned = Join-Path $tempRoot 'aligned.apk'
$originalLib = Join-Path $tempRoot 'libdfroot-original.so'
$patchedLib = Join-Path $libDir 'libdfroot.so'

try {
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $archive = [IO.Compression.ZipFile]::OpenRead((Resolve-Path -LiteralPath $OfficialApk).Path)
    try {
        $entry = $archive.GetEntry('lib/arm64-v8a/libdfroot.so')
        if (-not $entry) { throw 'Official APK has no arm64-v8a/libdfroot.so' }
        [IO.Compression.ZipFileExtensions]::ExtractToFile($entry, $originalLib, $true)
    } finally {
        $archive.Dispose()
    }
    $libHash = (Get-FileHash -Algorithm SHA256 -LiteralPath $originalLib).Hash.ToLowerInvariant()
    if ($libHash -ne '1dc45a41991c7db2e23e21d3ecd769640dfce3a9eeb2c9fd1b2248b1578ad3db') {
        throw "Unexpected official libdfroot.so SHA-256: $libHash"
    }

    & (Join-Path $PSScriptRoot 'patch_dfroot_trace_bridge.ps1') -InputElf $originalLib -BridgeBlob $BridgeBlob -OutputElf $patchedLib
    $patchedHash = (Get-FileHash -Algorithm SHA256 -LiteralPath $patchedLib).Hash.ToLowerInvariant()
    if ($patchedHash -ne '42f164cfcbe6c28fdb418d3205c6bbb731791a679f5dc01080400a10d1b74510') {
        throw "Unexpected patched libdfroot.so SHA-256: $patchedHash"
    }

    Copy-Item -LiteralPath $OfficialApk -Destination $unsigned
    & $aapt remove $unsigned 'lib/arm64-v8a/libdfroot.so'
    if ($LASTEXITCODE -ne 0) { throw 'aapt remove failed' }
    Push-Location $stage
    try {
        & $aapt add $unsigned 'lib/arm64-v8a/libdfroot.so'
        if ($LASTEXITCODE -ne 0) { throw 'aapt add failed' }
    } finally {
        Pop-Location
    }
    & $zipalign -f -p 4 $unsigned $aligned
    if ($LASTEXITCODE -ne 0) { throw 'zipalign failed' }

    $outputDir = Split-Path -Parent $OutputApk
    if ($outputDir) { [IO.Directory]::CreateDirectory($outputDir) | Out-Null }
    & $apksigner sign --ks $Keystore --ks-key-alias $KeyAlias --ks-pass 'env:CET_KEYSTORE_PASS' --out $OutputApk $aligned
    if ($LASTEXITCODE -ne 0) { throw 'apksigner failed' }
    & $apksigner verify --verbose --print-certs $OutputApk
    if ($LASTEXITCODE -ne 0) { throw 'apksigner verification failed' }
    Write-Output "Signed APK: $OutputApk"
} finally {
    if (Test-Path -LiteralPath $tempRoot) { Remove-Item -LiteralPath $tempRoot -Recurse -Force }
}
