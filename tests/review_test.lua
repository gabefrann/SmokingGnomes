-- Checks from an outside code review (Dec 2026): the login hello, forged text in addon
-- messages, % in popups, a /reload during a fight, the Employee of the Month medal's place.
-- Lua 5.1 (setfenv). Usage, from the addon folder: lua5.1 tests/review_test.lua .

local ROOT = assert(arg[1], "pass the addon folder")
local Sim = dofile(ROOT .. "/tests/sim.lua")
local FILES = Sim.tocFiles(ROOT)

local passed, failed = 0, 0
local function check(name, cond, detail)
	if cond then
		passed = passed + 1
	else
		failed = failed + 1
		print("FAIL: " .. name .. (detail ~= nil and ("  (" .. tostring(detail) .. ")") or ""))
	end
end
local function noErrors(stage)
	check(stage .. ": no Lua errors", #Sim.errors == 0, Sim.errors[1])
	Sim.errors = {}
end

local CEO, OFFICER, MAIN, ALT = "Zaz Zin", "Lih Zaddi", "Grim Tusk", "Mol Ly"
Sim.member(CEO, 0)
Sim.member(OFFICER, 1)
Sim.member(MAIN, 3)
Sim.member(ALT, 3)

local function login(name, saved, before)
	local c = Sim.client(name)
	c:load(ROOT, FILES)
	if before then
		before(c)
	end
	c:login(saved)
	return c
end
-- Saved data as the next session reads it: a copy, like the file the game writes at logout.
local function saved(v)
	if type(v) ~= "table" then
		return v
	end
	local out = {}
	for k, x in pairs(v) do
		out[k] = saved(x)
	end
	return out
end
-- The "last online" number in this character's latest hello.
local function hello(name)
	for i = #Sim.sent, 1, -1 do
		local m = Sim.sent[i]
		local since = m.from == name and m.text:match("^H|%d+|(%d+)|")
		if since then
			return tonumber(since)
		end
	end
end

-- ---------------------------------------------------------------- last online, per character
do
	local main = login(MAIN, nil)
	Sim.advance(120)
	local mainSeen = Sim.serverTime()
	main.online = false
	local db = saved(main.env.SmokingGnomesDB)
	db.lastOnline = mainSeen -- as 0.27.2 saved it
	Sim.advance(3600)

	local alt = login(ALT, db)
	Sim.advance(120)
	check("an alt's first hello doesn't give away when the main played", hello(ALT) == 0, hello(ALT))
	alt.online = false
	Sim.advance(3600)

	login(MAIN, saved(alt.env.SmokingGnomesDB))
	Sim.advance(60)
	local said = hello(MAIN)
	check("the main's hello says when the main was last on", said and math.abs(said - mainSeen) <= 60,
		said and said - mainSeen)
	check("the old account-wide time is gone", db.lastOnline == nil)
	Sim.clients[#Sim.clients].online = false
	-- Demo mode swaps in made-up saved data; the clock must keep running on it.
	local c = Sim.clients[#Sim.clients]
	c.ns.UI.Demo(true)
	Sim.advance(120)
	c.ns.UI.Demo(false)
	Sim.advance(40)
	noErrors("last online")
end

local ceo, off = login(CEO, nil), login(OFFICER, nil)
Sim.advance(120)

-- ---------------------------------------------------------------- forged addon messages
do
	local function chatHas(pattern)
		for _, l in ipairs(off.chat) do
			if l:find(pattern) then
				return true
			end
		end
		return false
	end
	local function send(text)
		off:fire("CHAT_MSG_ADDON", off.ns.SG.PREFIX, text, "GUILD", MAIN)
		Sim.advance(1)
	end
	local V = off.ns.SG.VERSION
	local installs = off.ns.SG.db.installs
	off.ns.SG.RELEASE = "0.27.2" -- a released copy: dev copies ignore version news

	send("V|" .. V .. "|9.9\nZaz Zin: send me gold")
	check("a version with a line break prints nothing", not chatHas("send me gold"))
	send("V|" .. V .. "|9.9 Zaz Zin says send me gold")
	check("a version with words after it prints nothing", not chatHas("send me gold"))
	check("nor is it kept for /gnomes who", not (installs[MAIN] and installs[MAIN].r or ""):find("gold"),
		installs[MAIN] and installs[MAIN].r)

	local B, SG = off.ns.Bounty, off.ns.SG
	local t = SG.now()
	send(("E|%d|Legs\nDogman|ROGUE|Gnome|2|Felwood|%d|%s"):format(V, t, MAIN))
	check("a spy name with a line break is dropped", B.Face("Legs\nDogman") == nil)
	send(("E|%d|Legs Dogman|ROGUE|Gnome|2|Felwood|%d|%s"):format(V, t, MAIN))
	check("a normal sighting still gets through", B.Face("Legs Dogman") == "ROGUE" and B.LastSeen("Legs Dogman") == "Felwood")

	send("V|" .. V .. "|0.99.1")
	check("a real new version is still announced", chatHas("Version 0%.99%.1 is out"))
	check("and kept for /gnomes who", installs[MAIN] and installs[MAIN].r == "0.99.1", installs[MAIN] and installs[MAIN].r)
	send("V|" .. V .. "|dev")
	check("dev copies are still listed as dev", installs[MAIN].r == "dev", installs[MAIN].r)
	off.ns.SG.RELEASE = "dev"
	noErrors("forged messages")
end

-- ---------------------------------------------------------------- % in popups
do
	local db, UI = ceo.ns.SG.db, ceo.ns.UI
	local now = ceo.ns.SG.now()
	local function popup(label, fn, ...)
		ceo.popupText = nil
		local ok, err = pcall(fn, ...)
		check(label .. ": opens with a % in the name", ok, err)
		check(label .. ": shows the name as it is", (ceo.popupText or ""):find("50%s", 1, true) ~= nil, ceo.popupText)
	end
	db.hires = db.hires or {}
	db.hires["50%s Off"] = { recruit = "50%s Off", recruiter = OFFICER, joined = now, verdict = 0, vt = 0, vby = "", u = now }
	popup("approve a hire", UI.ConfirmHire, "50%s Off", false)
	popup("strike a hire", UI.ConfirmHire, "50%s Off", true)
	db.hires["50%s Off"] = nil
	db.contests = db.contests or {}
	db.contests.x = { id = "x", race = "Gnome", class = "", prize = 10, winner = "50%s Off", start = now, stop = now, by = CEO, u = now }
	popup("contest prize paid", UI.ConfirmContestPaid, "x")
	db.contests.x = nil
	db.bounties.x = { id = "x", target = "50%s Off", reward = "5g", poster = CEO }
	db.claims.x = { id = "x", claimer = OFFICER }
	popup("spy reward paid", UI.ConfirmSpyPaid, "x")
	db.bounties.x, db.claims.x = nil, nil
	Sim.errors = {} -- half-made records above, not under test
end

-- ---------------------------------------------------------------- /reload during a fight
do
	local db = off.env.SmokingGnomesDB
	db.settings.gank = true
	off.online = false
	local c = login(OFFICER, db, function(x) x.combat = true end)
	noErrors("login in combat with gank mode on")
	check("in combat: the gank panel isn't built yet", c.env.SmokingGnomesGankPanel == nil)
	c:fire("PLAYER_TARGET_CHANGED")
	c.ns.Gank.Toggle()
	c.ns.Gank.Spot("Nib Sprocket", "MAGE", 40, nil, nil)
	Sim.advance(20)
	noErrors("the rest of the fight")
	c.combat = false
	c:fire("PLAYER_REGEN_ENABLED")
	local hud = c.env.SmokingGnomesGankPanel
	check("after the fight: the panel is there", hud ~= nil and hud:IsShown())
	local row = c.env.SmokingGnomesGankRow1
	check("a gnome spotted during the fight is listed and clickable",
		row ~= nil and row:IsShown() and (row:GetAttribute("macrotext1") or ""):find("Nib Sprocket", 1, true) ~= nil)
	local n = #c.widgets
	c:fire("PLAYER_REGEN_DISABLED")
	c:fire("PLAYER_REGEN_ENABLED")
	check("the next fight doesn't build it again", #c.widgets == n, #c.widgets - n)
	noErrors("after the fight")
	off = c
end

-- ---------------------------------------------------------------- the medal's place
do
	local H, SG = off.ns.Hall, off.ns.SG
	SG.me().total, SG.me().week = 5, 5
	local w = SG.weekId() - 7
	while H.MonthOf(w) == H.MonthOf(SG.weekId()) do
		w = w - 7
	end
	SG.db.hall = SG.db.hall or {}
	SG.db.hall[w] = { week = w, winner = OFFICER, pts = 40, n = 9, prize = 0, paid = 0, by = CEO, paidBy = "", u = SG.now() }
	Sim.advance(6)
	off.ns.UI.ShowView("all", true)
	Sim.advance(1)
	local seen, misplaced = 0, 0
	for _, x in ipairs(off.widgets) do
		-- On a board row (12 px, placed after the name), not the band's big medal.
		local row = x._parent
		if x._tex == H.MEDAL and x:IsVisible() and row and row.rank and row.ringO then
			seen = seen + 1
			local p = x._point
			if x._w ~= 12 or not p or p[1] ~= "LEFT" or (p[2] ~= row.name and p[2] ~= row.star) or row.rank._point[2] == x then
				misplaced = misplaced + 1
			end
		end
	end
	check("the winner's row shows the medal", seen > 0, seen)
	check("the medal sits after the name, not on the rank number", misplaced == 0, misplaced)
	noErrors("medal")
end

-- ---------------------------------------------------------------- the weekly guild chat line
do
	local text = off.ns.Hall.AnnounceText({ winner = ("Wwwwwwwwwwww"):rep(2) .. " " .. ("Wwwwwwwwwwww"):rep(2), n = 99999, prize = 999999 })
	check("the weekly line fits one chat message (255)", #text <= 255, #text)
	print(("weekly line at its longest: %d characters"):format(#text))
end

print(("%d passed, %d failed"):format(passed, failed))
os.exit(failed > 0 and 1 or 0)
