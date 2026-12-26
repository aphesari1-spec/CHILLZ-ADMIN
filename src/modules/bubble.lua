-- Bubble module: thin wrapper over the status bubble in ui.lua, so the join logic can call ctx.bubble.
local ctx = ...
assert(type(ctx) == "table", "modules/bubble.lua expected context table")

local Bubble = {}

function Bubble.show(title, detail, cancelFn)
	ctx.ui.bubbleShow(title, detail, cancelFn)
end

function Bubble.update(detail)
	ctx.ui.bubbleUpdate(detail)
end

function Bubble.hide()
	ctx.ui.bubbleHide()
end

ctx.bubble = Bubble
return Bubble
