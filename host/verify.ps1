# SPDX-License-Identifier: GPL-2.0-only
param(
    [Parameter(Mandatory = $true)][string]$Serial,
    [string]$Adb = 'adb'
)

$ErrorActionPreference = 'Stop'
function Remote([string]$Command) {
    $output = & $Adb -s $Serial shell $Command
    if ($LASTEXITCODE -ne 0) { throw "remote check failed: $Command" }
    $output -join "`n"
}

$bootId = (Remote 'cat /proc/sys/kernel/random/boot_id').Trim()
$module = (Remote "grep '^kernelsu ' /proc/modules").Trim()
$selinux = (Remote 'getenforce').Trim()
$manager = (Remote 'dumpsys package com.resukisu.resukisu | grep -E "versionName=|versionCode=" | head -n 2').Trim()
$ksu = (Remote '/data/local/tmp/ghostlock-app/dco-libksud debug info 2>&1').Trim()
Write-Output "boot_id : $bootId"
Write-Output "module  : $module"
Write-Output "SELinux : $selinux"
Write-Output "manager : $manager"
Write-Output "ksud    : $ksu"
if ($selinux -ne 'Enforcing') { throw 'SELinux was not restored to Enforcing' }
Write-Output 'Final app test (Termux after manager grant): su -c id'
