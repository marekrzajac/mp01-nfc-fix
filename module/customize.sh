SKIPUNZIP=0
ui_print "- MP01 NFC Fix"
if [ ! -e /dev/nxpnfc ]; then
  ui_print "! /dev/nxpnfc not found - the NXP NFC driver isn't loaded."
  ui_print "! This module can't help without it; installing anyway."
fi

# ---------------------------------------------------------------------------
# Screen-lock deadlock fix: patch this phone's own libnfc_nci_jni.so.
# Only applied to the exact library build the patch was made for; the result
# is verified before it is used. See tools/patch_screenstate_deadlock.py.
# ---------------------------------------------------------------------------
STOCK_SHA1=68a71dd9892762569fd7ce92575623f0b244be0a
PATCHED_SHA1=af20b97a518f0e26435be507f90b5a2a30abf02f
SRC=/system/lib64/libnfc_nci_jni.so
CUR_SHA1=$(sha1sum "$SRC" 2>/dev/null | cut -d' ' -f1)
if [ "$CUR_SHA1" = "$PATCHED_SHA1" ]; then
  # A previous version of this module is mounted over the original. The patch
  # writes fixed bytes, so re-applying it to that copy is safe and verified below.
  CUR_SHA1=$STOCK_SHA1
fi

if [ "$CUR_SHA1" = "$STOCK_SHA1" ]; then
  ui_print "- Patching libnfc_nci_jni.so (screen-lock deadlock fix)"
  mkdir -p $MODPATH/system/lib64
  LIB=$MODPATH/system/lib64/libnfc_nci_jni.so
  cp -f "$SRC" "$LIB"
  printf '\023\000\000\224' | dd of="$LIB" bs=1 seek=1394780 conv=notrunc 2>/dev/null
  printf '\051\000\000\024' | dd of="$LIB" bs=1 seek=1394852 conv=notrunc 2>/dev/null
  printf '\375\173\277\251' | dd of="$LIB" bs=1 seek=1394856 conv=notrunc 2>/dev/null
  printf '\035\052\005\224' | dd of="$LIB" bs=1 seek=1394860 conv=notrunc 2>/dev/null
  printf '\200\302\000\221' | dd of="$LIB" bs=1 seek=1394864 conv=notrunc 2>/dev/null
  printf '\247\052\005\224' | dd of="$LIB" bs=1 seek=1394868 conv=notrunc 2>/dev/null
  printf '\375\173\301\250' | dd of="$LIB" bs=1 seek=1394872 conv=notrunc 2>/dev/null
  printf '\300\003\137\326' | dd of="$LIB" bs=1 seek=1394876 conv=notrunc 2>/dev/null
  printf '\123\217\005\271' | dd of="$LIB" bs=1 seek=1394880 conv=notrunc 2>/dev/null
  printf '\246\377\377\027' | dd of="$LIB" bs=1 seek=1394884 conv=notrunc 2>/dev/null
  printf '\303\377\377\027' | dd of="$LIB" bs=1 seek=1395124 conv=notrunc 2>/dev/null
  if [ "$(sha1sum "$LIB" | cut -d' ' -f1)" = "$PATCHED_SHA1" ]; then
    ui_print "- Patch verified"
    getprop ro.build.fingerprint > $MODPATH/patched_for_fingerprint
  else
    ui_print "! Patch verification failed - skipping the deadlock fix"
    rm -rf $MODPATH/system/lib64
  fi
else
  ui_print "! libnfc_nci_jni.so is not the build this patch targets"
  ui_print "! ($CUR_SHA1) - skipping the deadlock fix, keeping the rest"
fi

set_perm_recursive $MODPATH/system 0 0 0755 0644
[ -f $MODPATH/system/lib64/libnfc_nci_jni.so ] && \
  set_perm $MODPATH/system/lib64/libnfc_nci_jni.so 0 0 0644 u:object_r:system_lib_file:s0

# The NFC app only becomes persistent (auto-starts) when the NFC feature exists
# at parse time; drop the stale package parse cache so it is re-evaluated.
ui_print "- Clearing package parse cache (next boot is a bit slower)"
rm -rf /data/system/package_cache/*

# The ROM ships the NFC app disabled.
pm enable com.android.nfc >/dev/null 2>&1 && ui_print "- Enabled com.android.nfc"
ui_print "- Reboot, then unlock your phone once: NFC starts after the first unlock."
