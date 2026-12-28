-- CHILLZ emote manifest -- the list the Emotes tab loads.
--
-- To ADD an emote (no script edit needed):
--   1. Drop the emote's keyframe .lua file into emotes/  (e.g. emotes/MyDance.lua)
--   2. Add one line to the list below pointing at it.
--   3. Commit + push. The Emotes tab picks it up automatically.
--
-- Each entry:
--   { title = "Shown name", caption = "credit / note", file = "emotes/YourFile.lua" }
--   (optional: id = "unique_id" -- derived from the title if omitted)
--
-- The clip file is only downloaded when that emote is actually played, so large clips
-- do not slow the menu. Keyframe file format (what each emotes/*.lua must return):
--   return {
--     ["AnyName"] = {
--       { Time = 0.000, Data = { ["LowerTorso"] = CFrame.new(...), ["Head"] = CFrame.new(...), ... } },
--       { Time = 0.033, Data = { ... } },
--       ...
--     },
--   }
return {
	{ id = "october_who_decided_that", title = "October who decided that", caption = "made by October", file = "emotes/WhoDecidedThat.lua" },
	{ id = "jewls_emote", title = "Jewls emote", caption = "made by jewl", file = "emotes/JewlsEmote.lua" },
}
