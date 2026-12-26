--!strict
local Harness = require("./harness")
local contains, equal, lacks = Harness.contains, Harness.equal, Harness.lacks
local Game = Harness.Game

local TOKEN = "secret-token"
local status = 200
local member_status = 200

local function reply(request: any): Harness.Reply?
	equal(request.headers.Authorization, TOKEN)
	if string.find(request.url, "am-i-in-group", 1, true) then
		return { status = member_status, body = "Player is not a member of this group" } :: Harness.Reply
	end
	return { status = status } :: Harness.Reply
end

local function run(ms: number): string
	local since = #Game.requests
	Harness.run(ms, reply)
	return table.concat(Harness.uploads(since), "\n")
end

Harness.setup("Iron Tester")
Harness.quest(1, 2)
Harness.quest(2, 1)
Game.varps[1196] = 7
Game.varbits[3609] = 1
Game.varbits[29], Game.varbits[1624] = 2, 500
Game.varps[4142], Game.varps[4141] = 892, 40
Harness.start()

run(5000)
equal(#Game.requests, 0)
assert(Harness.shows("Your group"), "without a group the panel asks for one")

Harness.join("My Group", TOKEN, "")
local first = run(6000)
equal(Game.requests[1].url, "https://groupiron.men/api/group/My%20Group/am-i-in-group?member_name=Iron%20Tester")
equal(Game.requests[2].url, "https://groupiron.men/api/group/My%20Group/update-group-member")
contains(first, '{"name":"Iron Tester",')
contains(first, '"stats":[50,60,50,60,8050,100,302]')
contains(first, '"coordinates":[3200,3210,0,0]')
contains(first, '"skills":[1001,1002,')
contains(first, '"quests":[2,0,1,1,')
contains(first, '"diary_vars":[7,0,')
contains(first, '"rune_pouch":[555,500,-1,0,-1,0,-1,0]')
contains(first, '"quiver":[892,40]')
contains(first, '"inventory":[995,1000,0,0,')
contains(first, ",385,1]")
contains(first, '"equipment":[0,0,0,0,0,0,4151,1,')
for _, key in { "bank", "seed_vault", "shared_bank", "potion_storage", "deposited", "interacting", "collection_log_v2" } do
	lacks(first, `"{key}"`)
end
assert(Harness.shows("Uploading"), "the panel says it uploads")
assert(not Harness.shows(TOKEN), "the panel never shows the token")

equal(run(5000), "")

Game.state.position.x = 3201
equal(run(2000), '{"name":"Iron Tester","coordinates":[3201,3210,0,0]}')

Harness.note(996, 385)
Game.placeholders[14001] = true
Game.containers[95] = Harness.slots({ [0] = { 995, 5 }, [1] = { 14001, 1 }, [2] = { 89, 1 }, [3] = { 4151, 2 } }, 5)
Game.varps[4287], Game.varps[4288] = 9, 0
equal(run(3000), "")
Game.groups = { 12 }
local bank = run(3000)
contains(bank, '"bank":[995,5,88,1,4151,2]')
contains(bank, '"potion_storage":[143,9]')
Game.groups = {}
run(3000)

Game.groups = { 192 }
run(1000)
Game.containers[93] = Harness.slots({ [0] = { 995, 400 }, [1] = { 996, 3 } }, 28)
local deposit = run(2000)
contains(deposit, '"deposited":[995,600]')
contains(deposit, '"inventory":[995,400,385,3,0,0,')
Game.groups = {}
run(3000)
Game.containers[93] = Harness.slots({ [0] = { 995, 100 } }, 28)
lacks(run(3000), "deposited")

Game.containers[659] = Harness.slots({ [0] = { 4151, 1 } }, 80)
equal(run(2000), "")
Game.widgets["293:1"] = { text = "Saving...", hidden = false }
contains(run(2000), '"shared_bank":[4151,1]')
Game.widgets["293:1"] = nil

Game.containers[626] = Harness.slots({ [0] = { 5291, 12 } }, 10)
contains(run(2000), '"seed_vault":[5291,12]')

Game.widgets["303:9"] = { text = "<col=ff9040>Goblin</col>", hidden = false }
Game.widgets["303:21"] = { text = "3 / 5", hidden = false }
Game.npcs = {
	{ name = "Goblin", x = 3230, y = 3210 },
	{ name = "Goblin", x = 3203, y = 3211 },
	{ name = "Man", x = 3201, y = 3210 },
}
local fight = run(3000)
contains(fight, '"interacting":{"name":"Goblin","scale":5,"ratio":3,"location":{"x":3203,"y":3211,"plane":0}}')
Game.widgets, Game.npcs = {}, {}
run(2000)

Game.groups = { 192 }
run(1000)
status = 500
Game.containers[93] = Harness.slots({}, 28)
contains(run(1500), '"deposited":[995,100]')
Game.groups = {}
assert(Harness.shows("Not uploading: the site answered 500."), "the panel says what is wrong")
status = 200
equal(run(7000), "")
local again = run(5000)
contains(again, '"deposited":[995,100]')
contains(again, '"bank":[995,5,88,1,4151,2]')
contains(again, '"quests":')
lacks(run(5000), "deposited")

status, member_status = 401, 401
Game.state.position.x = 3202
run(2000)
status = 200
local since = #Game.requests
equal(run(12000), "")
contains(Game.requests[since + 1].url, "am-i-in-group")
assert(Harness.shows("this character isn't in"), "the panel says the character isn't a member")
member_status = 200
contains(run(12000), '"coordinates":[3202,3210,0,0]')

print("done")
