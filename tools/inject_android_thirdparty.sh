#!/bin/bash
# Batch-inject ALL Android ThirdParty modules that dev-slim may strip.
# Inventory from UE source (Android-conditioned dependencies):
#   Core.Build.cs      -> GoogleGameSDK, VKQuality,
#                         libGPUCounters + heapprofd (non-Shipping),
#                         cxademangle, libunwind (Android group)
#   OpenGLDrv.Build.cs -> detex, ArmlibGPUInfo (Android)
#   VulkanRHI.Build.cs -> ArmlibGPUInfo, Vulkan (Android)
#   AudioCaptureAndroid-> GoogleOboe
#   Voice.Build.cs     -> AndroidPermission (include-path, Android)
# Beyond ThirdParty, the same Android target also needs Android-only
# runtime/developer/packaging dirs that dev-slim may strip just as
# easily (Launch -> AudioMixerAndroid/AndroidRuntimeSettings/
# AndroidLocalNotification, UnrealGame -> AndroidAdvertising,
# cooker -> AndroidTargetPlatform, packaging -> AutomationTool/Android
# + Engine/Build/Android). They are checked by sentinel file and
# restored only if actually missing, so present dirs are untouched.
# NOTE version skew: the image is dev-slim-5.6.1 while the only public
# source ref is 5.9 (<=5.8 needs the linked private repo). Restored
# dirs therefore come from 5.9; the script prints the image version
# so any incompatibility is visible in the log, not guessed at.
# Restoring only a Build.cs is not enough for modules that link
# prebuilt libs (libGPUCounters.so, libcxa_demangle.a, libunwind.a)
# or compile sources (detex, GoogleOboe), so whole module dirs are
# restored at build time via a blobless sparse checkout of the public
# UnrealEngine repo. Nothing is committed to this repo (Epic EULA).
set -u
UE="${UE:-/home/ue4/UnrealEngine}"
TP="$UE/Engine/Source/ThirdParty"
REF="${UE_REF:-5.9}"
echo "PHASE: inject-android-thirdparty"

# module:relpath-under-ThirdParty (definition file = <module>.Build.cs)
MODULES="
GoogleGameSDK:GoogleGameSDK
VKQuality:vkquality
libGPUCounters:libGPUCounters
heapprofd:heapprofd
cxademangle:Android/cxa_demangle
libunwind:Android/libunwind
detex:Android/detex
ArmlibGPUInfo:ARM/ArmlibGPUInfo
GoogleOboe:GoogleOboe
"
# Dirs without a ThirdParty Build.cs definition (include-path only)
EXTRA_DIRS="AndroidPermission"
# Android-only dirs outside ThirdParty: dir-under-Engine:sentinel-under-Engine
EXTRA_PATHS="
Source/Runtime/Android:Source/Runtime/Android/AudioMixerAndroid/AudioMixerAndroid.Build.cs
Source/Runtime/Advertising/Android:Source/Runtime/Advertising/Android/AndroidAdvertising/AndroidAdvertising.Build.cs
Source/Runtime/AudioCaptureImplementations/Android:Source/Runtime/AudioCaptureImplementations/Android/AudioCaptureAndroid/AudioCaptureAndroid.Build.cs
Source/Developer/Android:Source/Developer/Android/AndroidTargetPlatform/AndroidTargetPlatform.Build.cs
Source/Programs/AutomationTool/Android:Source/Programs/AutomationTool/Android/AndroidPlatform.Automation.cs
Build/Android:Build/Android/Java/custom_rules.xml
"
# Cross-platform deps: diagnostic only, expected present in dev-slim
DIAG="Vulkan zlib OpenSSL"

echo "engine version in image:"
cat "$UE/Engine/Build/Build.version" 2>/dev/null || echo "  (no Build.version)"
echo "restore ref: $REF"

missing=""
for entry in $MODULES; do
  mod="${entry%%:*}"; rel="${entry#*:}"
  if [ -f "$TP/$rel/$mod.Build.cs" ]; then
    echo "dep $mod: PRESENT ($rel)"
  else
    echo "dep $mod: MISSING ($rel)"
    missing="$missing Engine/Source/ThirdParty/$rel"
  fi
done
for d in $EXTRA_DIRS; do
  if [ -d "$TP/$d" ]; then echo "dir $d: PRESENT"; else
    echo "dir $d: MISSING"; missing="$missing Engine/Source/ThirdParty/$d"; fi
done
for entry in $EXTRA_PATHS; do
  dir="${entry%%:*}"; sentinel="${entry#*:}"
  if [ -f "$UE/Engine/$sentinel" ]; then
    echo "path $dir: PRESENT"
  else
    echo "path $dir: MISSING (no $sentinel)"
    missing="$missing Engine/$dir"
  fi
done
for m in $DIAG; do
  found=$(find "$TP" -maxdepth 3 -name "$m.Build.cs" 2>/dev/null | head -1)
  echo "diag $m: ${found:-MISSING}"
done

if [ -z "$missing" ]; then
  echo "all Android ThirdParty modules present, nothing to inject"
  echo "PHASE: inject-android-thirdparty-done"
  exit 0
fi

echo "restoring:$missing"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
git clone --quiet --depth 1 --branch "$REF" --filter=blob:none --sparse \
  https://github.com/UnrealEngine/UnrealEngine.git "$TMP/ue" \
  || { echo "ERROR: sparse clone failed"; exit 22; }
# shellcheck disable=SC2086
git -C "$TMP/ue" sparse-checkout set $missing \
  || { echo "ERROR: sparse-checkout failed"; exit 23; }
for p in $missing; do
  rel="${p#Engine/}"
  mkdir -p "$UE/Engine/$rel"
  cp -a "$TMP/ue/$p/." "$UE/Engine/$rel/" || { echo "ERROR: copy $rel failed"; exit 24; }
  echo "restored $rel"
done

# Post-check: every definition must now exist before compilation
fail=0
for entry in $MODULES; do
  mod="${entry%%:*}"; rel="${entry#*:}"
  if [ -f "$TP/$rel/$mod.Build.cs" ]; then echo "post $mod: PRESENT"
  else echo "post $mod: STILL MISSING"; fail=1; fi
done
for entry in $EXTRA_PATHS; do
  dir="${entry%%:*}"; sentinel="${entry#*:}"
  if [ -f "$UE/Engine/$sentinel" ]; then echo "post $dir: PRESENT"
  else echo "post $dir: STILL MISSING"; fail=1; fi
done
[ "$fail" = 0 ] || { echo "ERROR: injection incomplete"; exit 25; }
echo "PHASE: inject-android-thirdparty-done"
