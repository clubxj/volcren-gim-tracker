--!strict
local Fake = require("@volcren/fake_globals")
local QuestNames = require("../plugin/data/quests")
local SkillNames = require("../plugin/data/skills")

local Game = Fake.Game

local Harness = { Game = Game }

export type Reply = { status: number, body: string?, data: any }

local STEP_MS = 100
local UPDATE_MS = 200
local QUEST_VARP = 3000
local TOWN = { x = 3200, y = 3210, plane = 0, local_x = 0, local_y = 0 }
local INT, STRING = 0, 36

local plugin: any = nil
local answered = 0
local next_update_ms = 0

type Instruction = { number }

local function script(instructions: { Instruction }, switch: { [number]: number }?): string
	local parts: { string } = { "\0" }
	for _, instruction in instructions do
		local op, value = instruction[1], instruction[2] or 0
		local is_byte = op == 21 or op > 100
		table.insert(parts, string.pack(if is_byte then ">I2I1" else ">I2i4", op, value))
	end
	table.insert(parts, string.pack(">i4I2I2I2I2I2I2", #instructions, 0, 0, 0, 0, 0, 0))
	local tables = "\0"
	if switch then
		local cases: { string } = {}
		for key, jump in switch do
			table.insert(cases, string.pack(">i4i4", key, jump))
		end
		tables = `\1{string.pack(">I2", #cases)}{table.concat(cases)}`
	end
	table.insert(parts, tables)
	table.insert(parts, string.pack(">I2", #tables))
	return table.concat(parts)
end

local function varp_switch(varps: { [number]: number }): string
	local instructions: { Instruction } = { { 33, 0 }, { 60, 0 } }
	local switch: { [number]: number } = {}
	for key, varp in varps do
		switch[key] = #instructions - 2
		table.insert(instructions, { 1, varp })
		table.insert(instructions, { 21 })
	end
	return script(instructions, switch)
end

local function quest_row(name: string): string
	local function column(id: number, kind: number, value: string): string
		return `{string.pack(">I1I1I1I1", id, 1, kind, 1)}{value}`
	end
	local columns = column(2, STRING, `{name}\0`)
		.. column(18, INT, string.pack(">i4", 0))
		.. column(19, INT, string.pack(">i4", 2))
	return `\3\3{columns}\255\0`
end

local function add_quests()
	local column_reads: { Instruction } = {}
	for _, column in { 3, 18, 19 } do
		table.insert(column_reads, { 0, column * 16 })
		table.insert(column_reads, { 33, 0 })
		table.insert(column_reads, { 7502 })
	end
	table.insert(column_reads, { 40, 4024 })
	Game.files["12:4029:0"] = script(column_reads)
	local varps: { [number]: number } = {}
	for index, name in QuestNames do
		varps[index] = QUEST_VARP + index
		Game.files[`2:38:{index}`] = quest_row(name)
	end
	Game.files["12:4024:0"] = varp_switch(varps)
end

local function entries(values: { [number]: number }): any
	local list: { any } = {}
	for key, value in values do
		table.insert(list, { key = key, value = value })
	end
	return { key_type = "i", value_type = "i", default = -1, entries = list }
end

function Harness.quest(index: number, stage: number)
	Game.varps[QUEST_VARP + index] = stage
end

function Harness.note(id: number, unnoted: number)
	Game.files[`2:10:{id}`] = string.pack(">I1I2I1I2I1", 97, unnoted, 98, 799, 0)
end

function Harness.slots(items: { [number]: { number } }, size: number): { any }
	local slots: { any } = {}
	for slot = 0, size - 1 do
		local item = items[slot]
		slots[slot + 1] = { slot = slot, id = if item then item[1] else -1, quantity = if item then item[2] else 0 }
	end
	return slots
end

function Harness.log_in(name: string)
	local skills: { any } = {}
	for index, skill in SkillNames do
		table.insert(skills, { name = skill, level = 50, real_level = 60, xp = 1000 + index })
	end
	Game.state = {
		game_state = 30,
		player_name = name,
		account_name = string.lower((string.gsub(name, "[ %-]", "_"))),
		position = table.clone(TOWN),
		skills = skills,
		run_energy = 8050,
	}
end

function Harness.setup(name: string)
	Harness.log_in(name)
	Game.worlds = {
		open = false,
		current = 302,
		worlds = { { id = 302, types = 1 }, { id = 502, types = 1 + bit32.lshift(1, 30) } },
	}
	Game.varbits[1777] = 4
	add_quests()
	Game.enums[982] = entries({ [1] = 556, [2] = 555 })
	Game.enums[4826] = entries({ [0] = 900 })
	Game.enums[4829] = entries({ [0] = 901 })
	Game.enums[900] = entries({ [1] = 143, [4] = 2434 })
	Game.enums[901] = entries({ [1] = 91 })
	Game.files["12:3750:0"] = varp_switch({ [900] = 4287, [901] = 4288 })
	Game.containers[93] = Harness.slots({ [0] = { 995, 1000 }, [27] = { 385, 1 } }, 28)
	Game.containers[94] = Harness.slots({ [3] = { 4151, 1 } }, 14)
end

function Harness.start()
	plugin = require("../plugin/main") :: any
end

function Harness.items(): ({ any }, { [number]: any })
	return plugin.render()
end

function Harness.shows(text: string): boolean
	local items = Harness.items()
	local seen: { string } = {}
	for _, item in items do
		for _, content in item :: any do
			if type(content) == "table" then
				table.insert(seen, `{content.text or content.label or content.title or ""} {content.value or ""}`)
			end
		end
	end
	return string.find(table.concat(seen, " "), text, 1, true) ~= nil
end

function Harness.use(kind: string, name: string, text: string?)
	local items, handlers = Harness.items()
	for index, item in items do
		local control = (item :: any)[kind]
		if control and (control.name == name or control.text == name) then
			handlers[index](0, text or "")
			return
		end
	end
	error(`the panel has no {kind} "{name}"`, 2)
end

function Harness.join(name: string, token: string, server: string)
	Harness.use("edit", "Group name", name)
	Harness.use("edit", "Group token", token)
	Harness.use("edit", "Server (blank: groupiron.men)", server)
	Harness.use("button", "Save")
end

function Harness.run(ms: number, reply: (request: Fake.Request) -> Reply?)
	local until_ms = Game.now_ms + ms
	while Game.now_ms < until_ms do
		Game.now_ms += STEP_MS
		if Game.now_ms >= next_update_ms then
			next_update_ms = Game.now_ms + UPDATE_MS
			plugin.update()
		end
		while answered < #Game.requests do
			answered += 1
			local answer = reply(Game.requests[answered])
			if answer then
				plugin.answer(answered, {
					ok = answer.status >= 200 and answer.status < 300,
					status = answer.status,
					headers = {},
					body = answer.body or "",
					data = answer.data,
				})
			else
				plugin.answer(answered, nil, "no answer, is the loader open?")
			end
		end
	end
end

function Harness.uploads(since: number): { string }
	local bodies: { string } = {}
	for index = since + 1, #Game.requests do
		if Game.requests[index].body then
			table.insert(bodies, Game.requests[index].body :: string)
		end
	end
	return bodies
end

function Harness.contains(text: string, part: string)
	if string.find(text, part, 1, true) == nil then
		error(`expected {part}\nin {text}`, 2)
	end
end

function Harness.lacks(text: string, part: string)
	if string.find(text, part, 1, true) then
		error(`didn't expect {part}\nin {text}`, 2)
	end
end

function Harness.equal(found: any, wanted: any)
	if found ~= wanted then
		error(`expected {tostring(wanted)}, found {tostring(found)}`, 2)
	end
end

return Harness
