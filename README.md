# MP01 NFC Fix

A Magisk module that brings **NFC back to life on the Minimal Phone MP01** running Minimal's
custom-flash **Android 15 build**.

On that build the NFC hardware, kernel driver and NXP HAL all work, but Android never turns NFC on,
and once NFC is running it can crash when the screen locks. This module fixes both.

## Status

| | |
|---|---|
| NFC hardware detected, NFC toggle available | ✅ Tested |
| Reading NFC tags / contactless cards | ✅ Tested |
| Apps using NFC reader mode (e.g. Reflection Frame "Tap-to-Print") | ✅ Tested |
| Screen lock/unlock while NFC is busy (crash fix) | ✅ Tested (10/10 racing lock cycles, no crash) |
| **NFC payments (Google Wallet / tap-to-pay)** | ⚠️ **Not tested.** The hardware is visible to Android, but payments also depend on device-integrity checks that rooted phones often fail. |
| Other ROMs / builds | ❌ Not tested. See *Compatibility*. |

## Compatibility

Built and tested on:

- **Device:** Minimal Phone MP01 (MediaTek mt6789, NXP PN557 NFC controller)
- **Build:** `Minimal_Phone/MP01/MP01:15/AP3A.251118.164/MP01_20260915_1855:user/release-keys`
- **Magisk:** 30.7

The crash fix patches one system library and is **only applied if that library is byte-for-byte the
build it was made for**. On any other build the module skips that part (and says so during install)
and still installs the other fixes.

## Install

1. Download `mp01-nfc-fix-vX.Y.zip` from [Releases](../../releases).
2. Magisk → Modules → *Install from storage* → pick the zip.
3. Reboot.
4. **Unlock your phone once.** NFC starts after the first unlock following every reboot. That's how
   this build's NFC app is set up, and it's expected.

Check it worked: Settings should now show an NFC toggle, or run `adb shell dumpsys nfc | grep mState`
and look for `mState=on`.

## Uninstall

Disable or remove the module in Magisk and reboot. Nothing outside the module is changed
permanently. The install step clears Android's package cache, which Android rebuilds by itself.

## Tips

- **The MP01's NFC range is very short:** a card reads only when it's touching the phone. Find your
  phone's sweet spot with a card and an NFC reader app, then press that spot **directly** onto the
  tag or device. A phone skin or case can be enough of a gap to stop it working. Cutting a small
  window in a skin over the sweet spot is one way to keep the skin on.
- The NFC transmit power on this phone is already configured near the top of its range by the stock
  vendor config, so the short range appears to be the antenna hardware, not something this
  module can change.

## What it fixes (technical)

1. **Missing NFC feature flags.** The build ships the NXP driver (`nxpnfc_i2c`, `/dev/nxpnfc`) and HAL
   (`android.hardware.nfc@1.2`, `vendor.nxp.nxpnfc@2.0`) but no `android.hardware.nfc*` feature
   declarations, so Android never starts its NFC service. The module adds
   `system/etc/permissions/android.hardware.nfc.mp01.xml` (`nfc`, `nfc.any`, `nfc.hce`, `nfc.hcef`).
2. **NFC app disabled.** `com.android.nfc` ships disabled. It's re-enabled on install and checked at
   every boot (`service.sh`).
3. **NFC app never auto-starts.** NfcNci is only persistent when
   `persistentWhenFeatureAvailable="android.hardware.nfc.any"` holds *at package parse time*, and the
   stale parse cache was made before the feature existed. The install clears
   `/data/system/package_cache` so it's re-evaluated.
4. **Deadlock → NFC crash on screen lock.** In `nfcManager_doSetScreenState()`
   (`libnfc_nci_jni.so`), the guard on `gNfaSetConfigEvent` stays held while the function waits on
   `sNfaSetPowerSubState` (when the previous screen state was ON_UNLOCKED). If RF discovery restarts
   at the same moment (`applyRouting`, e.g. an app toggling reader mode), the stack's own
   `NFA_DM_SET_CONFIG_EVT` blocks the callback thread on that lock. The power-substate reply queued
   behind it never arrives, and NfcService's watchdog aborts the process.
   The module copies the phone's own library and applies an 11-word patch that releases the lock
   right after its wait completes, keeping the original unlock on the error path. The input and
   output hashes are both verified. The patch is generated from
   [`tools/patch_screenstate_deadlock.py`](tools/patch_screenstate_deadlock.py), which documents
   every edit.

Safety guards:

- The patch is skipped unless the input library's SHA-1 is `68a71dd9…`, and it's only used if the
  result's SHA-1 is `af20b97a…`.
- `post-fs-data.sh` stops using the patched library automatically if the ROM's build fingerprint
  changes, such as after a system update.

## Building from source

```sh
./build.sh          # -> dist/mp01-nfc-fix-<version>.zip
```

## Disclaimer

Unofficial and not affiliated with Minimal Company, NXP or Reflection Frame. Modifying system files
on a rooted phone is at your own risk. Please open an issue with your build fingerprint and
`adb logcat` output if something doesn't work.

## License

MIT. See [LICENSE](LICENSE).
