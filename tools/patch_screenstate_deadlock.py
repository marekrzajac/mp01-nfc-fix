#!/usr/bin/env python3
"""
Binary patch for libnfc_nci_jni.so (MP01 Android 15 build, BuildId 69a0a715cca5ce4411422db7d0ee9ac7).

Bug: nfcManager_doSetScreenState() holds gNfaSetConfigEvent's mutex (SyncEventGuard) for the
rest of the function after NFA_SetConfig completes. When the previous screen state was
ON_UNLOCKED it then waits on sNfaSetPowerSubState while still holding that mutex. If RF
discovery is restarted concurrently (applyRouting), the NFA stack emits its own
NFA_DM_SET_CONFIG_EVT; nfaDeviceManagementCallback blocks locking gNfaSetConfigEvent, and the
POWER_SUB_STATE event queued behind it is never delivered -> deadlock -> NfcService watchdog abort.

Fix: release gNfaSetConfigEvent right after its wait() returns on the success path, and skip
the now-redundant unlock at the end of the success path. The SetConfig-failure path keeps its
original unlock. Code space for the helper comes from the "NFA_SetPowerSubStateForScreenState
failed" log block, whose error path now goes straight to its (unchanged) mutex unlock.
"""
import hashlib
import struct
import sys

EXPECTED_SHA1 = "68a71dd9892762569fd7ce92575623f0b244be0a"

PLT_CONDVAR_WAIT = 0x29F120   # CondVar::wait(Mutex&)
PLT_MUTEX_UNLOCK = 0x29F350   # Mutex::unlock()
CAVE = 0x1548A8               # helper: wait + unlock(gNfaSetConfigEvent)
CAVE_TAIL = 0x1548C0          # helper: prevScreenState = state; goto epilogue
EPILOGUE = 0x15475C


def b(pc, target):
    return 0x14000000 | (((target - pc) >> 2) & 0x3FFFFFF)


def bl(pc, target):
    return 0x94000000 | (((target - pc) >> 2) & 0x3FFFFFF)


STP_FP_LR_PRE = 0xA9BF7BFD    # stp x29, x30, [sp, #-16]!
LDP_FP_LR_POST = 0xA8C17BFD   # ldp x29, x30, [sp], #16
RET = 0xD65F03C0
ADD_X0_X20_30 = 0x9100C280    # add x0, x20, #0x30   (&gNfaSetConfigEvent.mMutex)
STR_W19_X26_58C = 0xB9058F53  # str w19, [x26, #0x58c] (prevScreenState = state)

# (address, expected original word, new word)
PATCHES = [
    # 1) SetConfig success path: call helper instead of plain wait
    (0x15485C, bl(0x15485C, PLT_CONDVAR_WAIT), bl(0x15485C, CAVE)),
    # 2) SetPowerSubState failure: skip logging, go to its unlock (frees cave bytes)
    (0x1548A4, 0x52800080, b(0x1548A4, 0x154948)),  # was: mov w0, #4
    # 3) helper: wait(x0, x1); unlock(gNfaSetConfigEvent); return
    (CAVE + 0x00, None, STP_FP_LR_PRE),
    (CAVE + 0x04, None, bl(CAVE + 0x04, PLT_CONDVAR_WAIT)),
    (CAVE + 0x08, None, ADD_X0_X20_30),
    (CAVE + 0x0C, None, bl(CAVE + 0x0C, PLT_MUTEX_UNLOCK)),
    (CAVE + 0x10, None, LDP_FP_LR_POST),
    (CAVE + 0x14, None, RET),
    # 4) success-path tail: store prevScreenState, return without second unlock
    (CAVE_TAIL + 0x0, None, STR_W19_X26_58C),
    (CAVE_TAIL + 0x4, None, b(CAVE_TAIL + 0x4, EPILOGUE)),
    (0x1549B4, STR_W19_X26_58C, b(0x1549B4, CAVE_TAIL)),
]


def main(src, dst):
    data = bytearray(open(src, "rb").read())
    sha = hashlib.sha1(data).hexdigest()
    if sha != EXPECTED_SHA1:
        sys.exit(f"refusing: unexpected input sha1 {sha}")
    for addr, expect, new in PATCHES:
        cur = struct.unpack_from("<I", data, addr)[0]
        if expect is not None and cur != expect:
            sys.exit(f"refusing: 0x{addr:x} is 0x{cur:08x}, expected 0x{expect:08x}")
        struct.pack_into("<I", data, addr, new)
    open(dst, "wb").write(data)
    print(f"patched {len(PATCHES)} words -> {dst} sha1={hashlib.sha1(data).hexdigest()}")


PATCHED_SHA1 = "af20b97a518f0e26435be507f90b5a2a30abf02f"


def emit_shell():
    """Print POSIX-sh lines that apply PATCHES to "$LIB" (used by the Magisk module)."""
    for addr, _expect, new in PATCHES:
        octal = "".join(f"\\{b:03o}" for b in struct.pack("<I", new))
        print(f"printf '{octal}' | dd of=\"$LIB\" bs=1 seek={addr} conv=notrunc 2>/dev/null")


if __name__ == "__main__":
    if sys.argv[1:] == ["--emit-shell"]:
        emit_shell()
    else:
        main(sys.argv[1], sys.argv[2])
