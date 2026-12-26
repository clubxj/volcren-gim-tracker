--!strict
local Host = require("@volcren/host")
local Items = require("./items")
local Json = require("./json")
local Plugin = require("@volcren/plugin")
local Uploads = require("./uploads")

local CollectionLog = {}

CollectionLog.KEY = "collection_log_v2"

local LOG_GROUP = 621
local SEARCH_RESULTS = 85
local PAGE_CONTAINER = 620
local OTHER_PLAYERS_LOG_VARBIT = 12061
local SETTLE_MS = 1200

type Owner = "own" | "other"

local account: string? = nil
local owned: Items.Counts = {}
local is_merged = false
local is_changed = false
local owner: Owner? = nil
local opened_ms = 0
local other_page: string? = nil

local function file_name(name: string): string
	return `collection-log-{string.gsub(string.lower(name), "[^a-z0-9]", "_")}`
end

local function add(id: any, count: any): boolean
	if type(id) ~= "number" or type(count) ~= "number" or id <= 0 or count <= (owned[id] or 0) then
		return false
	end
	owned[id] = count
	return true
end

local function add_all(flat: any): boolean
	if type(flat) ~= "table" then
		return false
	end
	local is_new = false
	for at = 1, #flat - 1, 2 do
		is_new = add(flat[at], flat[at + 1]) or is_new
	end
	return is_new
end

local function page_items(): { number }
	local flat: { number } = {}
	for _, slot in Host.item_container(PAGE_CONTAINER) or {} do
		if slot.id > 0 and slot.quantity > 0 then
			table.insert(flat, slot.id)
			table.insert(flat, slot.quantity)
		end
	end
	return flat
end

local function counted_search_results(): { number }
	local flat: { number } = {}
	for _, cell in Host.widget_children(LOG_GROUP, SEARCH_RESULTS) or {} do
		if cell.item_id > 0 and cell.item_quantity > 1 then
			table.insert(flat, cell.item_id)
			table.insert(flat, cell.item_quantity)
		end
	end
	return flat
end

function CollectionLog.start(name: string)
	account = name
	owned = {}
	add_all(Plugin.load(file_name(name)))
	is_merged, is_changed = false, false
	owner, other_page = nil, nil
end

function CollectionLog.watch(now_ms: number, open_groups: { [number]: boolean })
	if account == nil then
		return
	end
	local is_open = open_groups[LOG_GROUP] == true
	local page = page_items()
	if not is_open then
		if owner == "other" then
			other_page = Json.numbers(page)
		end
		opened_ms = now_ms
		return
	end
	owner = if Host.varbit(OTHER_PLAYERS_LOG_VARBIT) == 1 then "other" else "own"
	if owner == "other" then
		other_page = Json.numbers(page)
		return
	end
	if now_ms - opened_ms < SETTLE_MS then
		return
	end
	local is_new = false
	if other_page == nil or Json.numbers(page) ~= other_page then
		other_page = nil
		is_new = add_all(page)
	end
	is_new = add_all(counted_search_results()) or is_new
	if is_new then
		is_changed = true
		Plugin.save(file_name(account), Items.flattened(owned))
		if is_merged then
			Uploads.set(CollectionLog.KEY, Json.numbers(Items.flattened(owned)))
		end
	end
end

function CollectionLog.needs_merge(): boolean
	return is_changed and not is_merged
end

function CollectionLog.merge(stored: any)
	if account == nil then
		return
	end
	if add_all(stored) then
		Plugin.save(file_name(account), Items.flattened(owned))
	end
	is_merged = true
	Uploads.set(CollectionLog.KEY, Json.numbers(Items.flattened(owned)))
end

function CollectionLog.forget_merge()
	is_merged = false
	is_changed = next(owned) ~= nil
end

function CollectionLog.count(): number
	local count = 0
	for _ in owned do
		count += 1
	end
	return count
end

return CollectionLog
