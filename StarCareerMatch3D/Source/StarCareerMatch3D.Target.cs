using UnrealBuildTool;
using System.Collections.Generic;

public class StarCareerMatch3DTarget : TargetRules
{
	public StarCareerMatch3DTarget(TargetInfo Target) : base(Target)
	{
		Type = TargetType.Game;
		DefaultBuildSettings = BuildSettingsVersion.Latest;
		IncludeOrderVersion = EngineIncludeOrderVersion.Latest;
		ExtraModuleNames.Add("StarCareerMatch3D");
	}
}
