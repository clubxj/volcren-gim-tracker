--!strict
local Bankmain = require("@volcren/bankmain")
local Cs2 = require("@volcren/cs2")
local Host = require("@volcren/host")
local Items = require("./items")
local Json = require("./json")
local Uploads = require("./uploads")

local Storage = {}

type Potion = { id: number, doses_varp: number }

local INVENTORY = { container = 93, size = 28 }
local EQUIPMENT = { container = 94, size = 14 }
local BANK_CONTAINER = 95
local SEED_VAULT_CONTAINER = 626
local GROUP_STORAGE_CONTAINER = 659
local DEPOSIT_BOX_GROUP = 192
local LOADER_GROUP = 293
local LOADER_TEXT = 1
local SAVING_TEXT = "saving..."
local AFTER_DEPOSIT_MS = 1200
local AFTER_BANK_MS = 1200
local POTION_ENUMS = { 4826, 4829 }
local DOSES_SCRIPT = 3750
local SCRIPT_INDEX = 12
local ONE_DOSE = 1

local carried: { [number]: { number } } = {}
local deposit_until_ms = 0
local bank_until_ms = 0
local has_seen_bank = false
local is_saving = false
local potions: { Potion }? = nil

local function watch_carried(key: string, place: typeof(INVENTORY), is_depositing: boolean)
	local slots = Host.item_container(place.container)
	local held = if slots then Items.placed(slots, place.size) else nil
	if held == nil then
		return
	end
	local before = carried[place.container]
	if is_depositing and before then
		Uploads.deposit(Items.removed(before, held))
	end
	carried[place.container] = held
	Uploads.set(key, Json.numbers(held))
end

local function watch_bank()
	local slots = Host.item_container(BANK_CONTAINER)
	local items = if slots then Items.listed(slots) else nil
	if items then
		has_seen_bank = true
		Uploads.forget_deposits()
		Uploads.set("bank", Json.numbers(items))
	end
end

local function watch_group_storage()
	local slots = Host.item_container(GROUP_STORAGE_CONTAINER)
	local items = if slots then Items.listed(slots) else nil
	Uploads.stage("shared_bank", if items then Json.numbers(items) else nil)
	local loader = Host.widget(LOADER_GROUP, LOADER_TEXT)
	local was_saving = is_saving
	is_saving = loader ~= nil and not loader.hidden and string.lower(loader.text or "") == SAVING_TEXT
	if is_saving and not was_saving then
		Uploads.commit("shared_bank")
	end
end

function Storage.watch(now_ms: number, open_groups: { [number]: boolean })
	if open_groups[DEPOSIT_BOX_GROUP] then
		deposit_until_ms = now_ms + AFTER_DEPOSIT_MS
	end
	if open_groups[Bankmain.GROUP] then
		bank_until_ms = now_ms + AFTER_BANK_MS
	end
	local is_depositing = now_ms < deposit_until_ms
	watch_carried("inventory", INVENTORY, is_depositing)
	watch_carried("equipment", EQUIPMENT, is_depositing)
	if now_ms < bank_until_ms then
		watch_bank()
	end
	watch_group_storage()
end

local function doses_varps(): { [number]: number }?
	local bytes = Host.cache_file(SCRIPT_INDEX, DOSES_SCRIPT, 0)
	local script = if bytes then Cs2.script(bytes) else nil
	if script == nil then
		return nil
	end
	local at, cases = Cs2.first_switch(script)
	if at == nil or cases == nil then
		return nil
	end
	local varps: { [number]: number } = {}
	for potion, jump in cases do
		local read = script.instructions[at + 1 + jump]
		if read and read.op == Cs2.GET_VARP then
			varps[potion] = read.value :: number
		end
	end
	return varps
end

local function one_dose_id(potion: number): number?
	local doses = Host.enum_def(potion)
	if doses == nil then
		return nil
	end
	for _, entry in doses.entries do
		if entry.key == ONE_DOSE and type(entry.value) == "number" then
			return Items.canonical_id(entry.value)
		end
	end
	return nil
end

local function read_potions(): { Potion }?
	local varps = doses_varps()
	if varps == nil then
		return nil
	end
	local found: { Potion } = {}
	for _, enum in POTION_ENUMS do
		local listed = Host.enum_def(enum)
		if listed == nil then
			return nil
		end
		for _, entry in listed.entries do
			local potion = entry.value
			local varp = if type(potion) == "number" then varps[potion] else nil
			local id = if varp then one_dose_id(potion :: number) else nil
			if varp and id and id > 0 then
				table.insert(found, { id = id, doses_varp = varp })
			end
		end
	end
	table.sort(found, function(first: Potion, second: Potion)
		return first.id < second.id
	end)
	return found
end

function Storage.watch_vaults()
	local slots = Host.item_container(SEED_VAULT_CONTAINER)
	local seeds = if slots then Items.listed(slots) else nil
	Uploads.set("seed_vault", if seeds then Json.numbers(seeds) else nil)
	if not has_seen_bank then
		return
	end
	potions = potions or read_potions()
	local varps = Host.varps()
	if potions == nil or varps == nil then
		return
	end
	local stored: { number } = {}
	for _, potion in potions do
		local doses = varps[potion.doses_varp + 1] or 0
		if doses > 0 then
			table.insert(stored, potion.id)
			table.insert(stored, doses)
		end
	end
	Uploads.set("potion_storage", Json.numbers(stored))
end

function Storage.forget()
	carried = {}
	deposit_until_ms, bank_until_ms = 0, 0
	has_seen_bank, is_saving = false, false
end

return Storage
