-- Same as prometheus.lua without Cff: control-flow flattening breaks reanim_keyframes at load time.
return { LuaVersion = "Lua51", VarNamePrefix = "", NameGenerator = "MangledShuffled", PrettyPrint = false, Seed = 0, Steps = {
	{ Name = "EncryptStrings", Settings = { HoistVmStrings = true } },
	{ Name = "ConstantArray", Settings = { Threshold = 1, StringsOnly = true, Shuffle = true, Rotate = true, LocalWrapperThreshold = 0 } },
	{ Name = "WrapInFunction", Settings = {} },
	{ Name = "NumbersToExpressions", Settings = {} },
} }
