import sys
path = sys.argv[1]
lines = open(path).read().splitlines()
entries = [
    '+InstalledPlatformConfigurations=(PlatformName="Android", Configuration="%s", PlatformType="Game", Architecture="Arm64", RequiredFile="Engine/Binaries/Linux/Android/libUnrealEditor-AndroidTargetPlatform.so", ProjectType="Any", bCanBeDisplayed=False)' % c
    for c in ("Development", "Shipping", "DebugGame")
]
out = []
for ln in lines:
    out.append(ln)
    if ln.strip() == "[InstalledPlatforms]":
        out.extend(entries)
open(path, "w").write("\n".join(out) + "\n")
print("patched", path)
