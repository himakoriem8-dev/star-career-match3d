import sys
path = sys.argv[1]
rel_so = sys.argv[2] if len(sys.argv) > 2 else "Engine/Binaries/Linux/Android/libUnrealEditor-AndroidTargetPlatform.so"
lines = open(path).read().splitlines()
entries = [
    '+InstalledPlatformConfigurations=(PlatformName="Android", Configuration="%s", PlatformType="Game", Architecture="Arm64", RequiredFile="%s", ProjectType="Any", bCanBeDisplayed=False)' % (c, rel_so)
    for c in ("Development", "Shipping", "DebugGame")
]
out = []
for ln in lines:
    out.append(ln)
    if ln.strip() == "[InstalledPlatforms]":
        out.extend(entries)
open(path, "w").write("\n".join(out) + "\n")
print("patched", path, "RequiredFile=", rel_so)
