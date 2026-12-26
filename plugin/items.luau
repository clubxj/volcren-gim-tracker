--!strict
local Host = require("@volcren/host")
local WornItems = require("./data/worn_items")

local Items = {}

export type Counts = { [number]: number }

type Kind = { canonical_id: number, is_placeholder: boolean }

local CONFIG_INDEX = 2
local ITEM_ARCHIVE = 10
local NOTE_LINK_OP = 97
local NOTE_TEMPLATE_OP = 98
local LINK_BYTES = 3

local kinds: { [number]: Kind } = {}

local function unnoted_id(definition: string): number?
	local link: number? = nil
	local is_note = false
	local at = 1
	while at + LINK_BYTES - 1 <= #definition do
		local op, value = string.unpack(">I1I2", definition, at)
		if op == NOTE_LINK_OP then
			link = value :: number
		elseif op == NOTE_TEMPLATE_OP then
			is_note = value ~= 0
		else
			break
		end
		at += LINK_BYTES
	end
	return if is_note then link else nil
end

local function learn(slots: { Host.ItemSlot }): boolean
	local ids: { number } = {}
	local files: { { number } } = {}
	local is_listed: { [number]: boolean } = {}
	for _, slot in slots do
		if slot.id >= 0 and kinds[slot.id] == nil and not is_listed[slot.id] then
			is_listed[slot.id] = true
			table.insert(ids, slot.id)
			table.insert(files, { ITEM_ARCHIVE, slot.id })
		end
	end
	if #ids == 0 then
		return true
	end
	local placeholders = Host.item_placeholder(ids)
	local definitions = Host.cache_files(CONFIG_INDEX, files)
	if placeholders == nil or definitions == nil then
		return false
	end
	for index, id in ids do
		local definition = definitions[index]
		local unnoted = if type(definition) == "string" then unnoted_id(definition) else nil
		kinds[id] = {
			canonical_id = unnoted or WornItems[id] or id,
			is_placeholder = placeholders[index] == true,
		}
	end
	return true
end

local function is_valid(slot: Host.ItemSlot): boolean
	return slot.id >= 0 and slot.quantity >= 0 and not kinds[slot.id].is_placeholder
end

local function by_slot(first: Host.ItemSlot, second: Host.ItemSlot): boolean
	return first.slot < second.slot
end

function Items.canonical_id(id: number): number?
	if not learn({ { slot = 0, id = id, quantity = 1 } }) then
		return nil
	end
	return if id >= 0 then kinds[id].canonical_id else id
end

function Items.listed(slots: { Host.ItemSlot }): { number }?
	if not learn(slots) then
		return nil
	end
	local ordered = table.clone(slots)
	table.sort(ordered, by_slot)
	local flat: { number } = {}
	for _, slot in ordered do
		if is_valid(slot) then
			table.insert(flat, kinds[slot.id].canonical_id)
			table.insert(flat, slot.quantity)
		end
	end
	return flat
end

function Items.placed(slots: { Host.ItemSlot }, size: number): { number }?
	if not learn(slots) then
		return nil
	end
	local flat: { number } = table.create(size * 2, 0)
	for _, slot in slots do
		if slot.slot >= 0 and slot.slot < size and is_valid(slot) then
			flat[slot.slot * 2 + 1] = kinds[slot.id].canonical_id
			flat[slot.slot * 2 + 2] = slot.quantity
		end
	end
	return flat
end

function Items.counts(flat: { number }): Counts
	local counts: Counts = {}
	for at = 1, #flat - 1, 2 do
		local id = flat[at]
		if id > 0 then
			counts[id] = (counts[id] or 0) + flat[at + 1]
		end
	end
	return counts
end

function Items.removed(before: { number }, after: { number }): Counts
	local left = Items.counts(after)
	local removed: Counts = {}
	for id, count in Items.counts(before) do
		local difference = count - (left[id] or 0)
		if difference > 0 then
			removed[id] = difference
		end
	end
	return removed
end

function Items.flattened(counts: Counts): { number }
	local ids: { number } = {}
	for id in counts do
		table.insert(ids, id)
	end
	table.sort(ids)
	local flat: { number } = {}
	for _, id in ids do
		table.insert(flat, id)
		table.insert(flat, counts[id])
	end
	return flat
end

return Items
