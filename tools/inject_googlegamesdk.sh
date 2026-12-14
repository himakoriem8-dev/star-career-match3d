#!/bin/bash
# Inject GoogleGameSDK module definition into dev-slim if stripped.
# Findings (UE source): GoogleGameSDK is an External ThirdParty module
# (Engine/Source/ThirdParty/GoogleGameSDK), depended on by Core,
# VulkanRHI and OpenGLDrv for Android (Swappy frame pacing). It is not
# a plugin, so disabling a plugin cannot fix the RulesError. The real
# module only adds an include path; libswappy.so is dlopen'ed at
# runtime (AndroidSwappyLoader.cpp), no static lib is linked.
# Therefore: restore the module definition, and if the Swappy headers
# are also stripped, fetch just the include/ headers at build time from
# the public UnrealEngine repo (not committed to this repo).
set -u
UE="${UE:-/home/ue4/UnrealEngine}"
MOD="$UE/Engine/Source/ThirdParty/GoogleGameSDK"
INC="$MOD/gamesdk/include"
echo "PHASE: inject-googlegamesdk"
if [ -f "$MOD/GoogleGameSDK.Build.cs" ] && [ -f "$INC/swappy/swappyVk.h" ]; then
  echo "GoogleGameSDK definition and headers already present"
  exit 0
fi
mkdir -p "$MOD" "$INC/swappy" "$INC/common"
if [ ! -f "$MOD/GoogleGameSDK.Build.cs" ]; then
  cat > "$MOD/GoogleGameSDK.Build.cs" <<'CS'
// Restored module definition for dev-slim injection builds.
// External module: include path only; libswappy.so loads via dlopen.
using UnrealBuildTool;

public class GoogleGameSDK : ModuleRules
{
	public GoogleGameSDK(ReadOnlyTargetRules Target) : base(Target)
	{
		Type = ModuleType.External;
		if (Target.Platform == UnrealTargetPlatform.Android)
		{
			PublicSystemIncludePaths.Add(
				Target.UEThirdPartySourceDirectory + "GoogleGameSDK/gamesdk/include");
		}
	}
}
CS
  echo "wrote GoogleGameSDK.Build.cs"
fi
if [ ! -f "$INC/swappy/swappyVk.h" ]; then
  BASE="https://raw.githubusercontent.com/UnrealEngine/UnrealEngine/5.9/Engine/Source/ThirdParty/GoogleGameSDK/gamesdk/include"
  for f in swappy/swappyVk.h swappy/swappyGL.h swappy/swappyGL_extra.h swappy/swappy_common.h common/gamesdk_common.h; do
    curl -fsSL "$BASE/$f" -o "$INC/$f" || { echo "ERROR: fetch $f failed"; exit 21; }
  done
  echo "fetched Swappy headers"
fi
# Diagnostic: other Android ThirdParty deps that may also be stripped,
# so the next failure (if any) is known before compilation starts.
for m in VKQuality detex ArmlibGPUInfo libGPUCounters heapprofd; do
  found=$(find "$UE/Engine/Source" -name "$m.Build.cs" 2>/dev/null | head -1)
  echo "dep $m: ${found:-MISSING}"
done
echo "PHASE: inject-googlegamesdk-done"
