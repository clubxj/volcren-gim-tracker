--!strict
local Diaries = require("./data/diaries")
local Host = require("@volcren/host")
local Items = require("./items")
local Json = require("./json")
local NpcHealth = require("@volcren/npc_health")
local QuestNames = require("./data/quests")
local Quests = require("@volcren/quests")
local Runepouch = require("@volcren/runepouch")
local SkillNames = require("./data/skills")
local Worlds = require("./worlds")

local Character = {}

type Tile = { x: number, y: number }

local FULL_ENERGY = 100
local REGION_TILES = 64
local INSTANCE_MIN_X = 6400
local SEA_PLANE = 0
local QUIVER_AMMO_VARP = 4142
local QUIVER_AMOUNT_VARP = 4141
local NO_RUNE = -1
local ACCOUNT_TYPE_VARBIT = 1777
local GROUP_IRONMAN, UNRANKED_GROUP_IRONMAN = 4, 6

local QUEST_STATES: { [Quests.State]: number } = { started = 0, not_started = 1, complete = 2 }

local rune_ids: { [number]: number }? = nil
local empty_rune_id = NO_RUNE

function Character.is_group_ironman(): boolean
	local account_type = Host.varbit(ACCOUNT_TYPE_VARBIT)
	return account_type ~= nil and account_type >= GROUP_IRONMAN and account_type <= UNRANKED_GROUP_IRONMAN
end

local function skills_by_name(): { [string]: Host.Skill }?
	local skills = Host.game_state().skills
	if skills == nil then
		return nil
	end
	local by_name: { [string]: Host.Skill } = {}
	for _, skill in skills do
		by_name[skill.name] = skill
	end
	return by_name
end

function Character.stats(): string?
	local skills, world, energy = skills_by_name(), Worlds.current(), Host.game_state().run_energy
	if skills == nil or world == nil or energy == nil then
		return nil
	end
	local hitpoints, prayer = skills.Hitpoints, skills.Prayer
	if hitpoints == nil or prayer == nil then
		return nil
	end
	return Json.numbers({
		hitpoints.level,
		hitpoints.real_level,
		prayer.level,
		prayer.real_level,
		energy,
		FULL_ENERGY,
		world,
	})
end

function Character.skills(): string?
	local skills = skills_by_name()
	if skills == nil then
		return nil
	end
	local experience: { number } = {}
	for index, name in SkillNames do
		local skill = skills[name]
		if skill == nil then
			return nil
		end
		experience[index] = skill.xp
	end
	return Json.numbers(experience)
end

local function map_tile(tile: Tile): Tile?
	local is_instance = Host.in_instance()
	if is_instance == nil then
		is_instance = tile.x >= INSTANCE_MIN_X
	end
	if not is_instance then
		return tile
	end
	local regions = Host.map_regions()
	local region = regions and regions[1]
	if region == nil then
		return nil
	end
	return {
		x = region[1] * REGION_TILES + tile.x % REGION_TILES,
		y = region[2] * REGION_TILES + tile.y % REGION_TILES,
	}
end

function Character.coordinates(): string?
	local boat = Host.boat()
	if boat then
		return Json.numbers({ boat.x, boat.y, SEA_PLANE, 1 })
	end
	local position = Host.game_state().position
	local tile = if position then map_tile(position) else nil
	if position == nil or tile == nil then
		return nil
	end
	return Json.numbers({ tile.x, tile.y, position.plane or 0, 0 })
end

local function nearest_npc(name: string, position: Tile): Host.Npc?
	local nearest: Host.Npc? = nil
	local nearest_tiles = math.huge
	for _, npc in Host.npcs() or {} do
		if npc.name == name then
			local tiles = math.max(math.abs(npc.x - position.x), math.abs(npc.y - position.y))
			if tiles < nearest_tiles then
				nearest, nearest_tiles = npc, tiles
			end
		end
	end
	return nearest
end

function Character.interacting(): string?
	local shown_name, health, max_health = NpcHealth.target()
	local position = Host.game_state().position
	if shown_name == nil or health == nil or max_health == nil or position == nil then
		return nil
	end
	local name = string.gsub(shown_name, "<[^>]*>", "")
	local npc = nearest_npc(name, position)
	local tile = if npc then map_tile(npc) else nil
	if tile == nil then
		return nil
	end
	return Json.object({
		{ name = "name", value = Json.text(name) },
		{ name = "scale", value = tostring(max_health) },
		{ name = "ratio", value = tostring(health) },
		{
			name = "location",
			value = Json.object({
				{ name = "x", value = tostring(tile.x) },
				{ name = "y", value = tostring(tile.y) },
				{ name = "plane", value = tostring(position.plane or 0) },
			}),
		},
	})
end

function Character.quests(): string?
	if #Quests.names() == 0 then
		return nil
	end
	local states: { number } = {}
	for index, name in QuestNames do
		local state: Quests.State = Quests.state(name) or "not_started"
		states[index] = QUEST_STATES[state]
	end
	return Json.numbers(states)
end

function Character.diaries(): string?
	local varps = Host.varps()
	if varps == nil then
		return nil
	end
	local values: { number } = {}
	for _, varp in Diaries.varps do
		table.insert(values, varps[varp + 1] or 0)
	end
	for _, varbit in Diaries.varbits do
		local value = Host.varbit(varbit)
		if value == nil then
			return nil
		end
		table.insert(values, value)
	end
	return Json.numbers(values)
end

local function read_rune_ids(): { [number]: number }?
	local runes = Host.enum_def(Runepouch.RUNES_ENUM)
	if runes == nil then
		return nil
	end
	local by_rune: { [number]: number } = {}
	for _, entry in runes.entries do
		if type(entry.value) == "number" then
			by_rune[entry.key] = entry.value
		end
	end
	if type(runes.default) == "number" then
		empty_rune_id = runes.default
	end
	return by_rune
end

local function rune_id(rune: number): number?
	local ids = rune_ids or read_rune_ids()
	rune_ids = ids
	return if ids then ids[rune] or empty_rune_id else nil
end

function Character.rune_pouch(): string?
	local runes: { number } = {}
	for slot, varbit in Runepouch.RUNE_VARBITS do
		local rune, amount = Host.varbit(varbit), Host.varbit(Runepouch.AMOUNT_VARBITS[slot])
		local id = if rune then rune_id(rune) else nil
		if id == nil or amount == nil then
			return nil
		end
		table.insert(runes, id)
		table.insert(runes, amount)
	end
	return Json.numbers(runes)
end

function Character.quiver(): string?
	local ammo, amount = Host.varp(QUIVER_AMMO_VARP), Host.varp(QUIVER_AMOUNT_VARP)
	if ammo == nil or amount == nil then
		return nil
	end
	if ammo <= 0 or amount <= 0 then
		return Json.numbers({ 0, 0 })
	end
	local id = Items.canonical_id(ammo)
	return if id then Json.numbers({ id, amount }) else nil
end

return Character
