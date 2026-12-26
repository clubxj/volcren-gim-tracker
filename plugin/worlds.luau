--!strict
local Host = require("@volcren/host")
local WorldTypes = require("./data/worlds")

local Worlds = {}

export type Verdict = "tracked" | "excluded" | "unknown"

function Worlds.current(): number?
	local select = Host.world_select()
	return if select and select.current > 0 then select.current else nil
end

function Worlds.verdict(): Verdict
	local select = Host.world_select()
	if select == nil then
		return "unknown"
	end
	for _, world in select.worlds do
		if world.id == select.current then
			return if bit32.band(world.types, WorldTypes.EXCLUDED_TYPES) == 0 then "tracked" else "excluded"
		end
	end
	return "unknown"
end

return Worlds
