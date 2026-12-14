using UnrealBuildTool;
using System.Collections.Generic;

public class StarCareerMatch3DEditorTarget : TargetRules
{
	public StarCareerMatch3DEditorTarget(TargetInfo Target) : base(Target)
	{
		Type = TargetType.Editor;
		DefaultBuildSettings = BuildSettingsVersion.Latest;
		IncludeOrderVersion = EngineIncludeOrderVersion.Latest;
		ExtraModuleNames.Add("StarCareerMatch3D");
	}
}
