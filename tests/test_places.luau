--!strict
local Harness = require("./harness")
local contains, equal, lacks = Harness.contains, Harness.equal, Harness.lacks
local Game = Harness.Game

local function reply(_: any): Harness.Reply?
	return { status = 200 } :: Harness.Reply
end

local function run(ms: number): string
	local since = #Game.requests
	Harness.run(ms, reply)
	return table.concat(Harness.uploads(since), "\n")
end

local function log_out()
	local state = Game.state
	Game.state = { game_state = 10 }
	run(1000)
	Game.state = state
end

Harness.setup("Iron Tester")
Harness.start()
Harness.join("g", "t", "my.server.net/")
Game.worlds.worlds = {}
equal(run(8000), "")
assert(Harness.shows("Waiting to learn"), "an unknown world isn't uploaded")

Game.worlds.worlds = { { id = 302, types = 1 }, { id = 502, types = 1 + bit32.lshift(1, 30) } }
contains(run(8000), '"stats"')
contains(Game.requests[1].url, "https://my.server.net/api/group/g/")

log_out()
Game.worlds.current = 502
Game.containers[93] = Harness.slots({ [0] = { 1, 1 } }, 28)
equal(run(8000), "")
assert(Harness.shows("Paused"), "a seasonal world isn't uploaded")

log_out()
Game.worlds.current = 302
Game.state.game_state = 25
equal(run(8000), "")
Game.state.game_state = 30
contains(run(8000), '"inventory":[1,1,')

Game.is_instance = true
Game.regions = { { 35, 88 } }
Game.state.position.x, Game.state.position.y, Game.state.position.plane = 6465, 130, 2
contains(run(2000), `"coordinates":[{35 * 64 + 1},{88 * 64 + 2},2,0]`)
Game.is_instance = false

Game.boat = { x = 3050, y = 3190 }
contains(run(2000), '"coordinates":[3050,3190,0,1]')
Game.boat = nil

local since = #Game.requests
Harness.log_in("Other Member")
local other = run(8000)
contains(Game.requests[since + 1].url, "member_name=Other%20Member")
contains(other, '{"name":"Other Member",')
contains(other, '"inventory"')
lacks(other, "Iron Tester")

for account_type = 0, 3 do
	log_out()
	since = #Game.requests
	Harness.log_in("Main Account")
	Game.varbits[1777] = account_type
	run(30000)
	equal(#Game.requests, since)
	assert(Harness.shows("Off: this account"), "the panel says why it is off")
	assert(Harness.shows("Main Account"), "the panel names the account it is off for")
end

for account_type = 4, 6 do
	log_out()
	since = #Game.requests
	Harness.log_in(`Group Iron {account_type}`)
	Game.varbits[1777] = account_type
	contains(run(8000), `"name":"Group Iron {account_type}"`)
	contains(Game.requests[since + 1].url, "am-i-in-group")
end

since = #Game.requests
Harness.log_in("Iron Tester")
Game.state.player_name = "Zezima"
local disguised = run(8000)
contains(Game.requests[since + 1].url, "member_name=iron%20tester")
lacks(disguised, "Zezima")

print("done")
