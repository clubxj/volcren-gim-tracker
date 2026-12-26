--!strict
local Items = require("./items")
local Json = require("./json")

local Uploads = {}

type Counts = Items.Counts

local latest: { [string]: string } = {}
local staged: { [string]: string } = {}
local momentary: { [string]: string } = {}
local is_waiting: { [string]: boolean } = {}
local deposits: Counts = {}
local sent_deposits: Counts = {}

local function add(total: Counts, more: Counts)
	for id, count in more do
		total[id] = (total[id] or 0) + count
	end
end

local function queue(key: string, value: string)
	latest[key] = value
	is_waiting[key] = true
end

function Uploads.set(key: string, value: string?)
	if value ~= nil and latest[key] ~= value then
		queue(key, value)
	end
end

function Uploads.set_once(key: string, value: string?)
	if value ~= nil then
		momentary[key] = value
	end
end

function Uploads.stage(key: string, value: string?)
	if value ~= nil then
		staged[key] = value
	end
end

function Uploads.commit(key: string)
	local value = staged[key]
	if value ~= nil then
		queue(key, value)
	end
end

function Uploads.deposit(counts: Counts)
	add(deposits, counts)
end

function Uploads.forget_deposits()
	deposits, sent_deposits = {}, {}
end

function Uploads.take(name: string): string?
	local fields: { Json.Field } = {}
	for key in is_waiting do
		table.insert(fields, { name = key, value = latest[key] })
	end
	for key, value in momentary do
		table.insert(fields, { name = key, value = value })
	end
	if next(deposits) ~= nil then
		table.insert(fields, { name = "deposited", value = Json.numbers(Items.flattened(deposits)) })
	end
	if #fields == 0 then
		return nil
	end
	table.sort(fields, function(first: Json.Field, second: Json.Field)
		return first.name < second.name
	end)
	table.insert(fields, 1, { name = "name", value = Json.text(name) })
	is_waiting, momentary = {}, {}
	deposits, sent_deposits = {}, deposits
	return Json.object(fields)
end

function Uploads.restore()
	for key in latest do
		is_waiting[key] = true
	end
	add(deposits, sent_deposits)
	sent_deposits = {}
end

function Uploads.confirm()
	sent_deposits = {}
end

function Uploads.clear()
	latest, staged, momentary, is_waiting = {}, {}, {}, {}
	Uploads.forget_deposits()
end

return Uploads
