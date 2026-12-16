#!/system/bin/sh
# Keep the NFC app enabled in case anything disables it again.
until [ "$(getprop sys.boot_completed)" = "1" ]; do sleep 2; done
pm list packages -d 2>/dev/null | grep -q "package:com.android.nfc$" && pm enable com.android.nfc
