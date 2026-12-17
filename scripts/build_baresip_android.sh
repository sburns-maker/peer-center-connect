#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUILD_ROOT="$ROOT_DIR/.baresip-build"
SRC_DIR="$BUILD_ROOT/src"
OUT_DIR="$ROOT_DIR/android/app/src/main/cpp/third_party"

OPENSSL_VER="3.3.2"
OPUS_VER="1.5.2"
RE_TAG="v4.14.0"
BARESIP_TAG="v4.14.0"

API_LEVEL="${API_LEVEL:-24}"
ABIS="${ABIS:-arm64-v8a armeabi-v7a x86_64}"

if [[ -z "${ANDROID_NDK_ROOT:-}" ]]; then
  if [[ -n "${ANDROID_HOME:-}" && -d "$ANDROID_HOME/ndk/26.3.11579264" ]]; then
    ANDROID_NDK_ROOT="$ANDROID_HOME/ndk/26.3.11579264"
  elif [[ -d "$HOME/Library/Android/sdk/ndk/26.3.11579264" ]]; then
    ANDROID_NDK_ROOT="$HOME/Library/Android/sdk/ndk/26.3.11579264"
  else
    echo "ERROR: ANDROID_NDK_ROOT is not set and default NDK 26.3.11579264 was not found." >&2
    exit 1
  fi
fi

UNAME_S="$(uname -s)"
if [[ "$UNAME_S" == "Darwin" ]]; then
  HOST_TAG="darwin-x86_64"
  JOBS="$(sysctl -n hw.ncpu)"
else
  HOST_TAG="linux-x86_64"
  JOBS="$(nproc)"
fi

TOOLCHAIN_BIN="$ANDROID_NDK_ROOT/toolchains/llvm/prebuilt/$HOST_TAG/bin"
CMAKE_TOOLCHAIN="$ANDROID_NDK_ROOT/build/cmake/android.toolchain.cmake"

mkdir -p "$SRC_DIR" "$OUT_DIR/include"

download_and_extract() {
  local name="$1"
  local url="$2"
  local archive="$SRC_DIR/$3"
  local target_dir="$SRC_DIR/$name"

  if [[ ! -f "$archive" ]]; then
    echo "==> Downloading $name from $url"
    curl -fSL "$url" -o "$archive"
  fi
  if [[ ! -d "$target_dir" ]]; then
    mkdir -p "$target_dir"
    tar -xzf "$archive" -C "$target_dir" --strip-components=1
  fi
}

download_and_extract "openssl" \
  "https://github.com/openssl/openssl/releases/download/openssl-$OPENSSL_VER/openssl-$OPENSSL_VER.tar.gz" \
  "openssl-$OPENSSL_VER.tar.gz"

download_and_extract "opus" \
  "https://downloads.xiph.org/releases/opus/opus-$OPUS_VER.tar.gz" \
  "opus-$OPUS_VER.tar.gz"

download_and_extract "re" \
  "https://github.com/baresip/re/archive/refs/tags/$RE_TAG.tar.gz" \
  "re-$RE_TAG.tar.gz"

download_and_extract "baresip" \
  "https://github.com/baresip/baresip/archive/refs/tags/$BARESIP_TAG.tar.gz" \
  "baresip-$BARESIP_TAG.tar.gz"

MODULES="account;auconv;auresamp;contact;dtls_srtp;g711;ice;in_band_dtmf;opensles;opus;srtp;stun;turn;uuid"

for ABI in $ABIS; do
  echo "============================================================"
  echo "Building OpenSSL, Opus, libre, and baresip for ABI: $ABI"
  echo "============================================================"

  SYSROOT="$BUILD_ROOT/sysroot/$ABI"
  WORK="$BUILD_ROOT/work/$ABI"
  mkdir -p "$SYSROOT" "$WORK" "$OUT_DIR/$ABI/lib"

  case "$ABI" in
    arm64-v8a)
      OPENSSL_TARGET="android-arm64"
      TARGET_TRIPLE="aarch64-linux-android"
      OPENSSL_EXTRA_FLAGS="-fPIC"
      ;;
    armeabi-v7a)
      OPENSSL_TARGET="android-arm"
      TARGET_TRIPLE="arm-linux-androideabi"
      OPENSSL_EXTRA_FLAGS="no-asm -fPIC"
      ;;
    x86_64)
      OPENSSL_TARGET="android-x86_64"
      TARGET_TRIPLE="x86_64-linux-android"
      OPENSSL_EXTRA_FLAGS="-fPIC"
      ;;
    *)
      echo "Unsupported ABI: $ABI" >&2
      exit 1
      ;;
  esac

  # 1. OpenSSL
  if [[ ! -f "$SYSROOT/lib/libssl.a" || ! -f "$SYSROOT/lib/libcrypto.a" ]]; then
    rm -rf "$WORK/openssl"
    cp -R "$SRC_DIR/openssl" "$WORK/openssl"
    pushd "$WORK/openssl" >/dev/null
    export ANDROID_NDK_ROOT
    PATH="$TOOLCHAIN_BIN:$PATH" ./Configure "$OPENSSL_TARGET" \
      -D__ANDROID_API__="$API_LEVEL" \
      ${OPENSSL_EXTRA_FLAGS:-} \
      no-shared no-tests no-ui-console no-apps \
      --prefix="$SYSROOT" --openssldir="$SYSROOT/ssl"
    PATH="$TOOLCHAIN_BIN:$PATH" make -j"$JOBS" build_libs
    PATH="$TOOLCHAIN_BIN:$PATH" make install_dev
    popd >/dev/null
  fi

  # Handle OpenSSL lib64 vs lib directory if created
  if [[ -d "$SYSROOT/lib64" && ! -f "$SYSROOT/lib/libssl.a" ]]; then
    mkdir -p "$SYSROOT/lib"
    cp -f "$SYSROOT/lib64/"*.a "$SYSROOT/lib/" || true
  fi

  # 2. Opus
  if [[ ! -f "$SYSROOT/lib/libopus.a" ]]; then
    cmake -S "$SRC_DIR/opus" -B "$WORK/opus" \
      -DCMAKE_TOOLCHAIN_FILE="$CMAKE_TOOLCHAIN" \
      -DANDROID_ABI="$ABI" \
      -DANDROID_PLATFORM="android-$API_LEVEL" \
      -DCMAKE_BUILD_TYPE=Release \
      -DCMAKE_INSTALL_PREFIX="$SYSROOT" \
      -DBUILD_SHARED_LIBS=OFF \
      -DOPUS_BUILD_TESTING=OFF \
      -DOPUS_BUILD_PROGRAMS=OFF
    cmake --build "$WORK/opus" -j"$JOBS"
    cmake --install "$WORK/opus"
  fi

  # 3. libre (re)
  if [[ ! -f "$SYSROOT/lib/libre.a" ]]; then
    cmake -S "$SRC_DIR/re" -B "$WORK/re" \
      -DCMAKE_TOOLCHAIN_FILE="$CMAKE_TOOLCHAIN" \
      -DANDROID_ABI="$ABI" \
      -DANDROID_PLATFORM="android-$API_LEVEL" \
      -DCMAKE_BUILD_TYPE=Release \
      -DCMAKE_INSTALL_PREFIX="$SYSROOT" \
      -DLIBRE_BUILD_SHARED=OFF \
      -DLIBRE_BUILD_STATIC=ON \
      -DUSE_OPENSSL=ON \
      -DOPENSSL_ROOT_DIR="$SYSROOT" \
      -DOPENSSL_INCLUDE_DIR="$SYSROOT/include" \
      -DOPENSSL_CRYPTO_LIBRARY="$SYSROOT/lib/libcrypto.a" \
      -DOPENSSL_SSL_LIBRARY="$SYSROOT/lib/libssl.a"
    cmake --build "$WORK/re" -j"$JOBS"
    cmake --install "$WORK/re"
  fi

  # 4. baresip (static library + static OBJECT modules baked into libbaresip.a)
  NDK_SYSROOT="$ANDROID_NDK_ROOT/toolchains/llvm/prebuilt/$HOST_TAG/sysroot"
  rm -rf "$WORK/baresip"
  cmake -S "$SRC_DIR/baresip" -B "$WORK/baresip" \
    -DCMAKE_TOOLCHAIN_FILE="$CMAKE_TOOLCHAIN" \
    -DANDROID_ABI="$ABI" \
    -DANDROID_PLATFORM="android-$API_LEVEL" \
    -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_INSTALL_PREFIX="$SYSROOT" \
    -DCMAKE_PREFIX_PATH="$SYSROOT" \
    -DCMAKE_FIND_ROOT_PATH="$SYSROOT" \
    -DSTATIC=ON \
    -DBUILD_SHARED_LIBS=OFF \
    -DRE_INCLUDE_DIR="$SYSROOT/include/re" \
    -DRE_LIBRARY="$SYSROOT/lib/libre.a" \
    -Dre_DIR="$SYSROOT/lib/cmake/re" \
    -DOPENSSL_ROOT_DIR="$SYSROOT" \
    -DOPENSSL_INCLUDE_DIR="$SYSROOT/include" \
    -DOPENSSL_CRYPTO_LIBRARY="$SYSROOT/lib/libcrypto.a" \
    -DOPENSSL_SSL_LIBRARY="$SYSROOT/lib/libssl.a" \
    -DOPUS_INCLUDE_DIR="$SYSROOT/include" \
    -DOPUS_LIBRARY="$SYSROOT/lib/libopus.a" \
    -DOPENSLES_INCLUDE_DIR="$NDK_SYSROOT/usr/include" \
    -DOPENSLES_LIBRARY="$NDK_SYSROOT/usr/lib/$TARGET_TRIPLE/$API_LEVEL/libOpenSLES.so" \
    -DMODULES="$MODULES"
  cmake --build "$WORK/baresip" --target baresip -j"$JOBS"

  # Copy headers and static archives per ABI
  cp -R "$SYSROOT/include/"* "$OUT_DIR/include/"
  cp -f "$SRC_DIR/baresip/include/baresip.h" "$OUT_DIR/include/"
  cp -f "$SYSROOT/lib/libssl.a" "$OUT_DIR/$ABI/lib/"
  cp -f "$SYSROOT/lib/libcrypto.a" "$OUT_DIR/$ABI/lib/"
  cp -f "$SYSROOT/lib/libopus.a" "$OUT_DIR/$ABI/lib/"
  cp -f "$SYSROOT/lib/libre.a" "$OUT_DIR/$ABI/lib/"
  cp -f "$WORK/baresip/libbaresip.a" "$OUT_DIR/$ABI/lib/"
done

echo "============================================================"
echo "Successfully built Baresip Android NDK libraries in:"
echo "  $OUT_DIR"
echo "============================================================"
