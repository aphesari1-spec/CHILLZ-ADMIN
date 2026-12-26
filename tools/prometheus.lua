-- Vmify and AntiTamper are left out: Vmify output fails at load time under Luau.
return { LuaVersion = "Lua51", VarNamePrefix = "", NameGenerator = "MangledShuffled", PrettyPrint = false, Seed = 0, Steps = {
	{ Name = "EncryptStrings", Settings = { HoistVmStrings = true } },
	{ Name = "ConstantArray", Settings = { Threshold = 1, StringsOnly = true, Shuffle = true, Rotate = true, LocalWrapperThreshold = 0 } },
	{ Name = "WrapInFunction", Settings = {} },
	{ Name = "Cff", Settings = { ExcludeVm = true } },
	{ Name = "NumbersToExpressions", Settings = {} },
} }
