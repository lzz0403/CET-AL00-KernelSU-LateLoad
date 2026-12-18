# SPDX-License-Identifier: GPL-2.0-only
param(
    [Parameter(Mandatory = $true)][string]$Serial,
    [string]$Adb = 'adb'
)

$ErrorActionPreference = 'Stop'
$remote = '/data/local/tmp/ghostlock-app'
function Shell([string]$Command) {
    $output = & $Adb -s $Serial shell $Command
    $code = $LASTEXITCODE
    [pscustomobject]@{ Output = ($output -join "`n"); Code = $code }
}

& $Adb -s $Serial wait-for-device
if ($LASTEXITCODE -ne 0) { throw 'device is not available' }
$product = (Shell 'getprop ro.product.device').Output.Trim()
$release = (Shell 'uname -r').Output.Trim()
if ($product -ne 'HWCET' -or $release -ne '5.10.136-ga9c554378a4c-dirty') {
    throw "device gate failed: product=$product release=$release"
}
if ((Shell "grep -q '^kernelsu ' /proc/modules").Code -eq 0) {
    throw 'kernelsu is already loaded; do not run Timer twice in one boot'
}
if ((Shell 'test -e /dev/df').Code -ne 0) {
    throw '/dev/df is absent: run the patched DFRoot bridge once after this clean boot'
}
$bootId = (Shell 'cat /proc/sys/kernel/random/boot_id').Output.Trim()
$sentinel = "$remote/timer-ran-$bootId"
if ((Shell "test -e '$sentinel'").Code -eq 0) {
    throw "Timer was already attempted in this boot ($bootId); reboot before retrying"
}
$mark = Shell "touch '$sentinel' && chmod 0600 '$sentinel'"
if ($mark.Code -ne 0) { throw "cannot create per-boot sentinel: $($mark.Output)" }

Write-Warning 'Timer now runs in the foreground. Keep this terminal open while temporary root is needed.'
Write-Warning 'Do not run DFRoot or Timer again in this boot. A reboot removes this temporary root.'
$command = "cd $remote; export HOME=$remote TMPDIR=$remote GHOSTLOCK_SGPATCH_DIR=$remote; exec ./timer --profile ./timer-profile.json --handoff-targets ./timer-targets-cet.txt --vr-tag-clear auto fake"
& $Adb -s $Serial shell $command
exit $LASTEXITCODE
