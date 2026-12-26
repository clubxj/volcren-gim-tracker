--!strict
local Plugin = require("@volcren/plugin")

local Group = {}

export type Group = {
	name: string,
	token: string,
	server: string,
}

Group.PUBLIC_SERVER = "https://groupiron.men"

local FILE = "group"

local saved: Group? = nil
local is_loaded = false

local function trim(text: any): string
	return if type(text) == "string" then (string.gsub(text, "^%s*(.-)%s*$", "%1")) else ""
end

local function read(details: any): Group?
	if type(details) ~= "table" then
		return nil
	end
	local name, token = trim(details.name), trim(details.token)
	if name == "" or token == "" then
		return nil
	end
	local server = string.gsub(trim(details.server), "/+$", "")
	if server == "" then
		server = Group.PUBLIC_SERVER
	elseif string.find(server, "://", 1, true) == nil then
		server = `https://{server}`
	end
	return { name = name, token = token, server = server }
end

function Group.current(): Group?
	if not is_loaded then
		is_loaded = true
		saved = read(Plugin.load(FILE))
	end
	return saved
end

function Group.save(name: string, token: string, server: string): boolean
	local group = read({ name = name, token = token, server = server })
	if group == nil then
		return false
	end
	Plugin.save(FILE, group)
	saved, is_loaded = group, true
	return true
end

return Group
