--!strict
local CollectionLog = require("./collection_log")
local Group = require("./group")
local Host = require("@volcren/host")
local Plugin = require("@volcren/plugin")
local Uploads = require("./uploads")

local Server = {}

local UPLOAD_EVERY_MS = 1000
local RETRY_MS = 10000
local MERGE_RETRY_MS = 60000
local TIMEOUT_MS = 15000
local UNAUTHORIZED = 401
local NOT_A_MEMBER = "not a member"
local START_OF_TIME = "1970-01-01T00%3A00%3A00Z"
local TOO_LARGE = "too large"

type Answer = (response: Plugin.Response?, problem: string?) -> ()

local session = 0
local is_busy = false
local is_member = false
local next_ms = 0
local next_merge_ms = 0
local uploaded_ms: number? = nil
local problem: string? = nil
local is_merge_refused = false

local function percent(letter: string): string
	return string.format("%%%02X", string.byte(letter))
end

local function encoded(text: string): string
	return (string.gsub(text, "[^%w%-_%.~]", percent))
end

local function fail(why: string)
	if problem ~= why then
		print(`Upload problem: {why}`)
	end
	problem = why
	next_ms = Host.time() + RETRY_MS
end

local function ask(group: Group.Group, path: string, body: string?, done: Answer)
	local asked_in = session
	is_busy = true
	Plugin.request({
		url = `{group.server}/api/group/{encoded(group.name)}/{path}`,
		method = if body then "POST" else "GET",
		headers = {
			Authorization = group.token,
			Accept = "application/json",
			["Content-Type"] = "application/json; charset=utf-8",
		},
		body = body,
		timeout = TIMEOUT_MS,
	}, function(response, why)
		if asked_in == session then
			is_busy = false
			done(response, why)
		end
	end)
end

local function describe(response: Plugin.Response?, why: string?): string
	if response == nil then
		return why or "no answer"
	end
	if response.status == UNAUTHORIZED then
		return if string.find(response.body, NOT_A_MEMBER, 1, true)
			then "this character isn't in the group"
			else "wrong group name or token"
	end
	return `the site answered {response.status}`
end

local function check_member(group: Group.Group, character: string)
	ask(group, `am-i-in-group?member_name={encoded(character)}`, nil, function(response, why)
		if response and response.ok then
			is_member, problem = true, nil
			next_ms = 0
			print("Uploading to the group.")
		else
			fail(describe(response, why))
		end
	end)
end

local function stored_log(members: any, character: string): any
	for _, member in members do
		if type(member) == "table" and type(member.name) == "string" then
			if string.lower(member.name) == string.lower(character) then
				return member[CollectionLog.KEY]
			end
		end
	end
	return nil
end

local function merge_log(group: Group.Group, character: string)
	ask(group, `get-group-data?from_time={START_OF_TIME}`, nil, function(response, why)
		if response and response.ok and type(response.data) == "table" then
			CollectionLog.merge(stored_log(response.data, character))
			return
		end
		is_merge_refused = why ~= nil and string.find(why, TOO_LARGE, 1, true) ~= nil
		next_merge_ms = Host.time() + MERGE_RETRY_MS
		print(`Couldn't read the site's collection log: {describe(response, why)}`)
	end)
end

local function upload(group: Group.Group, body: string)
	ask(group, "update-group-member", body, function(response, why)
		if response and response.ok then
			Uploads.confirm()
			uploaded_ms, problem = Host.time(), nil
			return
		end
		Uploads.restore()
		if response and response.status == UNAUTHORIZED then
			is_member = false
		end
		fail(describe(response, why))
	end)
end

function Server.step(character: string)
	local group = Group.current()
	local now_ms = Host.time()
	if group == nil or is_busy or now_ms < next_ms then
		return
	end
	next_ms = now_ms + UPLOAD_EVERY_MS
	if not is_member then
		check_member(group, character)
	elseif CollectionLog.needs_merge() and not is_merge_refused and now_ms >= next_merge_ms then
		merge_log(group, character)
	else
		local body = Uploads.take(character)
		if body then
			upload(group, body)
		end
	end
end

function Server.restart()
	session += 1
	is_busy, is_member, is_merge_refused = false, false, false
	next_ms, next_merge_ms = 0, 0
	uploaded_ms, problem = nil, nil
end

function Server.replace_log()
	is_merge_refused = false
	CollectionLog.merge(nil)
end

function Server.is_member(): boolean
	return is_member
end

function Server.is_merge_refused(): boolean
	return is_merge_refused
end

function Server.problem(): string?
	return problem
end

function Server.seconds_since_upload(): number?
	return if uploaded_ms then (Host.time() - uploaded_ms) // 1000 else nil
end

return Server
