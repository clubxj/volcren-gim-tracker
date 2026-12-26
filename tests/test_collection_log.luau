--!strict
local Harness = require("./harness")
local contains, equal, lacks = Harness.contains, Harness.equal, Harness.lacks
local Game = Harness.Game

local stored: { number }? = { 11286, 2, 4151, 9 }
local data_status: number? = 200

local function reply(request: any): Harness.Reply?
	if string.find(request.url, "get-group-data", 1, true) then
		if data_status == nil then
			return nil
		end
		local members = { { name = "@SHARED" }, { name = "Iron Tester", collection_log_v2 = stored } }
		return { status = data_status, data = members }
	end
	return { status = 200 } :: Harness.Reply
end

local function run(ms: number): string
	local since = #Game.requests
	Harness.run(ms, reply)
	return table.concat(Harness.uploads(since), "\n")
end

local function open_log(is_other: boolean, page: { [number]: { number } })
	Game.varbits[12061] = if is_other then 1 else 0
	Game.groups = { 621 }
	Game.containers[620] = Harness.slots(page, 10)
end

Harness.setup("Iron Tester")
Harness.start()
Harness.join("g", "t", "")
run(6000)

open_log(true, { [0] = { 20997, 1 } })
equal(run(4000), "")
Game.groups = {}
run(1000)

Game.varbits[12061] = 0
Game.groups = { 621 }
equal(run(4000), "")

data_status = 500
Game.containers[620] = Harness.slots({ [0] = { 4151, 3 }, [1] = { 6585, 1 } }, 10)
Game.state.position.x = 3300
local held = run(5000)
lacks(held, "collection_log_v2")
contains(held, "coordinates")
data_status = 200
equal(run(50000), "")
contains(run(20000), '"collection_log_v2":[4151,9,6585,1,11286,2]')
lacks(run(3000), "20997")

Game.children["621:85"] = {
	{ item_id = 4151, item_quantity = 12 },
	{ item_id = 12934, item_quantity = 1 },
	{ item_id = 536, item_quantity = 40 },
}
contains(run(3000), '"collection_log_v2":[536,40,4151,12,6585,1,11286,2]')
assert(Harness.shows("Items known 4"), "the panel counts the items")
equal(#Game.saved["collection-log-iron_tester"], 8)

print("done")
