#!/bin/bash
# Star Career Match3D — build UE 5.9 from source + package Android.
# Designed for a 16-core/64GB/128GB GitHub Codespace. Preflight aborts on
# smaller machines so free quota is not burned on a doomed build.
set -u
REPO="$(cd "$(dirname "$0")/.." && pwd)"
UE="$HOME/UE59"
LOG="$HOME/build.log"
STAGE="preflight"
exec > >(tee -a "$LOG") 2>&1
echo "=== build started $(date -u) repo=$REPO ==="

status() {
  local msg="$1"
  echo "STATUS [$STAGE] $msg $(date -u)"
  cd "$REPO" || return 0
  {
    echo "# Build status"
    echo "- stage: $STAGE"
    echo "- message: $msg"
    echo "- time UTC: $(date -u)"
    echo "- machine: $(nproc) cores, $(free -g | awk '/Mem:/{print $2}')GB RAM"
    df -h / | tail -1
    echo '```'
    tail -n 40 "$LOG" 2>/dev/null
    echo '```'
  } > STATUS.md
  git config user.name "build-bot" 2>/dev/null
  git config user.email "build@localhost" 2>/dev/null
  git checkout -B build-status >/dev/null 2>&1
  git add STATUS.md >/dev/null 2>&1
  git commit -m "build status: $STAGE $msg" >/dev/null 2>&1
  git push -f origin build-status >/dev/null 2>&1
  git checkout main >/dev/null 2>&1 || git checkout - >/dev/null 2>&1
}
fail() { status "FAILED: $1"; echo "FAILED at $STAGE: $1"; exit 1; }
trap 'fail "unexpected error line $LINENO"' ERR
set -e

# ---------- Preflight (no hope-based runs) ----------
CORES=$(nproc)
RAM_GB=$(free -g | awk '/Mem:/{print $2}')
AVAIL_GB=$(df -BG / | tail -1 | awk '{gsub("G","",$4); print $4}')
echo "cores=$CORES ram=${RAM_GB}GB avail=${AVAIL_GB}GB"
[ "$CORES" -ge 8 ] || fail "need >=8 cores (16 preferred), got $CORES"
[ "$RAM_GB" -ge 30 ] || fail "need >=30GB RAM, got $RAM_GB"
[ "$AVAIL_GB" -ge 90 ] || fail "need >=90GB free disk, got $AVAIL_GB"
status "preflight OK cores=$CORES ram=${RAM_GB}GB avail=${AVAIL_GB}GB"

# ---------- System packages ----------
STAGE="apt"
sudo apt-get update -qq
sudo apt-get install -y -qq build-essential git curl unzip zip python3 \
  libasound2 libatk1.0-0 libatk-bridge2.0-0 libcairo2 libfontconfig1 \
  libfreetype6 libgbm1 libgl1 libglu1-mesa libgtk-3-0 libnss3 libpango-1.0-0 \
  libpulse0 libudev1 libvulkan1 libx11-6 libxcomposite1 libxcursor1 \
  libxdamage1 libxext6 libxfixes3 libxi6 libxinerama1 libxkbcommon0 \
  libxrandr2 libxrender1 libxss1 libxtst6 xdg-user-dirs > /dev/null
status "system packages installed"

# ---------- JDK 21 + Android SDK/NDK (UE 5.9 pinned versions) ----------
STAGE="android-sdk"
export JAVA_HOME="$HOME/jdk21"
if [ ! -x "$JAVA_HOME/bin/java" ]; then
  curl -sL "https://api.adoptium.net/v3/binary/latest/21/ga/linux/x64/jdk/hotspot/normal/eclipse" -o /tmp/jdk.tar.gz
  mkdir -p "$JAVA_HOME" && tar xzf /tmp/jdk.tar.gz -C "$JAVA_HOME" --strip-components=1
fi
export PATH="$JAVA_HOME/bin:$PATH"
java -version
export ANDROID_HOME="$HOME/android-sdk" ANDROID_SDK_ROOT="$HOME/android-sdk"
export NDKROOT="$ANDROID_HOME/ndk/27.2.12479018" NDK_ROOT="$NDKROOT"
if [ ! -d "$NDKROOT" ]; then
  mkdir -p "$ANDROID_HOME/cmdline-tools"
  curl -sL "https://dl.google.com/android/repository/commandlinetools-linux-11076708_latest.zip" -o /tmp/cmdtools.zip
  unzip -q /tmp/cmdtools.zip -d "$ANDROID_HOME/cmdline-tools"
  mv "$ANDROID_HOME/cmdline-tools/cmdline-tools" "$ANDROID_HOME/cmdline-tools/latest"
  yes | "$ANDROID_HOME/cmdline-tools/latest/bin/sdkmanager" --sdk_root="$ANDROID_HOME" --licenses > /dev/null || true
  "$ANDROID_HOME/cmdline-tools/latest/bin/sdkmanager" --sdk_root="$ANDROID_HOME" \
    "platform-tools" "platforms;android-36" "build-tools;36.0.0" "cmake;3.22.1" "ndk;27.2.12479018"
fi
ls "$NDKROOT" > /dev/null
status "JDK21 + Android SDK36/NDK r27c ready"

# ---------- UE 5.9 source (public repo archive, fast) ----------
STAGE="ue-download"
if [ ! -d "$UE/Engine" ]; then
  curl -L "https://codeload.github.com/UnrealEngine/UnrealEngine/zip/refs/heads/5.9" -o /tmp/ue59.zip
  ls -lh /tmp/ue59.zip
  unzip -q /tmp/ue59.zip -d "$HOME/ue-extract"
  mv "$HOME/ue-extract/UnrealEngine-5.9" "$UE"
  rm -rf "$HOME/ue-extract" /tmp/ue59.zip
fi
cat "$UE/Engine/Build/Build.version"
status "UE 5.9 source present"

STAGE="ue-setup"
cd "$UE"
./Setup.sh --force --include=Android --exclude=Win64 --exclude=Mac \
  --exclude=IOS --exclude=TVOS --exclude=VisionOS --exclude=Wasm \
  --exclude=LinuxArm64 || ./Setup.sh --force --include=Android
df -h /
status "Setup.sh done"

rm -rf "$UE/Templates" "$UE/Samples" "$UE/FeaturePacks" 2>/dev/null || true

# ---------- Build editor (needed for cook) ----------
STAGE="editor-build"
cd "$UE"
./Engine/Build/BatchFiles/Linux/Build.sh UnrealEditor Linux Development
df -h /
status "editor built"

AVAIL_GB=$(df -BG / | tail -1 | awk '{gsub("G","",$4); print $4}')
if [ "$AVAIL_GB" -lt 30 ]; then
  echo "disk tight (${AVAIL_GB}GB), removing Linux editor intermediate"
  rm -rf "$UE/Engine/Intermediate/Build/Linux" || true
  df -h /
fi

# ---------- Build + cook + package Android ----------
STAGE="android-package"
mkdir -p "$HOME/out"
"$UE/Engine/Build/BatchFiles/RunUAT.sh" BuildCookRun \
  -project="$REPO/StarCareerMatch3D/StarCareerMatch3D.uproject" \
  -platform=Android -clientconfig=Development \
  -build -cook -stage -pak -archive -archivedirectory="$HOME/out" \
  -noP4 -unattended -utf8output
status "BuildCookRun finished"
find "$HOME/out" -type f | head -50
ls -lhR "$HOME/out" | head -60

# ---------- Publish APK as release asset ----------
STAGE="publish"
APK=$(find "$HOME/out" -name "*.apk" | head -1)
AAB=$(find "$HOME/out" -name "*.aab" | head -1)
[ -n "$APK$AAB" ] || fail "no APK/AAB produced"
TAG="android-build-$(date -u +%Y%m%d%H%M)"
cd "$REPO"
gh release create "$TAG" $APK $AAB --title "StarCareerMatch3D Android $TAG" \
  --notes "UE 5.9 source build on Codespaces. Development config." || \
  fail "gh release upload failed (APK at $APK)"
status "SUCCESS release $TAG apk=$APK"
echo "=== BUILD SUCCESS $TAG ==="
