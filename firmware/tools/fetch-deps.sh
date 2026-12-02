#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-or-later
# Fetches the pinned firmware dependencies into firmware/deps (not committed) and applies
# our lwIP settings to QNEthernet. Run once, and again after changing a pin.
#
#   fetch-deps.sh          the Teensy's (QNEthernet, rtl-sdr-blog)
#   fetch-deps.sh bl618    those plus the BL618's. On Linux x86_64, the build host: the
#                          Bouffalo SDK (2 GB) and its RISC-V GCC. On a Mac, where the board is
#                          plugged in: only the SDK's flasher, plus newlib headers for
#                          tools/check-bl618.sh.
#
#   QNEthernet  AGPL-3.0-or-later  Ethernet + lwIP for the Teensy 4.1
#   rtl-sdr-blog                   librtlsdr reference copy (the build uses the vendored
#                                  copy in common/librtlsdr; this is for diffing)
#   bouffalo_sdk Apache-2.0        the BL618 board's SDK: FreeRTOS, lwIP, Wi-Fi, CherryUSB
#   riscv gcc    GPL (the compiler) Bouffalo's RISC-V GCC 14.3 + Picolibc for the BL618, Linux x86_64
#   newlib       BSD-style         headers only, for tools/check-bl618.sh on a Mac
set -eu
here=$(cd "$(dirname "$0")/.." && pwd)
deps="$here/deps"
mkdir -p "$deps/libraries"

QNETHERNET_TAG=v0.37.0
RTLSDR_BLOG_COMMIT=aed0ea19f3a273370a13c9009b96313c75d54c7b
BOUFFALO_SDK_COMMIT=a1ff6ad1b90734e84bb6f9b2bf835bcf29e1acc5  # tag v2.3.40; its System_Post_Init stops the CCI (#272)
NEWLIB=newlib-4.4.0.20231231
# The SDK supports exactly one compiler from v2.3.40 on: Bouffalo's standard
# riscv64-unknown-elf GCC 14.3 with Picolibc (docs/standard_riscv_toolchain.md in the SDK).
# Its prebuilt Wi-Fi library is GCC 14.3 code too, so the SDK and the compiler move together.
RISCV_GCC=gcc-riscv-14.3.0-linux-x86_64

q="$deps/libraries/QNEthernet"
if [ ! -d "$q" ]; then
  git clone -q --branch "$QNETHERNET_TAG" --depth 1 https://github.com/ssilverman/QNEthernet.git "$q"
fi
(cd "$q" && git checkout -q "$QNETHERNET_TAG" && git checkout -q -- src/lwipopts.h && \
  git apply "$here/patches/qnethernet-lwipopts.patch")
echo "QNEthernet $QNETHERNET_TAG, lwipopts patched"

r="$deps/rtl-sdr-blog"
if [ ! -d "$r" ]; then git clone -q https://github.com/rtlsdrblog/rtl-sdr-blog.git "$r"; fi
(cd "$r" && git fetch -q --depth 1 origin "$RTLSDR_BLOG_COMMIT" 2>/dev/null || true; git checkout -q "$RTLSDR_BLOG_COMMIT")
echo "rtl-sdr-blog $RTLSDR_BLOG_COMMIT"

[ "${1:-}" = bl618 ] || exit 0

if [ "$(uname -s)" = Darwin ]; then
  # A Mac flashes but does not build (there is no x86 macOS compiler): only the flasher,
  # from the same SDK commit, without the other 2 GB. tools/flash-bl618.sh runs it.
  f="$deps/bflb_flash_cube"
  if [ ! -x "$f/BLFlashCommand-macos" ]; then
    tmp="$deps/.bouffalo_sdk_flasher"
    rm -rf "$tmp"
    git clone -q --filter=blob:none --no-checkout https://github.com/bouffalolab/bouffalo_sdk.git "$tmp"
    (cd "$tmp" && git sparse-checkout set --no-cone /tools/bflb_tools/bouffalo_flash_cube/ && \
      git checkout -q "$BOUFFALO_SDK_COMMIT")
    src="$tmp/tools/bflb_tools/bouffalo_flash_cube"
    mkdir -p "$f"
    cp -R "$src/BLFlashCommand-macos" "$src/chips" "$src/utils" "$src/version_info.txt" "$f/"
    rm -rf "$tmp"
  fi
  echo "bflb flasher (macOS) from bouffalo_sdk $BOUFFALO_SDK_COMMIT"
else
  b="$deps/bouffalo_sdk"
  if [ ! -d "$b" ]; then git clone -q https://github.com/bouffalolab/bouffalo_sdk.git "$b"; fi
  (cd "$b" && git fetch -q --depth 1 origin "$BOUFFALO_SDK_COMMIT" 2>/dev/null || true; git checkout -q "$BOUFFALO_SDK_COMMIT")
  echo "bouffalo_sdk $BOUFFALO_SDK_COMMIT"
fi

n="$deps/newlib"
if [ ! -d "$n" ]; then
  curl -sSL "https://sourceware.org/pub/newlib/$NEWLIB.tar.gz" | tar xz -C "$deps" "$NEWLIB/newlib/libc/include"
  mv "$deps/$NEWLIB" "$n"
fi
echo "newlib headers ($NEWLIB)"

if [ "$(uname -s)" = Linux ] && [ "$(uname -m)" = x86_64 ]; then
  t="$deps/gcc-riscv-14.3.0"
  if [ ! -d "$t" ]; then
    mkdir -p "$t.tmp"
    curl -sSL "https://github.com/bouffalolab/toolchain/releases/download/default/$RISCV_GCC.tar.xz" | tar xJ -C "$t.tmp"
    mv "$t.tmp"/* "$t" && rmdir "$t.tmp"
  fi
  echo "riscv gcc: $("$t/bin/riscv64-unknown-elf-gcc" --version | head -1)"
fi
