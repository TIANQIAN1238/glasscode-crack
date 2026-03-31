#!/bin/bash
# GlassCode License Bypass Launcher
# 需要: macOS + SIP 关闭 + Xcode CLT + GlassCode 已安装
set -e

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
DYLIB="$SCRIPT_DIR/GlassCodeHook.dylib"
HOOK_SRC="$SCRIPT_DIR/hook.m"
APP="/Applications/GlassCode.app/Contents/MacOS/GlassCode"
BIN="$APP"

RED='\033[0;31m'; GREEN='\033[0;32m'; NC='\033[0m'
ok()  { echo -e "${GREEN}[✓]${NC} $1"; }
err() { echo -e "${RED}[✗]${NC} $1"; exit 1; }

echo "==========================="
echo "  GlassCode Crack Launcher"
echo "==========================="

# 检查前置条件
csrutil status 2>&1 | grep -q "disabled" || err "SIP 未关闭! 请先关闭 SIP"
[ -f "$APP" ] || err "GlassCode 未安装，请先安装到 /Applications"
command -v clang &>/dev/null || err "缺少 Xcode CLT: xcode-select --install"

# 编译 hook (如果需要)
if [ ! -f "$DYLIB" ] || [ "$HOOK_SRC" -nt "$DYLIB" ]; then
    echo "[*] 编译 hook dylib..."
    clang -arch arm64 -arch x86_64 -dynamiclib -framework Foundation -fobjc-arc \
        -o "$DYLIB" "$HOOK_SRC" || err "编译失败"
    ok "Hook dylib 编译完成"
fi

# 一次性 patch: isValidSignature -> always true (如果未 patch)
PATCH_MARKER="/tmp/.glasscode_patched_$(md5 -q "$BIN" 2>/dev/null || md5sum "$BIN" | cut -d' ' -f1)"
if [ ! -f "$PATCH_MARKER" ]; then
    echo "[*] Patch 签名验证..."
    # arm64 slice
    ARM64_OFF=$(python3 -c "
import struct
with open('$BIN','rb') as f:
    m=struct.unpack('>I',f.read(4))[0]
    if m==0xcafebabe:
        n=struct.unpack('>I',f.read(4))[0]
        for i in range(n):
            c,s,o,z,a=struct.unpack('>5I',f.read(20))
            if c==0x0100000c: print(o); break
    else: print(0)
")
    ARM64_PATCH=$((ARM64_OFF + 0x11c924))
    CURRENT=$(xxd -s $ARM64_PATCH -l 4 -p "$BIN")
    if [ "${CURRENT:6:2}" = "94" ]; then
        printf '\x20\x00\x80\x52' | dd of="$BIN" bs=1 seek=$ARM64_PATCH conv=notrunc 2>/dev/null
        ok "arm64 签名验证已 patch"
    else
        ok "arm64 已是 patched 状态"
    fi
    # x86_64 slice
    X86_OFF=$(python3 -c "
import struct
with open('$BIN','rb') as f:
    m=struct.unpack('>I',f.read(4))[0]
    if m==0xcafebabe:
        n=struct.unpack('>I',f.read(4))[0]
        for i in range(n):
            c,s,o,z,a=struct.unpack('>5I',f.read(20))
            if c==0x01000007: print(o); break
    else: print(0)
")
    X86_PATCH=$((X86_OFF + 0x12e343))
    CURRENT=$(xxd -s $X86_PATCH -l 1 -p "$BIN")
    if [ "$CURRENT" = "e8" ]; then
        printf '\xb8\x01\x00\x00\x00' | dd of="$BIN" bs=1 seek=$X86_PATCH conv=notrunc 2>/dev/null
        ok "x86_64 签名验证已 patch"
    else
        ok "x86_64 已是 patched 状态"
    fi
    # 重签名
    codesign -f -s - /Applications/GlassCode.app 2>/dev/null
    ok "重签名完成"
    touch "$PATCH_MARKER"
fi

# 关闭已运行的实例
pkill -x GlassCode 2>/dev/null && sleep 1

# 启动
DYLD_INSERT_LIBRARIES="$DYLIB" "$APP" &
disown
ok "GlassCode 已启动 (PID: $!)"
