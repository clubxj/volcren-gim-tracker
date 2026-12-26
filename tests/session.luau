--!strict
local Harness = require("./harness")
local Game = Harness.Game

local group, token, server = ...

local function reply(request: any): Harness.Reply?
	local data = if string.find(request.url, "get-group-data", 1, true) then {} else nil
	return { status = 200, data = data }
end

Harness.setup("Iron Tester")
Harness.quest(3, 2)
Game.varps[1196] = 7
Harness.start()
Harness.join(group, token, server)
Harness.run(6000, reply)

Game.containers[95] = Harness.slots({ [0] = { 995, 5 }, [1] = { 4151, 2 } }, 5)
Game.varps[4287] = 9
Game.groups = { 12 }
Harness.run(3000, reply)
Game.groups = { 192 }
Harness.run(3000, reply)
Game.containers[93] = Harness.slots({ [0] = { 995, 400 } }, 28)
Harness.run(2000, reply)

Game.containers[659] = Harness.slots({ [0] = { 561, 1000 } }, 80)
Game.containers[626] = Harness.slots({ [0] = { 5291, 12 } }, 10)
Harness.run(1000, reply)
Game.widgets["293:1"] = { text = "Saving...", hidden = false }
Harness.run(2000, reply)

Game.groups = { 621 }
Game.containers[620] = Harness.slots({ [0] = { 11286, 1 }, [1] = { 6585, 2 } }, 10)
Harness.run(5000, reply)

Game.widgets["303:9"] = { text = "Goblin", hidden = false }
Game.widgets["303:21"] = { text = "3 / 5", hidden = false }
Game.npcs = { { name = "Goblin", x = 3203, y = 3211 } }
Harness.run(2000, reply)

for _, request in Game.requests do
	print(table.concat({ request.method, request.url, request.headers.Authorization, request.body or "" }, "\t"))
end
