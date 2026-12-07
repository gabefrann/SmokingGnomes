-- Tests for Commendations, run with stock Lua 5.1 against the real Core.lua, Sync.lua and
-- Awards.lua. The game's functions are stood in for below.
-- Usage, from the addon folder: lua5.1 tests/awards_test.lua .

local ROOT = assert(arg[1], "pass the addon folder")
local NOW = 1796043200 -- a fixed "server time": 30 Nov 2026, 12:53 (not night)

-- ---- stand-ins for the game ----
local function noop() end
local frameMeta = { __index = function() return noop end }
function CreateFrame() return setmetatable({}, frameMeta) end
GetServerTime = function() return NOW end
GetTime = function() return NOW end
strsplit = function(sep, s)
	local out, from = {}, 1
	while true do
		local i = s:find(sep, from, true)
		if not i then out[#out + 1] = s:sub(from); break end
		out[#out + 1] = s:sub(from, i - 1)
		from = i + 1
	end
	return unpack(out)
end
C_Timer = { After = function(_, fn) fn() end, NewTicker = noop }
SOUNDKIT = { LOOT_WINDOW_COIN_SOUND = 120 }
PlaySound = noop
GetAddOnMetadata = function() return "0.22.0" end
SlashCmdList = {}
date = os.date -- the game has date() as a global

local ns = {}
local function load(file)
	local chunk = assert(loadfile(ROOT .. "/" .. file))
	chunk("SmokingGnomes", ns)
end
load("Core.lua")
load("Sync.lua")
load("Awards.lua")
local SG, Awards = ns.SG, ns.Awards

local popups = {}
ns.UI = { Notice = function(main, _, sub, note) popups[#popups + 1] = { main = main, sub = sub, note = note } end,
	Refresh = noop, RefreshSoon = noop, Toast = noop }
ns.Hall = { List = function() return SG.testHall or {} end }
ns.Bounty = { CompletedBy = function() return SG.testSpies or 0 end, OnKill = noop }
ns.Ledger = { Record = noop }
local queued = 0
ns.Sync.Queue = function() queued = queued + 1 end

-- ---- helpers ----
local passed, failed = 0, 0
local function check(name, cond)
	if cond then passed = passed + 1 else failed = failed + 1; print("FAIL: " .. name) end
end

local function fresh()
	SmokingGnomesDB = { schema = 2, players = {}, recent = {}, settings = { toast = true }, kills = {}, victims = {} }
	SG.db = SmokingGnomesDB
	SG.myName = "Lih Zaddi"
	SG.testHall, SG.testSpies = nil, nil
	popups, queued = {}, 0
end

local function kill(t, extra)
	local e = SG.me()
	e.total, e.week, e.ak = (e.total or 0) + 1, (e.week or 0) + 1, (e.ak or 0) + 1
	e.hk = (e.hk or 0) + 1
	local list = SG.db.recent[SG.myName] or {}
	SG.db.recent[SG.myName] = list
	local k = { name = "Gnome" .. #list, zone = "Ashenvale", t = t }
	for key, v in pairs(extra or {}) do k[key] = v end
	table.insert(list, 1, k)
	SG.seal(e)
	return k
end

local function has(id) return Awards.Has(SG.me().cm, id) end

-- ---- 1. retroactive pass is quiet and claims no firsts ----
fresh()
for i = 1, 12 do kill(NOW - 86400 - i * 1000) end
Awards.Check()
check("retro: First Day earned", has(1))
check("retro: Quota Met earned (12 gnomes)", has(2))
check("retro: Overtime not earned", not has(3))
check("retro: no popups", #popups == 0)
check("retro: no firsts", (SG.me().cf or 0) == 0)
check("retro: dated 'before records'", Awards.Store().at[1] == 0)

-- ---- 2. a live kill that completes Bulk Order: popup, first, date, zone ----
kill(NOW - 200); kill(NOW - 100); local k = kill(NOW, { zone = "Stranglethorn Vale" })
Awards.Check({ zone = "Stranglethorn Vale" })
check("live: Bulk Order earned", has(6))
check("live: one popup", #popups == 1 and popups[1].main == "Commendation: Bulk Order")
check("live: first in the company", Awards.Has(SG.me().cf, 6) and popups[1].note == "First in the company.")
check("live: dated now", Awards.Store().at[6] == NOW)
check("live: zone kept", Awards.Store().where[6] == "Stranglethorn Vale")
check("live: sync queued", queued > 0)

-- ---- 3. not first when a guildmate already has it ----
fresh()
Awards.Check() -- init with nothing
local other = { total = 5, week = 0, weekId = SG.weekId(), assists = 0, wa = 0, u = NOW, ak = 5, hk = 5, cm = 2 ^ 5, cf = 2 ^ 5 }
SG.db.players["Molly"] = other
kill(NOW - 200); kill(NOW - 100); kill(NOW)
Awards.Check({ zone = "Ashenvale" })
check("second: Bulk Order earned", has(6))
check("second: not first", not Awards.Has(SG.me().cf, 6))
local names, first = Awards.Holders(6)
check("holders: Molly listed and first", names[1] == "Molly" and first == "Molly")

-- ---- 4. each condition ----
fresh(); Awards.Check()
kill(NOW - 5000, { lvl = 60, myLvl = 60 })
Awards.Check({})
check("Senior Management at 60 vs 60", has(7))

fresh(); Awards.Check()
kill(NOW - 5000, { lvl = 59, myLvl = 60 })
Awards.Check({})
check("no Senior Management at 59", not has(7))

fresh(); Awards.Check()
SG.db.victims["fizz"] = { name = "Fizz", n = 6, by = { ["Lih Zaddi"] = 4, ["Lih"] = 1, ["Molly"] = 1 } }
Awards.Check()
check("Customer Retention counts first-name kills too (4 + 1)", has(8))

fresh(); Awards.Check()
for i = 1, 10 do kill(NOW - i * 4000, { zone = "Zone" .. i }) end
Awards.Check({})
check("Field Trip with 10 zones", has(9))

fresh(); Awards.Check()
for i = 1, 9 do kill(NOW - i * 4000, { zone = "Zone" .. i }) end
Awards.Check({})
check("no Field Trip with 9 zones", not has(9))
local view = Awards.View()
check("Field Trip progress 9/10", view[9].cur == 9 and view[9].goal == 10)

fresh(); Awards.Check()
kill(NOW - 5000, { zone = "Elwynn Forest" })
Awards.Check({})
check("Hostile Takeover in Elwynn Forest", has(10))

fresh(); Awards.Check()
SG.testHall = { { week = 1, winner = "Lih Zaddi" } }
Awards.Check()
check("Employee of the Week from the Hall of Fame", has(11))

fresh(); Awards.Check()
SG.testSpies = 1
Awards.Check()
check("Whistleblower from a spy claim", has(12))

fresh(); Awards.Check()
local e = SG.me(); e.ak = 100; SG.seal(e)
Awards.Check()
check("Diversified Portfolio at 100 Alliance kills", has(13))

fresh(); Awards.Check()
local night = os.time({ year = 2026, month = 11, day = 30, hour = 2, min = 30 })
kill(night)
Awards.Check({})
check("Night Shift at 2:30", has(14))

fresh(); Awards.Check()
local noon = os.time({ year = 2026, month = 11, day = 30, hour = 12 })
kill(noon)
Awards.Check({})
check("no Night Shift at noon", not has(14))

fresh(); Awards.Check()
e = SG.me(); e.total, e.hk, e.ak = 250, 250, 250; SG.seal(e)
Awards.Check()
check("Shareholder Value and CMO at 250", has(5) and has(15) and has(4))

-- ---- 5. the signed record carries cm / cf and old records still decode ----
fresh(); Awards.Check()
kill(NOW - 200); kill(NOW - 100); kill(NOW)
Awards.Check({})
e = SG.me()
local raw = SG.encode(e)
local parts = { strsplit("|", raw) }
check("record has 20 fields", #parts == 20)
local back = SG.decode(SG.myName, raw, SG.sign(SG.myName, raw))
check("cm survives encode/decode", back and back.cm == e.cm and back.cf == e.cf)
local old18 = table.concat({ unpack(parts, 1, 18) }, "|")
local d18 = SG.decode("Old Timer", old18, SG.sign("Old Timer", old18))
check("18-field record from 0.21 still accepted, with no commendations", d18 and d18.cm == 0 and d18.cf == 0)

-- ---- 6. plausibility ----
check("plausible: own record", Awards.Plausible(back))
check("implausible: Quota Met with 3 gnomes", not Awards.Plausible({ total = 3, ak = 3, hk = 3, cm = 2 ^ 1 + 1, cf = 0 }))
check("implausible: first without earning", not Awards.Plausible({ total = 3, ak = 3, hk = 3, cm = 1, cf = 2 ^ 5 }))
check("implausible: unknown bit", not Awards.Plausible({ total = 300, ak = 300, hk = 300, cm = 2 ^ 15, cf = 0 }))
check("implausible: CMO with 249 honorable", not Awards.Plausible({ total = 300, ak = 300, hk = 249, cm = 2 ^ 14, cf = 0 }))
check("lost: dropping a bit", Awards.Lost({ cm = 3 }, { cm = 1 }))
check("not lost: adding a bit", not Awards.Lost({ cm = 1 }, { cm = 3 }))

-- ---- 7. tooltip line and latest / next ----
check("tooltip line", Awards.TooltipLine({ cm = 2 ^ 0 + 2 ^ 5, cf = 2 ^ 5 }) == "Commendations: 2 of 15  ·  1 first")
check("no tooltip line without commendations", Awards.TooltipLine({ cm = 0 }) == nil)
local v = Awards.View()
local latest, nextUp = Awards.Latest(v)
check("latest is Bulk Order", latest and latest.a.id == 6)
check("next is the closest one", nextUp ~= nil and not nextUp.earned)

-- ---- 8. a second check changes nothing ----
local before = SG.me().cm
local q = queued
Awards.Check()
check("idempotent", SG.me().cm == before and queued == q)

print(("%d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
