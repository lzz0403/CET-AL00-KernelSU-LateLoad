# SPDX-License-Identifier: GPL-2.0-only
param(
    [Parameter(Mandatory = $true)][string]$Serial,
    [string]$Adb = 'adb',
    [Parameter(Mandatory = $true)][string]$Timer,
    [string]$Profile = (Join-Path $PSScriptRoot '..\configs\CET-AL00-4.0.0.128-timer-profile.json'),
    [Parameter(Mandatory = $true)][string]$Ksud,
    [Parameter(Mandatory = $true)][string]$Module,
    [string]$Handoff = (Join-Path $PSScriptRoot '..\device\ksu-cet-handoff.sh')
)

$ErrorActionPreference = 'Stop'
$remote = '/data/local/tmp/ghostlock-app'
function Invoke-Adb([string[]]$Arguments) {
    & $Adb -s $Serial @Arguments
    if ($LASTEXITCODE -ne 0) { throw "adb failed ($LASTEXITCODE): $($Arguments -join ' ')" }
}

Invoke-Adb @('wait-for-device')
$product = (& $Adb -s $Serial shell getprop ro.product.device).Trim()
$release = (& $Adb -s $Serial shell uname -r).Trim()
$build = (& $Adb -s $Serial shell getprop ro.build.display.id).Trim()
if ($product -ne 'HWCET') { throw "refusing product '$product'; expected HWCET" }
if ($release -ne '5.10.136-ga9c554378a4c-dirty') { throw "refusing kernel '$release'" }
if ($build -notmatch '4\.0\.0\.128') { throw "refusing build '$build'; expected 4.0.0.128" }

$moduleHash = (Get-FileHash -Algorithm SHA256 -LiteralPath $Module).Hash.ToLowerInvariant()
if ($moduleHash -ne '9e8b67368ab04f5e3e9a735327fa3ae6c9ac02fef079b2c0a2281fdc82738d68') {
    throw "CET module SHA-256 mismatch: $moduleHash"
}
$ksudHash = (Get-FileHash -Algorithm SHA256 -LiteralPath $Ksud).Hash.ToLowerInvariant()
if ($ksudHash -ne 'df44c8b1d06a11c394b72b65bc292c40616abcfec4f00a08e7f8f46b98c5bf58') {
    throw "DCO libksud SHA-256 mismatch: $ksudHash"
}

Invoke-Adb @('shell', "mkdir -p $remote")
Invoke-Adb @('push', $Timer, "$remote/timer")
Invoke-Adb @('push', $Profile, "$remote/timer-profile.json")
Invoke-Adb @('push', $Ksud, "$remote/dco-libksud")
Invoke-Adb @('push', $Module, "$remote/dco-kernelsu-shim-v3-cet.ko")
Invoke-Adb @('push', $Handoff, "$remote/ksu-cet-handoff.sh")
Invoke-Adb @('push', (Join-Path $PSScriptRoot '..\configs\timer-targets-cet.txt'), "$remote/timer-targets-cet.txt")
Invoke-Adb @('shell', "chmod 0700 $remote/timer $remote/dco-libksud $remote/ksu-cet-handoff.sh; chmod 0600 $remote/timer-profile.json $remote/timer-targets-cet.txt $remote/dco-kernelsu-shim-v3-cet.ko")
Write-Output "Prepared $product / $build / $release. No exploit was triggered."
