--!strict
local Character = require("./character")
local CollectionLog = require("./collection_log")
local GameState = require("@volcren/game_state")
local Group = require("./group")
local Host = require("@volcren/host")
local Plugin = require("@volcren/plugin")
local Server = require("./server")
local Storage = require("./storage")
local Uploads = require("./uploads")
local Worlds = require("./worlds")

type Panel = Plugin.Panel

local LOOK_MS = 200
local OFTEN_MS = 1000
local SELDOM_MS = 60000
local SETTLE_MS = 3000
local SECONDS_PER_MINUTE = 60
local LINE_LETTERS = 38

local GREEN = 0x5fe05f
local DIM = 0x9f9f9f
local PROBLEM = 0xff5040

local character: string? = nil
local seen_name: string? = nil
local is_other_account = false
local online_since_ms: number? = nil
local often_ms = 0
local seldom_ms = 0
local verdict: Worlds.Verdict = "unknown"

local is_editing = false
local typed_name = ""
local typed_token = ""
local typed_server = ""
local edit_problem: string? = nil

local function folded(name: string): string
	return string.lower((string.gsub(name, "[%s_%-]", " ")))
end

local function real_name(): string?
	local state = Host.game_state() :: any
	local shown: string?, account: string? = state.player_name, state.account_name
	if shown == nil or shown == "" then
		return nil
	end
	if account == nil or account == "" or folded(shown) == folded(account) then
		return shown
	end
	return (string.gsub(account, "_", " "))
end

local function is_online(): boolean
	local state = Host.game_state().game_state
	return state == GameState.LOGGED_IN or state == GameState.LOADING
end

local function open_groups(): { [number]: boolean }
	local open: { [number]: boolean } = {}
	for _, interface in Host.sub_interfaces() or {} do
		open[interface.group] = true
	end
	return open
end

local function follow(name: string)
	if name == character then
		return
	end
	character = name
	Uploads.clear()
	Storage.forget()
	CollectionLog.start(name)
	Server.restart()
	often_ms, seldom_ms = 0, 0
end

local function watch_often()
	verdict = Worlds.verdict()
	Uploads.set("stats", Character.stats())
	Uploads.set("coordinates", Character.coordinates())
	Uploads.set("skills", Character.skills())
	Uploads.set("rune_pouch", Character.rune_pouch())
	Uploads.set("quiver", Character.quiver())
	Uploads.set_once("interacting", Character.interacting())
	Storage.watch_vaults()
end

local function watch_seldom()
	Uploads.set("quests", Character.quests())
	Uploads.set("diary_vars", Character.diaries())
end

local function update()
	local now_ms = Host.time()
	if not is_online() then
		if online_since_ms then
			Storage.forget()
		end
		online_since_ms, verdict = nil, "unknown"
		seen_name, is_other_account = nil, false
		return
	end
	local since_ms = online_since_ms or now_ms
	online_since_ms = since_ms
	if now_ms - since_ms < SETTLE_MS or Host.game_state().game_state ~= GameState.LOGGED_IN then
		return
	end
	local name = real_name()
	if name == nil or Group.current() == nil then
		return
	end
	seen_name = name
	is_other_account = not Character.is_group_ironman()
	if is_other_account then
		return
	end
	follow(name)
	if verdict ~= "tracked" then
		verdict = Worlds.verdict()
		if verdict ~= "tracked" then
			return
		end
	end
	local groups = open_groups()
	Storage.watch(now_ms, groups)
	CollectionLog.watch(now_ms, groups)
	if now_ms >= often_ms then
		often_ms = now_ms + OFTEN_MS
		watch_often()
	end
	if now_ms >= seldom_ms then
		seldom_ms = now_ms + SELDOM_MS
		watch_seldom()
	end
	if verdict == "tracked" then
		Server.step(name)
	end
end

local function paragraph(panel: Panel, text: string, color: number)
	local line = ""
	for word in string.gmatch(text, "%S+") do
		if line ~= "" and #line + #word + 1 > LINE_LETTERS then
			panel:label(line, { color = color })
			line = word
		else
			line = if line == "" then word else `{line} {word}`
		end
	end
	panel:label(line, { color = color })
end

local function start_editing()
	local group = Group.current()
	typed_name = if group then group.name else ""
	typed_token = ""
	typed_server = if group and group.server ~= Group.PUBLIC_SERVER then group.server else ""
	edit_problem = nil
	is_editing = true
end

local function save_group()
	local group = Group.current()
	local token = if typed_token == "" and group then group.token else typed_token
	if not Group.save(typed_name, token, typed_server) then
		edit_problem = "Enter both the group name and its token."
		return
	end
	is_editing = false
	typed_token = ""
	Uploads.restore()
	CollectionLog.forget_merge()
	Server.restart()
end

local function draw_form(panel: Panel)
	local group = Group.current()
	panel:header("Your group")
	paragraph(panel, "Type the group's name and token from the site.", DIM)
	panel:gap(4)
	panel:edit("Group name", typed_name, function(text)
		typed_name = text
	end)
	panel:gap(4)
	panel:edit(if group then "Token (blank keeps it)" else "Group token", typed_token, function(text)
		typed_token = text
	end)
	panel:gap(4)
	panel:edit("Server (blank: groupiron.men)", typed_server, function(text)
		typed_server = text
	end)
	panel:gap(6)
	panel:button("Save", save_group)
	if group then
		panel:button("Cancel", function()
			is_editing = false
			typed_token = ""
		end)
	end
	if edit_problem then
		paragraph(panel, edit_problem, PROBLEM)
	end
end

local function ago(seconds: number): string
	if seconds < SECONDS_PER_MINUTE then
		return `{seconds} s ago`
	end
	return `{seconds // SECONDS_PER_MINUTE} min ago`
end

local function draw_status(panel: Panel, group: Group.Group)
	panel:header("Group")
	panel:value("Name", group.name)
	if group.server ~= Group.PUBLIC_SERVER then
		panel:value("Server", (string.gsub(group.server, "^%w+://", "")))
	end
	panel:value("Character", seen_name or "not logged in")
	panel:gap(4)
	local problem, seconds = Server.problem(), Server.seconds_since_upload()
	if online_since_ms == nil then
		panel:label("Waiting for you to log in.", { color = DIM })
	elseif is_other_account then
		paragraph(panel, "Off: this account isn't a group ironman.", DIM)
	elseif verdict == "excluded" then
		paragraph(panel, "Paused: this kind of world isn't tracked.", DIM)
	elseif verdict == "unknown" then
		paragraph(panel, "Waiting to learn what kind of world this is.", DIM)
	elseif problem then
		paragraph(panel, `Not uploading: {problem}.`, PROBLEM)
	elseif Server.is_member() then
		panel:label("Uploading", { color = GREEN })
	else
		panel:label("Connecting...", { color = DIM })
	end
	if seconds then
		panel:value("Last upload", ago(seconds))
	end
end

local function draw_log(panel: Panel)
	panel:header("Collection log")
	panel:value("Items known", CollectionLog.count())
	if Server.is_merge_refused() then
		paragraph(
			panel,
			"The group's data is too large to read, so the log on the site can't be merged first.",
			PROBLEM
		)
		panel:button("Replace the site's log", Server.replace_log)
	else
		paragraph(panel, "Open a page of your log to add what is on it.", DIM)
	end
end

return Plugin.new({
	title = "Group",
	interval = LOOK_MS,
	update = update,
	draw = function(panel)
		local group = Group.current()
		if group == nil or is_editing then
			draw_form(panel)
			return
		end
		draw_status(panel, group)
		panel:gap(6)
		draw_log(panel)
		panel:gap(6)
		panel:button("Change group", start_editing)
	end,
})
