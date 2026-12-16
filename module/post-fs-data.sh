#!/system/bin/sh
# Safety: if the ROM was updated, don't force the patched NFC library onto a different build.
MODDIR=${0%/*}
LIB=/system/lib64/libnfc_nci_jni.so
if [ -f "$MODDIR/patched_for_fingerprint" ] && \
   [ "$(cat "$MODDIR/patched_for_fingerprint")" != "$(getprop ro.build.fingerprint)" ]; then
  umount -l "$LIB" 2>/dev/null
  rm -f "$MODDIR$LIB" "$MODDIR/patched_for_fingerprint"
fi
