#!/system/bin/sh
# SPDX-License-Identifier: GPL-2.0-only

BASE=/data/local/tmp/ghostlock-app
REAL_KSUD=$BASE/dco-libksud
CET_KO=$BASE/dco-kernelsu-shim-v3-cet.ko
DEBUG_LOG=$BASE/ksu-cet-handoff.log
KMSG_LOG=$BASE/ksu-cet-kmsg.log

case "$1:$2" in
  late-load:--help|boot-info:*)
    exec "$REAL_KSUD" "$@"
    ;;
  late-load:*)
    {
      echo "=== CET KSU handoff $(date +%s) ==="
      id
      printf 'context='; cat /proc/self/attr/current 2>&1
      printf 'selinux='; getenforce 2>&1

      echo "loading CET-adapted DCO/BakaSU shim"
      "$REAL_KSUD" insmod "$CET_KO" allow_shell=1
      load_rc=$?
      echo "insmod_rc=$load_rc"
      dmesg | tail -n 300 >"$KMSG_LOG" 2>&1
      chmod 0600 "$KMSG_LOG" 2>/dev/null
      grep '^kernelsu ' /proc/modules 2>&1 || true

      if [ "$load_rc" -eq 0 ]; then
        "$REAL_KSUD" late-load --allow-shell --kmi android12-5.10 \
          --package-name com.resukisu.resukisu
        late_rc=$?
        echo "late_load_parent_rc=$late_rc"
        exit "$late_rc"
      fi
      exit "$load_rc"
    } >>"$DEBUG_LOG" 2>&1
    ;;
  *)
    exec "$REAL_KSUD" "$@"
    ;;
esac
