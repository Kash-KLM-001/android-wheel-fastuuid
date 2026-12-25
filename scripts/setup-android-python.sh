#!/usr/bin/env bash
# Build Android-target CPython prefix (headers + libpython) for cross-compiling wheels.
# Runs on linux-aarch64 host targeting aarch64-linux-android (API 24).
set -euo pipefail

PYVER="${PYVER:?PYVER required (e.g. 3.11)}"
NDK="${NDK:?NDK required}"
NDKBIN="${NDKBIN:-$NDK/toolchains/llvm/prebuilt/linux-arm64/bin}"
PYROOT="${PYROOT:-/tmp/androidpy}"
PREFIX="$PYROOT/prefix"
API=24

case "$PYVER" in
  3.10) PY_FULL_VER=3.10.15 ;;
  3.11) PY_FULL_VER=3.11.11 ;;
  3.12) PY_FULL_VER=3.12.10 ;;
  3.13) PY_FULL_VER=3.13.15 ;;
  3.14) PY_FULL_VER=3.14.3 ;;
  *) echo "unsupported PYVER=$PYVER" >&2; exit 1 ;;
esac

PY_MINOR="$PYVER"
mkdir -p "$PYROOT" "$PREFIX"
SRC="$PYROOT/src"
BUILD="$PYROOT/build"
HOST_BUILD="$PYROOT/build-host"
mkdir -p "$SRC" "$BUILD" "$HOST_BUILD"

TARBALL="$PYROOT/Python-${PY_FULL_VER}.tgz"
URL="https://www.python.org/ftp/python/${PY_FULL_VER}/Python-${PY_FULL_VER}.tgz"

if [ ! -f "$TARBALL" ]; then
  echo "=== downloading CPython ${PY_FULL_VER} ==="
  curl -sSLf --retry 3 --max-time 600 "$URL" -o "$TARBALL"
fi

if [ ! -d "$SRC/Python-${PY_FULL_VER}" ]; then
  tar -xzf "$TARBALL" -C "$SRC"
fi

# Host python (build tool only)
if [ ! -x "$HOST_BUILD/python" ]; then
  echo "=== building host CPython ${PY_FULL_VER} ==="
  cd "$HOST_BUILD"
  CFLAGS="-D_GNU_SOURCE -Wno-error=implicit-function-declaration" \
  "$SRC/Python-${PY_FULL_VER}/configure" \
    --prefix="$PYROOT/hostpython" \
    --without-ensurepip --disable-shared --without-threads \
    > "$PYROOT/host-build.log" 2>&1
  make -j"$(nproc)" > "$PYROOT/host-make.log" 2>&1
fi

HOST_PY="$HOST_BUILD/python"

CLANG="$NDKBIN/aarch64-linux-android${API}-clang"
CC="$CLANG"
CXX="$NDKBIN/aarch64-linux-android${API}-clang++"
AR="$NDKBIN/llvm-ar"
RANLIB="$NDKBIN/llvm-ranlib"
STRIP="$NDKBIN/llvm-strip"

echo "=== cross-configuring CPython ${PY_FULL_VER} for Android ==="
cd "$BUILD"
HOST_TRIPLET=$("$HOST_BUILD/config.guess" 2>/dev/null || gcc -dumpmachine)
CFLAGS="-O2 -D__ANDROID_API__=${API}" \
CPPFLAGS="-D__ANDROID_API__=${API}" \
LDFLAGS="-L${PREFIX}/lib" \
"$SRC/Python-${PY_FULL_VER}/configure" \
  --host=aarch64-linux-android \
  --build="$HOST_TRIPLET" \
  --prefix="$PREFIX" \
  CC="$CC" CXX="$CXX" AR="$AR" RANLIB="$RANLIB" \
  --enable-shared \
  --with-build-python="$HOST_PY" \
  --disable-ipv6 \
  ac_cv_file__dev_ptmx=yes \
  ac_cv_file__dev_ptc=no \
  > "$PYROOT/cross-config.log" 2>&1

echo "=== building target CPython ${PY_FULL_VER} ==="
make -j"$(nproc)" > "$PYROOT/cross-make.log" 2>&1
make install > "$PYROOT/cross-install.log" 2>&1 || make altinstall > "$PYROOT/cross-install.log" 2>&1

# ensure libpython symlink name expected by linkers
cd "$PREFIX/lib"
if [ ! -e "libpython${PY_MINOR}.so" ]; then
  ln -sf libpython${PY_MINOR}*.so libpython${PY_MINOR}.so || true
fi
ls -la "$PREFIX/lib"/libpython* || true
echo "=== android python prefix ready: $PREFIX ==="
