--!strict
local Allowed: { [string]: boolean } = require("./allowed_globals")

export type Request = { url: string, method: string, headers: { [string]: string }, body: string? }

local Game = {
	now_ms = 0,
	state = {} :: any,
	containers = {} :: { [number]: { any } },
	varps = {} :: { [number]: number },
	varbits = {} :: { [number]: number },
	widgets = {} :: { [string]: any },
	children = {} :: { [string]: { any } },
	groups = {} :: { number },
	enums = {} :: { [number]: any },
	files = {} :: { [string]: string },
	placeholders = {} :: { [number]: boolean },
	npcs = {} :: { any },
	boat = nil :: any,
	is_instance = false,
	regions = {} :: { { number } },
	worlds = nil :: any,
	saved = {} :: { [string]: any },
	requests = {} :: { Request },
	printed = {} :: { string },
}

local VARP_COUNT = 5000

local provided: { [string]: any } = {
	plugin_settings = {},
}

function provided.time(): number
	return Game.now_ms
end

function provided.game_state(): any
	return Game.state
end

function provided.item_container(id: number): any
	return Game.containers[id]
end

function provided.item_placeholder(ids: { number }): { boolean }
	local found: { boolean } = {}
	for index, id in ids do
		found[index] = Game.placeholders[id] == true
	end
	return found
end

function provided.varp(id: number): number
	return Game.varps[id] or 0
end

function provided.varps(): { number }
	local all: { number } = {}
	for id = 0, VARP_COUNT - 1 do
		all[id + 1] = Game.varps[id] or 0
	end
	return all
end

function provided.varbit(id: number): number
	return Game.varbits[id] or 0
end

function provided.widget(group: number, child: number): any
	return Game.widgets[`{group}:{child}`]
end

function provided.widget_children(group: number, child: number): any
	return Game.children[`{group}:{child}`]
end

function provided.sub_interfaces(): { any }
	local open: { any } = {}
	for _, group in Game.groups do
		table.insert(open, { group = group, parent = 0, parent_group = 0, parent_child = 0 })
	end
	return open
end

function provided.enum_def(id: number): any
	return Game.enums[id]
end

function provided.cache_file(index: number, archive: number, file: number): string?
	return Game.files[`{index}:{archive}:{file}`]
end

function provided.cache_files(index: number, wanted: { { number } }): { any }
	local found: { any } = {}
	for at, pair in wanted do
		found[at] = Game.files[`{index}:{pair[1]}:{pair[2]}`] or false
	end
	return found
end

function provided.npcs(): { any }
	return Game.npcs
end

function provided.boat(): any
	return Game.boat
end

function provided.in_instance(): boolean
	return Game.is_instance
end

function provided.map_regions(): { { number } }
	return Game.regions
end

function provided.world_select(): any
	return Game.worlds
end

function provided.biometrics_profile(_: string): { number }
	return table.create(64, 0.5)
end

function provided.plugin_load(name: string): any
	return Game.saved[name]
end

function provided.plugin_save(name: string, value: any)
	assert(string.match(name, "^[a-z0-9_%-]+$") and #name <= 64, `saved data can't be called "{name}"`)
	Game.saved[name] = value
end

function provided.plugin_request(request: Request): number
	table.insert(Game.requests, request)
	return #Game.requests
end

local globals = setmetatable({}, {
	__index = function(_, name: string): any
		local value = provided[name]
		if value ~= nil then
			assert(Allowed[name], `the fake offers "{name}", which plugins can't use`)
			return value
		end
		return function()
			error(if Allowed[name] then `the fake has no "{name}"` else `plugins can't use '{name}'`, 2)
		end
	end,
})

return { globals = globals, Game = Game }
