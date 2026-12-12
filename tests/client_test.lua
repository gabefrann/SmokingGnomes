-- The whole addon in simulated game clients: log in, sync over the guild channel, fire
-- the game's events, open every window, run contests, the recruiting race (with its level
-- bar), Employee of the Month, the staff survey and the company bulletin, and check the
-- performance guards.
-- Lua 5.1 (setfenv).
-- Usage, from the addon folder: lua5.1 tests/client_test.lua .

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
local function try(label, fn, ...)
	local ok, err = pcall(fn, ...)
	if not ok then
		Sim.report(label, err)
	end
	return ok, err
end

-- ---------------------------------------------------------------- the guild
local CEO, OFFICER, EMPLOYEE = "Zaz Zin", "Lih Zaddi", "Grim Tusk"
Sim.member(CEO, 0)
Sim.member(OFFICER, 1)
Sim.member(EMPLOYEE, 3)
Sim.member("Mol Ly", 3, { note = "Grim's alt" })
for i = 1, 160 do
	Sim.member(("Grunt%03d Smith"):format(i), 3, { online = i % 4 == 0, days = i % 20 })
end
Sim.member("Bare", 3) -- a roster name without a surname

local ceo = Sim.client(CEO)
local off = Sim.client(OFFICER)
local emp = Sim.client(EMPLOYEE, { class = "ROGUE", race = "Undead" })
local ALL = { ceo, off, emp }

for _, c in ipairs(ALL) do
	c:load(ROOT, FILES)
	-- Record every popup (and still draw it).
	local UI = c.ns.UI
	local notice, toast = UI.Notice, UI.Toast
	UI.Notice = function(main, color, sub, note)
		c.popups[#c.popups + 1] = table.concat({ tostring(main), tostring(sub), tostring(note) }, " | ")
		return notice(main, color, sub, note)
	end
	UI.Toast = function(e, info)
		c.popups[#c.popups + 1] = "TOAST " .. tostring(info and info.victim) .. " | " .. tostring(info and info.contest)
		return toast(e, info)
	end
end
noErrors("load")

local function popup(c, pattern)
	for _, p in ipairs(c.popups) do
		if p:find(pattern) then
			return p
		end
	end
	return nil
end

for _, c in ipairs(ALL) do
	c:login(nil)
end
Sim.advance(200)
noErrors("login and first sync")
for _, c in ipairs(ALL) do
	check(c.name .. " knows the guild master", c.ns.SG.guildMaster == CEO, c.ns.SG.guildMaster)
	check(c.name .. " has the whole roster", c.ns.SG.roster and c.ns.SG.roster["Grunt160 Smith"] == 3)
end

-- ---------------------------------------------------------------- kills and sync
local function kill(c, guid)
	local u = Sim.units[guid]
	c:setUnit("target", guid)
	c:fire("PLAYER_TARGET_CHANGED")
	u.dead = true
	c:fire("PARTY_KILL", c.guid, guid)
	c:setUnit("target", nil)
	u.dead = false
end

local gnome1 = Sim.unit("Fizz Bang", "MAGE", "Gnome", 60)
local gnome2 = Sim.unit("Tink Gear", "WARRIOR", "Gnome", 59)
local elf1 = Sim.unit("Thal Moon", "HUNTER", "NightElf", 60)
kill(off, gnome1)
kill(off, elf1)
kill(emp, gnome2)
Sim.advance(90)
noErrors("kills")

local offMe, empMe = off.ns.SG.me(), emp.ns.SG.me()
check("officer's gnome counted", offMe.total == 1, offMe.total)
check("officer's Night Elf counted as an Alliance kill", (offMe.ak or 0) >= 2, offMe.ak)
check("employee's gnome counted", empMe.total == 1, empMe.total)
check("gnome kill popup shown", popup(off, "^TOAST Fizz Bang") ~= nil)
for _, c in ipairs(ALL) do
	local o, e = c.ns.SG.db.players[OFFICER], c.ns.SG.db.players[EMPLOYEE]
	check(c.name .. " has the officer's numbers", o and o.total == 1, o and o.total)
	check(c.name .. " has the employee's numbers", e and e.total == 1, e and e.total)
	check(c.name .. " has the kill in the company ledger", c.ns.SG.db.victims and next(c.ns.SG.db.victims) ~= nil)
end

-- ---------------------------------------------------------------- every window
local VIEWS = { "week", "all", "hiring", "pvp", "zones", "contest", "mine", "awards", "payroll", "recall", "settings",
	"help", "welcome", "week" }
local function everyView(c, label)
	for _, v in ipairs(VIEWS) do
		try(c.name .. " view " .. v .. " (" .. label .. ")", c.ns.UI.ShowView, v, true)
		Sim.advance(1)
	end
end
for _, c in ipairs(ALL) do
	everyView(c, "live")
	try(c.name .. " memo", c.ns.UI.ShowMemo)
	Sim.advance(1)
end
noErrors("every view and the memo")
check("officer's Production Report lists the officer", off:shows("Lih Zaddi"))

-- Demo mode: the made-up company, every view, then back.
local realMe, realCEO = off.ns.SG.myName, off.ns.SG.guildMaster
try("demo on", off.ns.UI.Demo, true)
Sim.advance(1)
check("demo mode on", off.ns.SG.demo == true)
everyView(off, "demo")
-- Screenshots show no real names: you're a made-up employee, and so is the CEO.
check("demo: you're a made-up employee", off.ns.SG.myName == "Grak Tuskborn", off.ns.SG.myName)
check("demo: the real guild master is known (so the next check means something)", realCEO ~= nil)
do
	local leaks = {}
	for _, v in ipairs(VIEWS) do
		off.ns.UI.ShowView(v, true)
		Sim.advance(1)
		for _, w in ipairs(off.widgets) do
			local t = w._text
			if t and w:IsVisible() and (t:find(realMe, 1, true) or t:find(realMe:match("^(%S+)"), 1, true)
				or (realCEO and t:find(realCEO:match("^(%S+)"), 1, true))) then
				leaks[#leaks + 1] = v .. ": " .. t
			end
		end
	end
	check("demo: no real name on any page", #leaks == 0, leaks[1])
	-- Column headings are whole on every page ("REWARD", not "REWA...").
	local cut
	local HEADINGS = {}
	for _, h in ipairs({ "REWARD", "STATUS", "POINTS", "GNOMES", "HONORABLE", "WEEK", "LIFETIME", "MONTH",
		"ALL TIME", "HIRED", "ON TRIAL", "SALARY", "PAID", "KILLS" }) do
		HEADINGS[h] = true
	end
	for _, v in ipairs(VIEWS) do
		off.ns.UI.ShowView(v, true)
		Sim.advance(1)
		for _, w in ipairs(off.widgets) do
			local t = w._text
			if t and HEADINGS[t] and w:IsVisible() and (w._w or 0) > 0 and w:GetStringWidth() > w._w + 0.01 then
				cut = cut or (v .. ": " .. t)
			end
		end
	end
	check("demo: column headings are never cut", cut == nil, cut)
end
-- One size for every name: too long for the row, it's the first name and the surname's
-- initial ("Zul'mara S."), never a smaller font or a cut.
local function nameShown(c, s)
	for _, w in ipairs(c.widgets) do
		if w._text == s and w:IsVisible() then
			return w
		end
	end
end
local function fullSize(w)
	return w and w._font and w.size and w._font[2] == w.size
end
try("demo this week", off.ns.UI.ShowView, "week", true)
Sim.advance(1)
local zm = nameShown(off, "Zul'mara S.")
check("long name with the star: first name and initial, full size", fullSize(zm), zm and zm._font[2])
-- (The sim's text widths are rough: Moonhoof Thunderhide just fits here, not in game.)
check("Moonhoof's row at full size", fullSize(nameShown(off, "Moonhoof T.") or nameShown(off, "Moonhoof Thunderhide")))
check("a name that fits stays whole", fullSize(nameShown(off, "Grimtusk Bloodfang")))
check("no shrunk Zul'mara anywhere (band included)", not nameShown(off, "Zul'mara Shadowvein"))
check("the band falls back to her first name, full size", fullSize(nameShown(off, "Zul'mara")))
try("demo all time", off.ns.UI.ShowView, "all", true)
Sim.advance(1)
local demoMedals = 0
for _, w in ipairs(off.widgets) do
	if w._tex == off.ns.Hall.MEDAL and w:IsVisible() then
		demoMedals = demoMedals + 1
	end
end
check("demo: Employee of the Month band and medal", demoMedals >= 2 and off:shows("Zul'mara"), demoMedals)
try("demo hiring", off.ns.UI.ShowView, "hiring", true)
Sim.advance(1)
check("demo: recruits in training", off:shows("in training"))
-- The goal in the band is sized for itself: it once kept the width of the name the
-- This week band had fitted ("Zul'mara") and showed "First to...".
local function goalLabel(c)
	for _, w in ipairs(c.widgets) do
		if w._text and w._text:find("^First to 10") and w:IsVisible() then
			return w
		end
	end
end
local goalFs = goalLabel(off)
check("demo: Hiring band shows the whole next goal", goalFs and not goalFs:IsTruncated(), goalFs and goalFs._text)

-- Window width (Settings): the window, the page and parts sized once all follow it.
local wset = off.ns.SG.db.settings
local frameW = off.env.SmokingGnomesFrame:GetWidth()
check("window starts at the standard width", frameW == 308, frameW)
local function widest(c)
	local best = 0
	for _, w in ipairs(c.widgets) do
		if w:IsVisible() and (w._w or 0) > best and w ~= c.env.SmokingGnomesFrame and w._kind ~= "FontString" then
			best = w._w
		end
	end
	return best
end
-- Both forms are built once, at the standard width, before it changes.
try("contest form at the standard width", off.ns.UI.ContestForm)
try("hunt form at the standard width", off.ns.UI.ShowView, "huntform", true)
Sim.advance(1)
check("the hunt form is built (and shows)", off:shows("CALL THE HUNT"))
-- Parts built the first time a form opens get the theme's colours right away (the CALL THE
-- HUNT and START CONTEST buttons were plain white on the first open).
for _, label in ipairs({ "CALL THE HUNT", "START CONTEST" }) do
	local fs
	for _, w in ipairs(off.widgets) do
		if w._text and w._text:upper() == label then
			fs = w
		end
	end
	local btn = fs and fs._parent
	local tr, tg, tb = 1, 1, 1
	if fs then
		tr, tg, tb = fs:GetTextColor()
	end
	local edge = btn and btn._edge
	check(label .. " is gold on the first open", edge ~= nil and edge[3] < 0.1 and tb < 0.1 and tr > 0.9,
		("text %.2f,%.2f,%.2f  border %s"):format(tr, tg, tb, edge and ("%.2f,%.2f,%.2f"):format(edge[1], edge[2], edge[3]) or "never set"))
end
wset.width = 1.3
try("wider window", off.ns.UI.ApplyLook)
try("wider window refresh", off.ns.UI.ShowView, "hiring", true)
Sim.advance(1)
frameW = off.env.SmokingGnomesFrame:GetWidth()
check("Window width 130% makes the window 400 wide", frameW == 400, frameW)
check("the page follows the wider window", widest(off) > 300, widest(off))
goalFs = goalLabel(off)
check("wider window: the goal still fits", goalFs and not goalFs:IsTruncated(), goalFs and goalFs._text)
try("wider window, this week", off.ns.UI.ShowView, "week", true)
Sim.advance(1)
check("wider window: Zul'mara's whole name fits, full size", fullSize(nameShown(off, "Zul'mara Shadowvein")))
check("wider window: Moonhoof's too", fullSize(nameShown(off, "Moonhoof Thunderhide")))
-- Nothing on any page is left at the old content width (260) or derived from it.
local OLD = { [260] = true, [236] = true, [104] = true, [134] = true, [208] = true, [182] = true }
for _, v in ipairs(VIEWS) do
	try("wide " .. v, off.ns.UI.ShowView, v, true)
	Sim.advance(1)
	local stuck = {}
	for _, w in ipairs(off.widgets) do
		if w:IsVisible() and OLD[w._w or 0] then
			stuck[#stuck + 1] = (w._kind or "?") .. " " .. tostring(w._w) .. " " .. tostring(w._text or "")
		end
	end
	check("wide window, " .. v .. ": nothing left at the old width", #stuck == 0, table.concat(stuck, "; "))
end
for _, open in ipairs({ { "contest", off.ns.UI.ContestForm }, { "hunt", off.ns.UI.ShowView, "huntform", true } }) do
	try("wide " .. open[1] .. " form", open[2], open[3], open[4])
	Sim.advance(1)
	local stuckForms = {}
	for _, w in ipairs(off.widgets) do
		if w:IsVisible() and OLD[w._w or 0] then
			stuckForms[#stuckForms + 1] = (w._kind or "?") .. " " .. tostring(w._w)
		end
	end
	check("wide window: the " .. open[1] .. " form follows too", #stuckForms == 0, table.concat(stuckForms, "; "))
end
try("wider window, every view", everyView, off, "wide")
wset.width = 9
try("too wide", off.ns.UI.ApplyLook)
check("Window width stops at 150%", off.env.SmokingGnomesFrame:GetWidth() == 462, off.env.SmokingGnomesFrame:GetWidth())
wset.width = nil
try("standard width again", off.ns.UI.ApplyLook)
check("back to the standard width", off.env.SmokingGnomesFrame:GetWidth() == 308, off.env.SmokingGnomesFrame:GetWidth())
try("demo contest form", off.ns.UI.ContestForm)
Sim.advance(1)
check("demo: the contest form shows", off:shows("NEW CONTEST"))
try("demo memo", off.ns.UI.ShowMemo)
-- Real news from the guild during the demo waits for it to end: none of it shows in the
-- made-up company, and none of it is lost with the demo's copy.
local okSpy = ceo.ns.Bounty.Post("Stickman Lol", "5g")
Sim.advance(30)
local function hasCase(c, who)
	for _, b in pairs(c.ns.SG.db.bounties or {}) do
		if b.target == who then
			return true
		end
	end
end
check("the CEO posts a real spy case during the officer's demo", okSpy == true and hasCase(ceo, "Stickman Lol"))
check("demo: a real case from the guild doesn't show up in the made-up company", not hasCase(off, "Stickman Lol"))
try("demo off", off.ns.UI.Demo, false)
Sim.advance(1)
check("demo mode off", not off.ns.SG.demo)
check("demo off: your own name is back", off.ns.SG.myName == realMe, off.ns.SG.myName)
check("demo off: the case sent meanwhile is in the real data", hasCase(off, "Stickman Lol"))
for _, c in ipairs(ALL) do -- tidy up: later checks count the spy cases
	for id, b in pairs(c.ns.SG.db.bounties or {}) do
		if b.target == "Stickman Lol" then
			c.ns.SG.db.bounties[id] = nil
		end
	end
end
check("demo left the real numbers alone", off.ns.SG.me().total == 1, off.ns.SG.me().total)
noErrors("demo mode")

-- ---------------------------------------------------------------- performance guards
do
	-- Roster: bursts of GUILD_ROSTER_UPDATE read it at most every 10 seconds.
	Sim.advance(15)
	local before = ceo.rosterReads or 0
	for _ = 1, 30 do
		ceo:fire("GUILD_ROSTER_UPDATE")
		Sim.advance(0.1)
	end
	local burst = (ceo.rosterReads or 0) - before
	check("roster burst: one read", burst == 1, burst)
	Sim.member("Late Joiner", 3)
	for _ = 1, 30 do
		ceo:fire("GUILD_ROSTER_UPDATE")
		Sim.advance(0.2)
	end
	Sim.advance(10)
	local total = (ceo.rosterReads or 0) - before
	check("roster: at most every 10 s", total <= 2, total)
	check("roster: the new member is read", ceo.ns.SG.roster["Late Joiner"] == 3)

	-- SG.rosterRank answers as the old roster loop did.
	local SG = ceo.ns.SG
	local function oldRank(name)
		local r = SG.roster[name]
		if r == nil then
			for rosterName, rr in pairs(SG.roster) do
				if SG.sameName(rosterName, name) then
					return rr
				end
			end
		end
		return r
	end
	local names = { CEO, OFFICER, EMPLOYEE, "zaz zin", "LIH ZADDI", "Lih", "lih", "Grim", "Grunt042", "grunt042 smith",
		"Bare", "bare", "Bare Something", "Nobody Here", "Zaz Other", "Nobody", "", "Mol Ly", "Mol", "Late Joiner" }
	local same = 0
	for _, n in ipairs(names) do
		local a, b = SG.rosterRank(n), oldRank(n)
		if a == b then
			same = same + 1
		else
			print(("  rosterRank(%q) = %s, old loop = %s"):format(n, tostring(a), tostring(b)))
		end
	end
	check("rosterRank matches the old loop", same == #names, same .. "/" .. #names)
	check("rosterRank(nil) is nil", SG.rosterRank(nil) == nil)
	check("officer check still works", SG.IsOfficer(OFFICER) == true and SG.IsOfficer(EMPLOYEE) == false
		and SG.IsOfficer("Nobody Here") == nil)

	-- Unit tooltips.
	local tt = ceo.env.GameTooltip
	local function hover(guid)
		tt:SetOwner()
		try("tooltip", ceo.tooltipHook, tt, { guid = guid })
		return table.concat(tt._lines or {}, " / ")
	end
	local offGuid, strangerGuid = off.guid, Sim.unit("Rando Orc", "WARRIOR", "Orc", 60, "Horde")
	check("tooltip: a member's title", hover(offGuid):find("at Smoking Gnomes Inc%.") ~= nil, hover(offGuid))
	check("tooltip: a stranger gets nothing", hover(strangerGuid) == "", hover(strangerGuid))
	local gnomeTip = hover(gnome1)
	check("tooltip: a gnome the company smoked", gnomeTip:find("Smoked by the company: 1") ~= nil, gnomeTip)
	local bareGuid = Sim.unit("Bare Bones", "WARRIOR", "Orc", 60, "Horde")
	check("tooltip: roster lists only a first name", hover(bareGuid):find("at Smoking Gnomes Inc%.") ~= nil)
	-- Employee of the Week line, and the winner looked up once per few seconds.
	local realWinner, calls = SG.lastWeekWinner, 0
	ceo.env.SmokingGnomesFrame:Hide() -- the open window asks too; count the tooltips only
	SG.lastWeekWinner = function() calls = calls + 1; return OFFICER, "1", 4, 1 end
	Sim.advance(6)
	for _ = 1, 20 do
		hover(offGuid)
		Sim.advance(0.05)
	end
	check("tooltip: Employee of the Week line", hover(offGuid):find("Employee of the Week") ~= nil)
	check("tooltip: winner worked out once, not per hover", calls == 1, calls)
	SG.lastWeekWinner = realWinner
	Sim.advance(6)
	noErrors("tooltips")

	-- Redraws: bursts of data redraw the open window at most twice a second.
	local UI = off.ns.UI
	try("open", UI.ShowView, "week", true)
	local real, n = UI.Refresh, 0
	UI.Refresh = function(...) n = n + 1; return real(...) end
	for _ = 1, 50 do
		UI.RefreshSoon()
	end
	Sim.advance(0.01)
	check("RefreshSoon: 50 calls, one redraw", n == 1, n)
	n = 0
	for _ = 1, 40 do
		UI.RefreshSoon()
		Sim.advance(0.05)
	end
	Sim.advance(1)
	check("RefreshSoon: at most 2 a second", n >= 3 and n <= 6, n)
	off.env.SmokingGnomesFrame:Hide()
	n = 0
	for _ = 1, 10 do
		UI.RefreshSoon()
	end
	Sim.advance(1)
	check("RefreshSoon: nothing while the window is closed", n == 0, n)
	UI.Refresh = real
	noErrors("redraws")

	-- Gank mode: groupmates' targets are ignored while it's off.
	local friend = Sim.unit("Friend Orc", "SHAMAN", "Orc", 60, "Horde")
	local gnome3 = Sim.unit("Cog Wheel", "ROGUE", "Gnome", 60)
	emp.group = { "party1" }
	emp:setUnit("party1", friend)
	emp:setUnit("party1target", gnome3)
	emp.unitIsUnitCalls = 0
	for _ = 1, 20 do
		emp:fire("UNIT_TARGET", "party1")
	end
	check("gank off: UNIT_TARGET ignored", emp.unitIsUnitCalls == 0, emp.unitIsUnitCalls)
	try("gank on", emp.ns.Gank.Toggle, true)
	emp:fire("UNIT_TARGET", "party1")
	Sim.advance(1)
	check("gank on: a groupmate's gnome target is listed", emp.ns.Gank.Seen("Cog Wheel") == "ROGUE")
	try("gank off", emp.ns.Gank.Toggle, false)
	emp.group = nil
	emp:setUnit("party1", nil)
	emp:setUnit("party1target", nil)
	noErrors("gank mode")

	-- Deaths: timers only when honor came in lately; helped kills still credited.
	Sim.advance(30)
	local t0 = Sim.pendingTimers(emp)
	for _ = 1, 25 do
		emp:fire("UNIT_DIED", Sim.SECRET)
		emp:fire("UNIT_DIED", Sim.creature())
	end
	check("mob deaths without honor: no timers", Sim.pendingTimers(emp) == t0, Sim.pendingTimers(emp) - t0)
	Sim.advance(20)
	local assists = emp.ns.SG.me().assists or 0
	local g4 = Sim.unit("Gear Grind", "PRIEST", "Gnome", 60)
	emp:fire("UNIT_DIED", g4)
	Sim.advance(1)
	emp:fire("CHAT_MSG_COMBAT_HONOR_GAIN", "Gear Grind dies, honorable kill. Estimated Honor Points: 12")
	Sim.advance(3)
	check("helped kill: honor after the death", (emp.ns.SG.me().assists or 0) == assists + 1, emp.ns.SG.me().assists)
	Sim.advance(20)
	local g5 = Sim.unit("Bolt Nut", "MAGE", "Gnome", 60)
	emp:fire("CHAT_MSG_COMBAT_HONOR_GAIN", "Bolt Nut dies, honorable kill. Estimated Honor Points: 12")
	Sim.advance(0.5)
	emp:fire("UNIT_DIED", g5)
	Sim.advance(3)
	check("helped kill: honor before the death", (emp.ns.SG.me().assists or 0) == assists + 2, emp.ns.SG.me().assists)
	-- The death reported 3 seconds after the honor: only the death's own timer can match it.
	Sim.advance(20)
	local g6 = Sim.unit("Late Sprocket", "MAGE", "Gnome", 60)
	emp:fire("CHAT_MSG_COMBAT_HONOR_GAIN", "Late Sprocket dies, honorable kill. Estimated Honor Points: 12")
	Sim.advance(3)
	emp:fire("UNIT_DIED", g6)
	Sim.advance(3)
	check("helped kill: death well after the honor", (emp.ns.SG.me().assists or 0) == assists + 3, emp.ns.SG.me().assists)
	noErrors("deaths and honor")

	-- System messages: invites and joins are read without errors, and other lines ignored.
	for _ = 1, 3 do
		off:fire("CHAT_MSG_SYSTEM", "You have invited Some Body to join your guild.")
		off:fire("CHAT_MSG_SYSTEM", "Some Body has joined the guild.")
		off:fire("CHAT_MSG_SYSTEM", "You are now Away.")
	end
	Sim.advance(10)
	noErrors("system messages")

	-- Spy looks: at most 600 kept, newest first, reported spies always.
	off:slash("spy Legs Dogman 50g")
	Sim.advance(30)
	check("officer reported a spy", off.ns.Bounty.OpenCount() == 1, off.ns.Bounty.OpenCount())
	check("the guild got the spy report", emp.ns.Bounty.OpenCount() == 1, emp.ns.Bounty.OpenCount())
	local faces = off.ns.SG.db.faces
	local now = off.ns.SG.now()
	for i = 1, 1000 do
		faces[("Face%04d Person"):format(i)] = { class = "MAGE", race = "Human", sex = 2, t = now - i * 60 }
	end
	faces["Legs Dogman"] = { class = "ROGUE", race = "Gnome", sex = 2, t = now - 20 * 86400 }
	try("Bounty.Load", off.ns.Bounty.Load)
	local count = 0
	for _ in pairs(faces) do
		count = count + 1
	end
	check("spy looks capped at 600 (plus reported spies)", count == 601, count)
	check("newest looks kept", faces["Face0001 Person"] ~= nil and faces["Face1000 Person"] == nil)
	check("reported spy's look kept", faces["Legs Dogman"] ~= nil)
	Sim.advance(40)
	noErrors("spy looks")
end

-- ---------------------------------------------------------------- contests
do
	local C = ceo.ns.Contest
	-- The form: the CEO opens it and starts an Alliance Hunt with the defaults.
	-- No contest on: the CEO has the PvP tab's Contest view (NEW CONTEST); staff don't see it.
	try("ceo contest view", ceo.ns.UI.ShowView, "contest", true)
	try("employee pvp page", emp.ns.UI.ShowView, "pvp", true)
	Sim.advance(1)
	check("CEO sees NEW CONTEST", ceo:shows("NEW CONTEST") and not emp:shows("NEW CONTEST"))
	check("everyone has the Contest switch on the PvP tab", emp:shows("^Contest$"))
	try("ceo report page", ceo.ns.UI.ShowView, "week", true)
	try("employee report page", emp.ns.UI.ShowView, "week", true)
	Sim.advance(1)
	check("CEO and officers can call a hunt from the page, staff can't", ceo:shows("CALL A HUNT") and not emp:shows("CALL A HUNT")
		and not ceo:shows("NEW CONTEST"))
	emp:slash("contest")
	Sim.advance(1)
	check("no contest: staff see it on the page, no NEW CONTEST", emp:shows("No contest on") and not emp:shows("NEW CONTEST"))
	try("contest form", ceo.ns.UI.ContestForm)
	Sim.advance(1)
	local start
	for _, w in ipairs(ceo.widgets) do
		if w._kind ~= "FontString" and w:IsVisible() and w._scripts.OnClick then
			for _, f in ipairs(ceo.widgets) do
				if f._parent == w and f._text and f._text:upper():find("START CONTEST") then
					start = w
				end
			end
		end
	end
	check("form has a START CONTEST button", start ~= nil)
	if start then
		ceo:click(start)
	end
	Sim.advance(5)
	local c1 = C.Current()
	check("form started a contest", c1 ~= nil and C.State(c1) == "live", c1 and C.State(c1))
	check("everyone got the contest", emp.ns.Contest.Current() ~= nil and off.ns.Contest.Current() ~= nil)
	check("contest start popup", popup(emp, "^Contest started") ~= nil, emp.popups[#emp.popups])
	-- End it from the header button: END NOW, then Yes.
	try("contest action", ceo.ns.UI.ContestAction)
	local dlg = ceo.lastPopup and ceo.lastPopup.dialog
	check("END NOW asks first", dlg ~= nil and tostring(dlg.text):find("End the") ~= nil)
	if dlg then
		try("end contest", dlg.OnAccept)
	end
	Sim.advance(200)
	local c1b = emp.ns.Contest.Current()
	check("ended contest named with no winner", c1b and c1b.final == 1 and c1b.winner == "", c1b and c1b.winner)
	check("everyone told nobody scored", popup(off, "is over") ~= nil)
	noErrors("contest form and END NOW")

	-- A Night Elf Druid Hunt, fair fights only, 100g.
	local ok, text = C.Begin({ race = "NightElf", class = "DRUID", fair = true, startIn = 0, length = 3600, prize = 100 })
	check("CEO starts a Night Elf Druid Hunt", ok, text)
	check("employees can't start one", not emp.ns.Contest.Begin({ race = "", class = "", startIn = 0, length = 3600, prize = 0 }))
	Sim.advance(5)
	local druid1 = Sim.unit("Leaf One", "DRUID", "NightElf", 60)
	local druid2 = Sim.unit("Leaf Two", "DRUID", "NightElf", 61)
	local druid3 = Sim.unit("Leaf Three", "DRUID", "NightElf", 58)
	local lowDruid = Sim.unit("Leaf Low", "DRUID", "NightElf", 40)
	local elfWarrior = Sim.unit("Axe Elf", "WARRIOR", "NightElf", 60)
	local ceoDruid = Sim.unit("Leaf Boss", "DRUID", "NightElf", 60)
	kill(emp, druid1)
	Sim.advance(60)
	kill(emp, elfWarrior) -- wrong class
	Sim.advance(60)
	kill(off, lowDruid)   -- grey: not a fair fight
	kill(off, druid3)
	Sim.advance(60)
	kill(emp, druid2)
	kill(ceo, ceoDruid)   -- the CEO's own kill: company total only
	Sim.advance(60)
	noErrors("contest kills")
	check("contest kill popup", popup(emp, "^Contest kill: Night Elf Druid") ~= nil)
	local c2 = C.Current()
	for _, c in ipairs(ALL) do
		local list, total = c.ns.Contest.Board(c.ns.Contest.Current())
		check(c.name .. ": contest board", list[1] and list[1].name == EMPLOYEE and list[1].n == 2
			and list[2] and list[2].name == OFFICER and list[2].n == 1 and #list == 2,
			list[1] and (list[1].name .. " " .. list[1].n .. ", " .. #list .. " rows") or "empty")
		check(c.name .. ": company total counts the CEO", total == 4, total)
		try(c.name .. " contest view", c.ns.UI.ShowView, "contest", true)
		Sim.advance(1)
		check(c.name .. " sees the hunt", c:shows("Night Elf Druid Hunt"))
	end
	noErrors("contest boards")
	-- While it's on, everyone has the PvP tab's Contest switch; the Report page stays for hunts.
	try("pvp page with a contest", emp.ns.UI.ShowView, "pvp", true)
	Sim.advance(1)
	check("the Contest switch shows while it's on", emp:shows("^Contest$"))
	try("report with a contest", emp.ns.UI.ShowView, "week", true)
	Sim.advance(1)
	check("contests stay off the Report page", not emp:shows("STANDINGS") and not emp:shows("Hunt in ")) -- (its popup may still be up)

	-- Ends; the CEO's copy names the winner 2 minutes later.
	Sim.advance(c2.stop - ceo.ns.SG.now() + 60)
	local early = emp.ns.Contest.Current()
	check("winner not named before the grace period", early.final ~= 1)
	Sim.advance(120)
	for _, c in ipairs(ALL) do
		local cc = c.ns.Contest.Current()
		check(c.name .. ": winner named", cc and cc.final == 1 and cc.winner == EMPLOYEE, cc and cc.winner)
	end
	check("winner popup", popup(emp, "^You win the Night Elf Druid Hunt") ~= nil)
	-- Over: it's gone from the PvP tab (the winner's popup and the CEO's prize to-do stay).
	try("pvp after the contest", emp.ns.UI.ShowView, "pvp", true)
	Sim.advance(1)
	check("the Contest switch stays on the PvP tab", emp:shows("^Contest$") and not emp.ns.Contest.IsOpen(emp.ns.Contest.Current()))
	try("ceo contest view after it ended", ceo.ns.UI.ShowView, "contest", true)
	Sim.advance(1)
	check("the CEO's view: no ended board, NEW CONTEST", ceo:shows("No contest on") and ceo:shows("NEW CONTEST"))
	try("contest view after it ended", emp.ns.UI.ShowView, "contest", true)
	Sim.advance(1)
	check("an ended contest is gone from the view", emp:shows("No contest on") and not emp:shows("^Grim$"))
	check("others told who won", popup(off, "^Grim wins the Night Elf Druid Hunt") ~= nil, off.popups[#off.popups])
	check("CEO reminded to pay", (function()
		for _, l in ipairs(ceo.chat) do
			if l:find("Contest prize to pay: 100g") then return true end
		end
	end)())
	try("ceo memo", ceo.ns.UI.ShowMemo)
	Sim.advance(1)
	check("CEO memo lists the prize", ceo:shows("%(contest%)"))
	ceo:slash("contest paid")
	Sim.advance(20)
	check("prize marked paid everywhere", emp.ns.Contest.Current().paid == 1 and off.ns.Contest.Current().paid == 1)
	check("winner told the prize is paid", popup(emp, "^Contest prize paid") ~= nil)
	for _, c in ipairs(ALL) do
		try(c.name .. " contest view after", c.ns.UI.ShowView, "contest", true)
	end
	Sim.advance(1)
	noErrors("contest end and prize")

	-- Forever's Alliance has shamans (Dwarves) and the Skyborne race: both on the form.
	local function listed(list, token)
		for _, item in ipairs(list) do
			if item[1] == token then
				return true
			end
		end
	end
	check("contest form offers Shaman and Skyborne", listed(C.CLASSES, "SHAMAN") and listed(C.RACES, "Skyborne"))
	ok, text = C.Begin({ race = "Dwarf", class = "SHAMAN", fair = false, startIn = 0, length = 3600, prize = 0 })
	check("CEO starts a Dwarf Shaman Hunt", ok, text)
	Sim.advance(5)
	local shaman = emp.ns.Contest.Current()
	check("named Dwarf Shaman Hunt", shaman and emp.ns.Contest.Name(shaman) == "Dwarf Shaman Hunt"
		and emp.ns.Contest.Targets(shaman) == "Dwarf Shamans", shaman and emp.ns.Contest.Name(shaman))
	kill(emp, Sim.unit("Stone Totem", "SHAMAN", "Dwarf", 60))
	Sim.advance(60)
	local list = emp.ns.Contest.Board(shaman)
	check("a Dwarf Shaman kill scores", list[1] and list[1].name == EMPLOYEE and list[1].n == 1)
	check("Skyborne hunts are named", emp.ns.Contest.Name({ race = "Skyborne", class = "" }) == "Skyborne Hunt"
		and emp.ns.Contest.Targets({ race = "Skyborne", class = "MAGE" }) == "Skyborne Mages")
	ceo:slash("contest end")
	Sim.advance(200)
	noErrors("shaman contest")
end

-- ---------------------------------------------------------------- recruiting race
do
	ceo:slash("hiring goal 1 50")
	Sim.advance(10)
	check("goal shared", off.ns.Hiring.Plan() ~= nil and emp.ns.Hiring.Plan() ~= nil)
	check("officers told about the goal", #off.popups > 0)
	Sim.advance(60)
	-- The officer invites a recruit; the guild log says so on every client.
	local log = { { "invite", OFFICER, "Fresh Recruit", nil, 0, 0, 0, 0 }, { "join", "Fresh Recruit", nil, nil, 0, 0, 0, 0 } }
	for _, c in ipairs(ALL) do
		c.guildLog = log
	end
	Sim.member("Fresh Recruit", 4)
	for _, c in ipairs(ALL) do
		c:fire("GUILD_ROSTER_UPDATE")
	end
	Sim.advance(60)
	local h = ceo.ns.Hiring.Board and ceo.ns.SG.db.hires and ceo.ns.SG.db.hires["Fresh Recruit"]
	check("recruit on record with the inviter", h and h.recruiter == OFFICER, h and h.recruiter)
	check("officer's new hire popup", popup(off, "Fresh") ~= nil)
	local ok = ceo.ns.Hiring.Approve("Fresh Recruit")
	check("can't approve during the 7-day trial", not ok)
	for _, c in ipairs(ALL) do
		try(c.name .. " hiring view", c.ns.UI.ShowView, "hiring", true)
	end
	Sim.advance(1)
	noErrors("recruit joins")

	-- A week on (the clients stay online the whole time).
	Sim.advance(7 * 86400 + 120)
	noErrors("a week online")
	check("CEO reminded to approve", (function()
		for _, l in ipairs(ceo.chat) do
			if l:find("to approve: Fresh Recruit") then return true end
		end
	end)())
	ceo:slash("hiring approve Fresh Recruit")
	Sim.advance(20)
	local p = off.ns.Hiring.Plan()
	check("officer won the goal", p and p.goals[1] and p.goals[1].winner == OFFICER, p and p.goals[1] and p.goals[1].winner)
	ceo:slash("hiring paid")
	Sim.advance(20)
	p = off.ns.Hiring.Plan()
	check("recruiting prize paid", p and p.goals[1].paid == 1)
	for _, c in ipairs(ALL) do
		try(c.name .. " hiring view after", c.ns.UI.ShowView, "hiring", true)
		Sim.advance(1)
		try(c.name .. " memo after", c.ns.UI.ShowMemo)
	end
	Sim.advance(1)
	check("CEO's Hiring view shows the officer", ceo:shows("Lih Zaddi") or ceo:shows("Lih"))
	noErrors("recruiting race")
end

-- ---------------------------------------------------------------- the level bar
do
	-- A level 5 recruit: in training, not approvable, not on the CEO's to-do.
	local low = Sim.member("Low Recruit", 4)
	low.level = 5
	local log = ceo.guildLog
	table.insert(log, 1, { "join", "Low Recruit", nil, nil, 0, 0, 0, 0 })
	table.insert(log, 1, { "invite", OFFICER, "Low Recruit", nil, 0, 0, 0, 0 })
	Sim.advance(15)
	for _, c in ipairs(ALL) do
		c:fire("GUILD_ROSTER_UPDATE")
	end
	Sim.advance(60)
	for _, c in ipairs(ALL) do
		local h = c.ns.SG.db.hires["Low Recruit"]
		check(c.name .. ": low recruit on record", h and h.recruiter == OFFICER, h and h.recruiter)
		check(c.name .. ": low recruit in training", h and c.ns.Hiring.Status(h) == "training", h and c.ns.Hiring.Status(h))
	end
	check("default level bar is 20", ceo.ns.Hiring.Level() == 20, ceo.ns.Hiring.Level())
	check("new hire popup says the level", popup(off, "counts from level 20") ~= nil, off.popups[#off.popups])
	local row
	for _, o in ipairs(off.ns.Hiring.Board()) do
		if o.name == OFFICER then
			row = o
		end
	end
	check("officer's row counts one in training", row and row.training == 1, row and row.training)
	try("officer hiring view (training)", off.ns.UI.ShowView, "hiring", true)
	Sim.advance(1)
	check("Hiring view shows the training count", off:shows("1 in training"))
	check("Hiring view says the level rule", off:shows("counts at level 20"))
	local ok, text = ceo.ns.Hiring.Approve("Low Recruit")
	check("can't approve below the level bar", not ok and tostring(text):find("level 5") ~= nil, text)

	-- A week on: still level 5, so never on the CEO's list.
	local mark = #ceo.chat
	Sim.advance(7 * 86400 + 120)
	local listed = false
	for i = mark + 1, #ceo.chat do
		if ceo.chat[i]:find("Low Recruit") then
			listed = true
		end
	end
	check("a recruit in training isn't on the CEO's to-do", not listed)
	check("still in training after a week", ceo.ns.Hiring.Status(ceo.ns.SG.db.hires["Low Recruit"]) == "training")
	noErrors("level bar")

	-- The CEO raises the bar to 30: everyone gets it; copies from 0.26 still read the goals.
	ceo:slash("hiring level 30")
	Sim.advance(20)
	for _, c in ipairs(ALL) do
		check(c.name .. ": level bar 30", c.ns.Hiring.Level() == 30, c.ns.Hiring.Level())
	end
	check("officer told the rule changed", popup(off, "^Recruiting rule changed") ~= nil, off.popups[#off.popups])
	-- A copy from before 0.27 relays the race without the level: the same version from a
	-- new copy still brings it back.
	off.ns.SG.db.hiring.level = nil
	check("level dropped, as an old relay would", off.ns.Hiring.Level() == 20, off.ns.Hiring.Level())
	off.ns.Sync.OnMessage(off.ns.SG.PREFIX, ceo.ns.Hiring.PlanMessage(), "GUILD", CEO)
	check("the same version brings the level back", off.ns.Hiring.Level() == 30, off.ns.Hiring.Level())
	check("employees can't set the level", not emp.ns.Hiring.SetLevel(10))
	local jmsg
	for _, m in ipairs(Sim.sent) do
		if m.text:sub(1, 2) == "J|" then
			jmsg = m.text
		end
	end
	local parts = { ceo.env.strsplit("|", jmsg or "") }
	check("J message keeps its 7 parts", #parts == 7, #parts)
	check("J message carries the level", tostring(parts[4]):find(",?L30$") ~= nil, parts[4])
	-- 0.26's parseGoals, as released: the level item is skipped.
	local old = {}
	for item in tostring(parts[4]):gmatch("[^,]+") do
		local n, gold = ceo.env.strsplit(":", item)
		n, gold = tonumber(n), tonumber(gold)
		if n and gold and n > 0 then
			old[#old + 1] = n
		end
	end
	check("a 0.26 copy reads the same goals", #old == #ceo.ns.Hiring.Plan().goals, #old)

	-- At level 30 the recruit's 7 days are long done: waiting for the CEO, who approves.
	low.level = 30
	Sim.advance(15)
	for _, c in ipairs(ALL) do
		c:fire("GUILD_ROSTER_UPDATE")
	end
	Sim.advance(15)
	check("level 30: waiting for the CEO", ceo.ns.Hiring.Status(ceo.ns.SG.db.hires["Low Recruit"]) == "review",
		ceo.ns.Hiring.Status(ceo.ns.SG.db.hires["Low Recruit"]))
	ok, text = ceo.ns.Hiring.Approve("Low Recruit")
	check("approved once at the level", ok, text)
	Sim.advance(20)
	check("the hire reaches the officer", off.ns.Hiring.Status(off.ns.SG.db.hires["Low Recruit"]) == "hired")
	ceo:slash("hiring level 20")
	Sim.advance(20)
	for _, c in ipairs(ALL) do
		try(c.name .. " hiring view (level)", c.ns.UI.ShowView, "hiring", true)
		Sim.advance(1)
	end
	noErrors("level bar raised")
end

-- ---------------------------------------------------------------- Employee of the Month
do
	-- Last month's weeks: the officer wins all but the second.
	for _, c in ipairs(ALL) do
		local H, SG = c.ns.Hall, c.ns.SG
		local cur = SG.weekId()
		local w = cur - 7
		while H.MonthOf(w) == H.MonthOf(cur) do
			w = w - 7
		end
		local month, i = H.MonthOf(w), 0
		for week in pairs(SG.db.hall) do
			if H.MonthOf(tonumber(week)) == month then
				SG.db.hall[week] = nil
			end
		end
		while H.MonthOf(w) == month do
			i = i + 1
			SG.db.hall[w] = { week = w, winner = i == 2 and EMPLOYEE or OFFICER, pts = 40, n = 9, prize = 0, paid = 0,
				by = CEO, paidBy = "", u = SG.now() }
			w = w - 7
		end
	end
	Sim.advance(6) -- past the medal's few-second memory
	local name, label, t = emp.ns.Hall.Medal()
	check("Employee of the Month: the officer", name == OFFICER, name)
	check("month label is a month name", type(label) == "string" and label:match("^%a+$") ~= nil, label)
	check("wins counted", t and t.wins >= 3 and t.weeks >= 4, t and (t.wins .. "/" .. tostring(t.weeks)))
	try("all time view", emp.ns.UI.ShowView, "all", true)
	Sim.advance(1)
	check("All time band: Employee of " .. tostring(label), emp:shows("Employee of " .. tostring(label)))
	check("All time band: the winner", emp:shows("Lih Zaddi"))
	local medals = 0
	for _, w in ipairs(emp.widgets) do
		if w._tex == emp.ns.Hall.MEDAL and w:IsVisible() then
			medals = medals + 1
		end
	end
	check("medal on the band and by the name", medals >= 2, medals)
	try("this week view", emp.ns.UI.ShowView, "week", true)
	Sim.advance(1)
	check("This week band doesn't show the month", not emp:shows("Employee of " .. tostring(label)))
	try("hiring view after the medal", emp.ns.UI.ShowView, "hiring", true)
	Sim.advance(1)
	local tt = ceo.env.GameTooltip
	tt:SetOwner()
	try("tooltip", ceo.tooltipHook, tt, { guid = off.guid })
	local tip = table.concat(tt._lines or {}, " / ")
	check("tooltip: Employee of the Month line", tip:find("Employee of " .. tostring(label)) ~= nil, tip)
	noErrors("Employee of the Month")
end

-- ---------------------------------------------------------------- staff survey
do
	for _, c in ipairs(ALL) do
		c.ns.Survey.CURRENT.closes = c.ns.SG.now() + 10 * 86400 -- open, whatever day the test runs
		local memo = c.env.SmokingGnomesMemo
		if memo then
			memo:Hide()
		end
	end
	check("survey open", emp.ns.Survey.State() == "open")
	-- The login popup, once: the employee votes in it.
	try("survey popup", emp.ns.UI.CheckSurvey)
	Sim.advance(1)
	check("survey popup shows", emp:shows("STAFF SURVEY") and emp:shows("More contests"))
	check("a retired option isn't on the ballot", not emp:shows("Company quota") and emp:shows("Rival companies"))
	local function button(c, label)
		for _, w in ipairs(c.widgets) do
			if w._kind == "FontString" and w._text == label and w._parent and w._parent._scripts.OnClick and w:IsVisible() then
				return w._parent
			end
		end
	end
	local cast = button(emp, "CAST VOTE")
	check("CAST VOTE button", cast ~= nil)
	if cast then
		emp:click(cast)
	end
	Sim.advance(1)
	check("casting with nothing ticked asks to tick", emp:shows("Tick at least one option first"))
	-- Tick two, untick one, tick it again: as many as you like.
	local opt, opt2 = button(emp, "More contests"), button(emp, "Arena night")
	check("option buttons", opt ~= nil and opt2 ~= nil)
	if opt and opt2 then
		emp:click(opt)
		emp:click(opt2)
		emp:click(opt2)
		check("unticking works", emp.env.SmokingGnomesSurvey.picks[2] == nil and emp.env.SmokingGnomesSurvey.picks[1] == true)
		emp:click(opt2)
	end
	if cast then
		emp:click(cast)
	end
	Sim.advance(10)
	local mine = emp.ns.Survey.MyPicks()
	check("employee's two ticks filed", mine and mine[1] and mine[2] and not mine[3], emp.ns.Survey.MyChoice())
	-- Hovering the survey tab names every tick (0.27.1 and 0.27.2 errored on a ballot of several).
	local function surveyTabTip(c)
		for _, w in ipairs(c.widgets) do
			if w._tex == "Interface\\GossipFrame\\PetitionGossipIcon" then
				local tab = w
				while tab and not tab._scripts.OnEnter do
					tab = tab._parent
				end
				if tab then
					local tt = c.env.GameTooltip
					tt:SetOwner()
					local ok, err = try(c.name .. " survey tab hover", tab._scripts.OnEnter, tab)
					return ok and table.concat(tt._lines or {}, " / ") or ("error: " .. tostring(err))
				end
			end
		end
		return "no survey tab"
	end
	local tabTip = surveyTabTip(emp)
	check("survey tab hover names both ticks", tabTip:find("You voted: More contests and Arena night", 1, true) ~= nil, tabTip)
	Sim.errors = {} -- reported above; keeps the later stages' error checks about their own stage
	check("results show after voting", emp:shows("More contests  %(your vote%)") and emp:shows("Arena night  %(your vote%)"))
	local counts, total = off.ns.Survey.Results()
	check("the guild got both ticks, one ballot", total == 1 and counts[1] == 1 and counts[2] == 1 and counts[3] == 0, total)
	-- The CEO ticks the retired option too: it's dropped, the rest counts.
	check("officer and CEO vote", off.ns.Survey.Vote(2) and ceo.ns.Survey.Vote({ [1] = true, [3] = true, [4] = true }))
	Sim.advance(10)
	counts, total = emp.ns.Survey.Results()
	check("three ballots everywhere", total == 3 and counts[1] == 2 and counts[2] == 2 and counts[3] == 0 and counts[4] == 1,
		total .. ": " .. table.concat(counts, ","))
	check("a retired option can't be the only tick", not off.ns.Survey.Vote(3))

	-- On the wire: one tick goes as its number, as 0.27.0 sends and reads it; several as a
	-- number 0.27.0 doesn't know, so it skips it rather than counting the wrong option.
	local function sentChoice(c, voter)
		local msg = c.ns.Survey.Message(voter)
		local p = { c.env.strsplit("|", msg or "") }
		return tonumber(p[5])
	end
	check("one tick sent as 0.27.0 sends it", sentChoice(off, off.ns.Survey.Voter()) == 2, sentChoice(off, off.ns.Survey.Voter()))
	local multi = sentChoice(ceo, ceo.ns.Survey.Voter())
	check("several ticks sent outside 1-4", multi and multi > #ceo.ns.Survey.CURRENT.options, multi)
	-- A 0.27.0 ballot (a plain 1-4) counts here too, and broken ones don't.
	local SGo = off.ns.SG
	local function fake(voter, choice)
		local raw = ("%s|%s|%d|%d"):format(off.ns.Survey.CURRENT.id, voter, choice, SGo.now())
		off.ns.Survey.Receive(raw, SGo.sign("Y", raw))
	end
	fake("Oldie-Forever", 4)
	fake("Broken-Forever", 100)      -- no ticks
	fake("Broken2-Forever", 100 + 16) -- a fifth option that doesn't exist
	fake("Broken3-Forever", 7)
	fake("QuotaFan-Forever", 3)      -- 0.27.0 still offers the retired option: not counted
	counts, total = off.ns.Survey.Results()
	check("an old-style ballot counts, broken ones don't", total == 4 and counts[4] == 2 and counts[3] == 0,
		total .. ": " .. table.concat(counts, ","))
	off.ns.Survey.Receive(nil, nil)
	check("vote filed names every tick", select(2, emp.ns.Survey.Vote({ [1] = true, [2] = true, [4] = true }))
		== "Vote filed: More contests, Arena night and Rival companies.")
	check("the retired option is left out", select(2, emp.ns.Survey.Vote({ [1] = true, [3] = true, [4] = true }))
		== "Vote filed: More contests and Rival companies.")
	check("same ticks again: already your vote", select(2, emp.ns.Survey.Vote({ [1] = true, [3] = true, [4] = true }))
		== "That's already your vote.")
	check("back to the employee's first ballot", emp.ns.Survey.Vote({ [1] = true, [2] = true }))
	Sim.advance(10)
	-- Drop the made-up ballot so the counts below are the three accounts.
	for _, c in ipairs(ALL) do
		c.ns.SG.db.votes[c.ns.Survey.CURRENT.id]["Oldie-Forever"] = nil
		c.ns.SG.db.votes[c.ns.Survey.CURRENT.id]["QuotaFan-Forever"] = nil
	end
	counts, total = off.ns.Survey.Results()
	check("three ballots again", total == 3, total)

	-- An alt on the same account changes the account's vote instead of adding one.
	local SG = emp.ns.SG
	local main = SG.myName
	SG.myName = "Mol Ly"
	check("the alt votes as the main", emp.ns.Survey.Voter() == main, emp.ns.Survey.Voter())
	check("the alt changes the vote", emp.ns.Survey.Vote(4))
	SG.myName = main
	Sim.advance(10)
	counts, total = off.ns.Survey.Results()
	check("still three ballots, the account's changed", total == 3 and counts[1] == 1 and counts[2] == 1
		and counts[3] == 0 and counts[4] == 2, total .. ": " .. table.concat(counts, ","))
	-- Someone whose only tick was the retired option (from 0.27.0) hasn't voted any more,
	-- and gets the popup again, even after seeing it once.
	local votesNow = emp.ns.SG.db.votes[emp.ns.Survey.CURRENT.id]
	local keep = votesNow[main]
	votesNow[main] = { choice = 3, u = keep.u }
	check("a ballot with only the retired option counts as none", emp.ns.Survey.MyChoice() == nil
		and emp.ns.Survey.MyPicks() == nil)
	emp.ns.SG.db.settings.surveySeen = { [emp.ns.Survey.CURRENT.id] = true } -- saw it before the option was retired
	emp.env.SmokingGnomesSurvey:Hide()
	emp.ns.UI.CheckSurvey()
	Sim.advance(1)
	check("asked again after the option was retired", emp.env.SmokingGnomesSurvey:IsShown() and emp:shows("CAST VOTE"))
	votesNow[main] = keep
	check("no second popup once voted", (function()
		emp.env.SmokingGnomesSurvey:Hide()
		emp.ns.UI.CheckSurvey()
		Sim.advance(1)
		return not emp.env.SmokingGnomesSurvey:IsShown()
	end)())
	check("votes relayed to others", #emp.ns.Survey.RelayList() == 3, #emp.ns.Survey.RelayList())
	for _, c in ipairs(ALL) do
		try(c.name .. " survey window", c.ns.UI.ShowSurvey)
		Sim.advance(1)
		try(c.name .. " views with the survey tab", c.ns.UI.ShowView, "week", true)
		Sim.advance(1)
	end
	noErrors("survey voting")

	-- Closed: no more votes, the results stay a week, then it's gone.
	Sim.advance(10 * 86400 + 60)
	check("survey closed", emp.ns.Survey.State() == "closed")
	check("no votes after it closes", not off.ns.Survey.Vote(4))
	try("closed survey window", emp.ns.UI.ShowSurvey)
	Sim.advance(1)
	check("closed survey names the top choice", emp:shows("Most votes: Rival companies %(on 2 of 3 ballots%)"))
	Sim.advance(8 * 86400)
	check("survey gone a week later", emp.ns.Survey.State() == nil)
	emp:slash("survey")
	check("/gnomes survey says there's none", emp.chat[#emp.chat]:find("No staff survey") ~= nil, emp.chat[#emp.chat])
	for _, c in ipairs(ALL) do
		try(c.name .. " views after the survey", c.ns.UI.ShowView, "week", true)
		Sim.advance(1)
	end
	noErrors("survey closed")
end

-- ---------------------------------------------------------------- company bulletin
do
	local REAL = emp.ns.News.NOTES
	-- The notes as shipped: newest first, each with a version and its changes.
	local ordered, filled = true, true
	for i, e in ipairs(REAL) do
		if i > 1 and not emp.ns.SG.newer(REAL[i - 1].version, e.version) then
			ordered = false
		end
		if not (type(e.version) == "string" and e.version:match("^%d+%.%d+%.%d+$") and e.new and #e.new > 0) then
			filled = false
		end
	end
	check("bulletin notes: newest first", ordered)
	check("bulletin notes: each has a version and changes", #REAL > 0 and filled)

	-- Test notes, so these checks don't depend on today's date.
	local now = emp.ns.SG.now()
	local NOTES = {
		{ version = "0.29.0", new = { "Gnome futures market" }, all = { "Read the prospectus" },
			ceo = { "Sign the merger", { "Expired item", till = now - 1 } }, officer = { "Brief the interns" } },
		{ version = "0.28.0", new = { "Break room renovated" }, ceo = { "Approve the budget" } },
		{ version = "0.27.1", new = { "Old news" } },
	}
	local function hideAll(c)
		for _, name in ipairs({ "SmokingGnomesMemo", "SmokingGnomesSurvey", "SmokingGnomesNews", "SmokingGnomesNewsToast" }) do
			if c.env[name] then
				c.env[name]:Hide()
			end
		end
	end
	-- The toast after an update; the card it opens.
	local function shown(c)
		return c.env.SmokingGnomesNewsToast ~= nil and c.env.SmokingGnomesNewsToast:IsShown()
	end
	local function card(c)
		return c.env.SmokingGnomesNews ~= nil and c.env.SmokingGnomesNews:IsShown()
	end
	local function open(c, button)
		local t = c.env.SmokingGnomesNewsToast
		if t then
			c:click(t, button)
		end
		Sim.advance(1)
	end
	for _, c in ipairs(ALL) do
		c.ns.News.NOTES = NOTES
		c.ns.SG.RELEASE = "0.29.0"
		c.ns.SG.fresh = false
		c.ns.SG.db.settings.news = { staff = "0.27.1", officer = "0.27.1", ceo = "0.27.1" }
		hideAll(c)
	end
	check("bulletin roles from the roster", ceo.ns.News.Role() == "ceo" and off.ns.News.Role() == "officer"
		and emp.ns.News.Role() == "staff", tostring(ceo.ns.News.Role()) .. "/" .. tostring(off.ns.News.Role()))
	for _, c in ipairs(ALL) do
		try(c.name .. " bulletin after the update", c.ns.UI.CheckNews)
	end
	Sim.advance(1)
	check("after an update: the toast, not the card", shown(ceo) and shown(off) and shown(emp)
		and not card(ceo) and not card(off) and not card(emp))
	check("CEO's toast", ceo:shows("NEW FROM R&D  ·  0%.29%.0") and ceo:shows("2 changes, 2 jobs for the CEO%."))
	check("officer's toast", off:shows("2 changes, 1 job for officers%."))
	check("employee's toast", emp:shows("2 changes, 1 thing to do%.") and emp:shows("READ"))
	local t = ceo.env.SmokingGnomesNewsToast
	check("the toast fits its line", t and t:GetWidth() >= t.line:GetStringWidth() + 46, t and t:GetWidth())
	for _, c in ipairs(ALL) do
		open(c)
	end
	check("clicking the toast opens the card", card(ceo) and card(off) and card(emp) and not shown(ceo))
	check("CEO's bulletin shows", ceo:shows("COMPANY BULLETIN") and ceo:shows("CEO TO%-DO")
		and ceo:shows("Sign the merger") and ceo:shows("Approve the budget"))
	check("bulletin: every skipped version", ceo:shows("Versions 0.28.0 to 0.29.0")
		and ceo:shows("Break room renovated") and ceo:shows("Gnome futures market"))
	check("bulletin: versions already seen left out", not ceo:shows("Old news"))
	check("bulletin: expired to-do dropped", not ceo:shows("Expired item"))
	check("bulletin: everyone's to-dos for the CEO too", ceo:shows("Read the prospectus"))
	check("officer's bulletin", off:shows("OFFICERS' TO%-DO") and off:shows("Brief the interns")
		and not off:shows("Sign the merger"))
	check("employee's bulletin", emp:shows("YOUR PART") and emp:shows("Read the prospectus")
		and not emp:shows("Brief the interns") and not emp:shows("Sign the merger"))
	local b = ceo.ns.News.Build("ceo", "0.27.1")
	check("CEO's own to-dos first", b and b.mine == 2 and b.todo[1] == "Sign the merger"
		and b.todo[2] == "Approve the budget" and b.todo[3] == "Read the prospectus", b and table.concat(b.todo, " / "))
	noErrors("bulletin shown")

	-- Once: not again on the next login.
	for _, c in ipairs(ALL) do
		hideAll(c)
		try(c.name .. " bulletin again", c.ns.UI.CheckNews)
	end
	Sim.advance(1)
	check("bulletin shown once", not shown(ceo) and not shown(off) and not shown(emp))

	-- An alt on the CEO's account saw 0.29.0 first: the CEO still gets his list.
	ceo.ns.SG.db.settings.news = { staff = "0.29.0", ceo = "0.28.0" }
	try("CEO after his alt", ceo.ns.UI.CheckNews)
	Sim.advance(1)
	check("CEO's toast after an alt saw the news", shown(ceo) and ceo:shows("1 change, 1 job for the CEO%."))
	open(ceo)
	check("CEO's list after an alt saw the news", card(ceo) and ceo:shows("Sign the merger")
		and not ceo:shows("Approve the budget"))
	hideAll(ceo)

	-- Waits for the weekly memo, then fades by itself; the survey waits for it.
	emp.ns.SG.db.settings.news = { staff = "0.28.0" }
	if not emp.env.SmokingGnomesMemo then
		try("memo for the bulletin test", emp.ns.UI.ShowMemo)
	end
	local memo = emp.env.SmokingGnomesMemo
	check("memo frame", memo ~= nil)
	if memo then
		memo:Show()
		try("bulletin behind the memo", emp.ns.UI.CheckNews)
		Sim.advance(1)
		check("bulletin waits for the memo", not shown(emp) and emp.ns.News.waiting == true)
		memo:Hide()
		Sim.advance(16)
		check("toast after the memo", shown(emp) and emp:shows("1 change, 1 thing to do") and not emp.ns.News.waiting)
		Sim.advance(10)
		check("toast still up after 10 seconds", shown(emp))
		Sim.advance(7)
		check("toast fades by itself", not shown(emp) and not card(emp))
		hideAll(emp)
	end

	-- Right-click puts it away without opening the card.
	emp.ns.SG.db.settings.news = { staff = "0.28.0" }
	try("toast for the right-click", emp.ns.UI.CheckNews)
	Sim.advance(1)
	open(emp, "RightButton")
	check("right-click puts the toast away", not shown(emp) and not card(emp))

	-- The survey popup waits while the toast is up (the survey reopened for this, no vote yet).
	local S = emp.ns.Survey
	local closes, ballots = S.CURRENT.closes, emp.ns.SG.db.votes[S.CURRENT.id]
	S.CURRENT.closes = emp.ns.SG.now() + 86400
	emp.ns.SG.db.votes[S.CURRENT.id] = {}
	emp.ns.SG.db.settings.surveySeen = {}
	emp.ns.SG.db.settings.news = { staff = "0.28.0" }
	try("toast before the survey", emp.ns.UI.CheckNews)
	Sim.advance(1)
	try("survey behind the toast", emp.ns.UI.CheckSurvey)
	Sim.advance(1)
	local popup = emp.env.SmokingGnomesSurvey
	check("survey waits for the toast", shown(emp) and popup and not popup:IsShown())
	Sim.advance(32)
	check("survey after the toast", not shown(emp) and popup and popup:IsShown())
	hideAll(emp)
	S.CURRENT.closes = closes
	emp.ns.SG.db.votes[S.CURRENT.id] = ballots

	-- A fresh install: the welcome page, no bulletin; this version counts as seen.
	off.ns.SG.fresh = true
	off.ns.SG.db.settings.news = nil
	try("fresh install", off.ns.UI.CheckNews)
	Sim.advance(1)
	local s = off.ns.SG.db.settings.news
	check("fresh install: no bulletin, marked seen", not shown(off) and not card(off) and s and s.officer == "0.29.0"
		and s.staff == "0.29.0")
	off.ns.SG.fresh = false

	-- Upgrading from before the bulletin existed: the latest entry only.
	emp.ns.SG.db.settings.news = nil
	b = emp.ns.News.Pending("staff")
	check("first bulletin: the latest entry only", b and b.version == "0.29.0" and b.from == "0.29.0")
	-- Never notes newer than this copy.
	emp.ns.SG.RELEASE = "0.28.0"
	b = emp.ns.News.Build("staff", nil)
	check("no notes newer than this copy", b and b.version == "0.28.0" and b.new[1] == "Break room renovated")

	-- A copy run from the source folder: no toast, but /gnomes news opens the card.
	emp.ns.SG.RELEASE = "dev"
	emp.ns.SG.db.settings.news = nil
	try("dev copy", emp.ns.UI.CheckNews)
	Sim.advance(1)
	check("dev copy: no toast", not shown(emp) and not card(emp))
	emp:slash("news")
	Sim.advance(1)
	check("/gnomes news opens the card", card(emp) and emp:shows("Version 0.29.0") and emp:shows("Gnome futures market"))
	hideAll(emp)
	emp:slash("test news")
	Sim.advance(1)
	check("/gnomes test news shows the toast, marks nothing", shown(emp) and emp:shows("NEW FROM R&D")
		and emp.ns.SG.db.settings.news == nil)
	hideAll(emp)
	noErrors("bulletin rules")

	-- The real notes draw for every role, and the shipped version's entry is on top.
	for _, c in ipairs(ALL) do
		c.ns.News.NOTES = REAL
		c.ns.SG.RELEASE = REAL[1].version
		c.ns.SG.db.settings.news = nil
		hideAll(c)
		try(c.name .. " real bulletin", c.ns.UI.CheckNews)
	end
	Sim.advance(1)
	check("real toast for every role", shown(ceo) and shown(off) and shown(emp)
		and ceo:shows("NEW FROM R&D  ·  " .. REAL[1].version:gsub("%.", "%%.")))
	for _, c in ipairs(ALL) do
		open(c)
	end
	-- The CEO's to-do list shows when the release has one (a small release may not).
	check("real bulletin for the CEO", card(ceo) and ceo:shows("Version " .. REAL[1].version:gsub("%.", "%%."))
		and (not REAL[1].ceo or ceo:shows("CEO TO%-DO")))
	check("real bulletin for the officer and employee", card(off) and card(emp))
	for _, c in ipairs(ALL) do
		hideAll(c)
		c.ns.SG.RELEASE = "dev"
	end
	noErrors("real bulletin")
end

-- ---------------------------------------------------------------- the CEO's reminder, hunts, the quota
do
	local function toastOf(c)
		return c.env.SmokingGnomesNewsToast
	end
	-- Every toast as it goes up (they fade after 15 seconds, faster than these checks move).
	for _, c in ipairs(ALL) do
		c.banners = {}
		local show = c.ns.UI.ShowBanner
		c.ns.UI.ShowBanner = function(title, line, ...)
			c.banners[#c.banners + 1] = tostring(title) .. " | " .. tostring(line)
			return show(title, line, ...)
		end
	end
	local function clear(c)
		c.banners = {}
		local t = toastOf(c)
		if t then
			t.queue = nil
			t:Hide()
		end
		for _, name in ipairs({ "SmokingGnomesMemo", "SmokingGnomesSurvey", "SmokingGnomesNews" }) do
			if c.env[name] then
				c.env[name]:Hide()
			end
		end
	end
	local function toasting(c, pattern) -- a toast with this went up since the last clear()
		for _, b in ipairs(c.banners) do
			if b:find(pattern) then
				return true
			end
		end
		return false
	end
	local function said(c, pattern)
		for i = #c.chat, math.max(1, #c.chat - 6), -1 do
			if c.chat[i]:find(pattern) then
				return true
			end
		end
		return false
	end
	for _, c in ipairs(ALL) do
		clear(c)
	end

	-- The CEO's daily reminder: no contest this week and no quota ever set.
	ceo.ns.SG.db.settings.ceoNudge = nil
	try("CEO reminder", ceo.ns.UI.CheckCEO)
	try("employee: no CEO reminder", emp.ns.UI.CheckCEO)
	Sim.advance(1)
	check("CEO reminder shows", toasting(ceo, "CEO TO%-DO") and toasting(ceo, "No contest this week, no quota set")
		and toastOf(ceo):IsShown())
	check("no CEO reminder for staff", not toasting(emp, "CEO TO%-DO"))
	ceo:click(toastOf(ceo))
	Sim.advance(1)
	check("the reminder opens the contest form", ceo:shows("NEW CONTEST"))
	clear(ceo)
	try("CEO reminder again", ceo.ns.UI.CheckCEO)
	Sim.advance(1)
	check("CEO reminder once a day", not toasting(ceo, "CEO TO%-DO"))
	noErrors("CEO reminder")

	-- Hunts: officers call them, everyone else gets the call.
	emp:slash("hunt")
	check("staff can't call a hunt", said(emp, "No hunt on right now") and #emp.ns.Hunt.Live() == 0)
	off.zone, emp.zone, ceo.zone = "Hillsbrad Foothills", "Hillsbrad Foothills", "Ashenvale"
	ceo.instance = "party" -- in a dungeon: no call
	-- The officer calls it with the button under the Report page's description.
	try("officer's report page", off.ns.UI.ShowView, "week", true)
	Sim.advance(1)
	local callBtn
	for _, w in ipairs(off.widgets) do
		if w._kind == "FontString" and w._text == "CALL A HUNT" and w._parent and w._parent._scripts.OnClick and w:IsVisible() then
			callBtn = w._parent
		end
	end
	check("CALL A HUNT on the officer's page", callBtn ~= nil)
	if callBtn then
		off:click(callBtn)
	end
	-- It opens the form: where (here first, then the top hunting grounds), when, how long.
	Sim.advance(1)
	check("the hunt form opens", off:shows("CALL THE HUNT") and off:shows("Hillsbrad Foothills  %(you're here%)")
		and off:shows("^Now$") and off:shows("^1 hour$"))
	local zones = off.ns.Hunt.Zones()
	check("where: here first, then the company's hunting grounds", zones[1] and zones[1][1] == "Hillsbrad Foothills"
		and #zones >= 2, zones[2] and zones[2][1])
	local goBtn
	for _, w in ipairs(off.widgets) do
		if w._kind == "FontString" and w._text == "CALL THE HUNT" and w._parent and w._parent._scripts.OnClick and w:IsVisible() then
			goBtn = w._parent
		end
	end
	if goBtn then
		off:click(goBtn) -- here, now, one hour
	end
	check("officer calls a hunt", #off.ns.Hunt.Live() == 1 and popup(off, "^You initiated a hunt | Hillsbrad Foothills") ~= nil
		and toasting(off, "HUNT CALLED"))
	check("the officer's window opens on the Report page, with END", off:shows("Hunt in Hillsbrad Foothills") and off:shows("^END$"))
	Sim.advance(10)
	check("everyone has the hunt", #emp.ns.Hunt.Live() == 1 and #ceo.ns.Hunt.Live() == 1)
	check("the call reaches staff", toasting(emp, "HUNTING PARTY  ·  Hillsbrad Foothills") and toasting(emp, "Lih Zaddi is leading a hunt")
		and toastOf(emp):IsShown() and emp:shows("JOIN"))
	check("the callout: so-and-so initiated a hunt", popup(emp, "^Lih Zaddi initiated a hunt | Hillsbrad Foothills") ~= nil)
	-- The Report page: the hunt in the band's place, with JOIN.
	try("report with a hunt", emp.ns.UI.ShowView, "week", true)
	Sim.advance(1)
	check("the band shows the hunt", emp:shows("Hunt in Hillsbrad Foothills") and not emp:shows("Employee of the Week"))
	check("no call in a dungeon", not toasting(ceo, "HUNTING PARTY"))
	local before = #Sim.guildChat
	emp:click(toastOf(emp))
	local w = Sim.guildChat[#Sim.guildChat]
	check("clicking the call whispers the leader", #Sim.guildChat == before + 1 and w.kind == "WHISPER" and w.from == EMPLOYEE,
		w and (w.kind .. " " .. w.text))
	ceo.instance = nil
	Sim.advance(35)
	check("out of the dungeon, the call comes", toasting(ceo, "HUNTING PARTY"))
	check("the leader isn't called", not toasting(off, "HUNTING PARTY"))
	clear(ceo)
	check("one hunt at a time per officer", select(2, off.ns.Hunt.Start()):find("is on until") ~= nil)
	check("one hunt at a time for the company", select(2, ceo.ns.Hunt.Start()):find("join that one") ~= nil)
	-- JOIN on the band whispers the leader too.
	local joinBtn
	for _, w in ipairs(emp.widgets) do
		if w._kind == "FontString" and w._text == "JOIN" and w._parent and w._parent._scripts.OnClick and w:IsVisible()
			and w._parent ~= toastOf(emp).btn then
			joinBtn = w._parent
		end
	end
	local before2 = #Sim.guildChat
	if joinBtn then
		emp:click(joinBtn)
	end
	check("JOIN on the band whispers the leader", joinBtn ~= nil and #Sim.guildChat == before2 + 1
		and Sim.guildChat[#Sim.guildChat].kind == "WHISPER")
	-- Kills in the zone count, kills elsewhere don't.
	kill(emp, Sim.unit("Hunt One", "MAGE", "Gnome", 60))
	Sim.advance(30)
	kill(emp, Sim.unit("Hunt Two", "ROGUE", "Gnome", 60))
	Sim.advance(30)
	kill(ceo, Sim.unit("Far Away", "PRIEST", "Gnome", 60)) -- in Ashenvale
	Sim.advance(60)
	emp:slash("hunt")
	check("hunt band counts the zone's gnomes", emp:shows("2 gnomes"), emp.ns.Hunt.StatusLines()[1])
	off:slash("hunt end")
	check("leader ends the hunt", said(off, "Hunt in Hillsbrad Foothills ended"))
	for _, c in ipairs(ALL) do
		clear(c)
	end
	Sim.advance(200)
	check("hunters get the result", toasting(emp, "HUNT OVER") and toasting(emp, "2 gnomes in %d+ minutes by 1 staff")
		and toasting(off, "HUNT OVER"))
	check("no result for those who weren't in it", not toasting(ceo, "HUNT OVER"))
	-- No waiting between hunts: once one has ended, the officer can call the next.
	local okNext, whyNext = off.ns.Hunt.Start()
	Sim.advance(10)
	check("a new hunt right after the last one", okNext == true and #emp.ns.Hunt.Live() == 1, whyNext)
	off:slash("hunt end")
	Sim.advance(10)
	noErrors("hunts")

	-- The form's choice of where counts: pick the second zone on the list, call it, end it.
	local function widget(c, text)
		for _, w in ipairs(c.widgets) do
			if w._kind == "FontString" and w._text == text and w._parent and w._parent._scripts.OnClick and w:IsVisible() then
				return w._parent
			end
		end
	end
	try("hunt form again", off.ns.UI.ShowView, "huntform", true)
	Sim.advance(1)
	local zonesNow = off.ns.Hunt.Zones()
	local other = zonesNow[2]
	local zoneBox = widget(off, zonesNow[1] and zonesNow[1][2] or "?")
	if zoneBox then
		off:click(zoneBox)
	end
	local pick = other and widget(off, other[2])
	if pick then
		off:click(pick)
	end
	local go2 = widget(off, "CALL THE HUNT")
	if go2 then
		off:click(go2)
	end
	local called = off.ns.Hunt.Current()
	check("the form calls the hunt where it says", other ~= nil and called ~= nil and called.zone == other[1],
		called and called.zone or "no hunt")
	off:slash("hunt end")
	Sim.advance(10)

	-- A planned hunt: somewhere else, in an hour. Everyone hears now, and again when it starts.
	for _, c in ipairs(ALL) do
		clear(c)
	end
	local okPlan, whyPlan = off.ns.Hunt.Start({ zone = "Riverglades", startIn = 3600, length = 3600 })
	Sim.advance(10)
	check("an officer plans a hunt", okPlan == true and popup(off, "^You called a hunt | Riverglades") ~= nil
		and toasting(off, "HUNT PLANNED  ·  Riverglades at"), whyPlan)
	check("staff hear about the planned hunt", toasting(emp, "HUNT PLANNED  ·  Riverglades at") and toasting(emp, "Lih Zaddi called a hunt")
		and popup(emp, "^Lih Zaddi called a hunt | Riverglades") ~= nil)
	try("report with a planned hunt", emp.ns.UI.ShowView, "week", true)
	Sim.advance(1)
	check("the band shows when it starts", emp:shows("Hunt in Riverglades at") and emp:shows("starts in"))
	check("a planned hunt is the one hunt on", select(2, ceo.ns.Hunt.Start()):find("planned for") ~= nil)
	-- Called off before it starts: gone, and those who heard are told.
	off:slash("hunt end")
	check("the leader calls it off", said(off, "Called off your hunt in Riverglades"))
	Sim.advance(10)
	check("staff told it's called off", toasting(emp, "HUNT CALLED OFF  ·  Riverglades") and emp.ns.Hunt.Current() == nil)
	-- Planned again, in half an hour: it starts on its own.
	for _, c in ipairs(ALL) do
		clear(c)
	end
	off.ns.Hunt.Start({ zone = "Riverglades", startIn = 1800, length = 3600 })
	Sim.advance(10)
	check("planned for later, not running yet", #emp.ns.Hunt.Live() == 0 and emp.ns.Hunt.Current() ~= nil)
	Sim.advance(1800 + 40) -- past the start, and the next 30-second check
	check("it starts: staff get the call again", toasting(emp, "HUNTING PARTY  ·  Riverglades") and toasting(emp, "hunt is starting")
		and #emp.ns.Hunt.Live() == 1)
	check("it starts: the leader is told", toasting(off, "HUNT STARTING  ·  Riverglades"))
	emp.zone = "Riverglades"
	kill(emp, Sim.unit("River Gnome", "MAGE", "Gnome", 60))
	Sim.advance(60)
	try("report with the running hunt", emp.ns.UI.ShowView, "week", true)
	Sim.advance(1)
	check("the running hunt counts Riverglades", emp:shows("Hunt in Riverglades") and emp:shows("1 gnome"))
	Sim.advance(3600 + 200)
	check("the planned hunt's result", toasting(emp, "HUNT OVER  ·  Riverglades") and toasting(emp, "1 gnome in 60 minutes by 1 staff"))
	noErrors("planned hunts")
	for _, c in ipairs(ALL) do
		clear(c)
		c.zone = nil
	end

	-- The company quota: the CEO sets it, everyone sees it, it's met, it repeats, it's paid.
	check("staff can't set the quota", not emp.ns.Quota.Set(5, 10))
	do -- a quota record signed by anyone but the CEO is ignored
		local SGe = emp.ns.SG
		local week = SGe.weekId() + 7
		local raw = ("%d|%d|%d|%s|%d|%d"):format(week, 99, 999, OFFICER, 0, SGe.now())
		emp.ns.Quota.Receive(raw, SGe.sign("O", raw))
		check("a quota from anyone but the CEO is ignored", emp.ns.Quota.Get(week) == nil and not (emp.ns.SG.db.quotas or {})[week])
	end
	local count0 = emp.ns.Quota.Progress()
	local target = count0 + 3
	ceo:slash(("quota %d 20"):format(target))
	check("CEO sets the quota", said(ceo, "Company quota set"))
	Sim.advance(10)
	for _, c in ipairs(ALL) do
		local q = c.ns.Quota.Current()
		check(c.name .. " has the quota", q and q.target == target and q.bonus == 20)
	end
	-- A hunt while the quota is on: its gnomes count, and its result says where the quota stands.
	local okQH = ceo.ns.Hunt.Start({ length = 1800 }) -- the CEO, in Ashenvale, now, half an hour
	check("a hunt during the quota", okQH == true)
	try("report with the quota", emp.ns.UI.ShowView, "week", true)
	Sim.advance(1)
	check("the Report page shows the quota", emp:shows(("Company quota  ·  |cff%%x+%d / %d gnomes"):format(count0, target))
		and emp:shows("3 to go"), emp.ns.Quota.StatusLines()[1])
	kill(emp, Sim.unit("Quota One", "MAGE", "Gnome", 60))
	Sim.advance(30)
	kill(off, Sim.unit("Quota Two", "WARLOCK", "Gnome", 60))
	Sim.advance(30)
	kill(emp, Sim.unit("Quota Three", "PRIEST", "Gnome", 60))
	Sim.advance(70)
	for _, c in ipairs(ALL) do
		check(c.name .. ": quota met toast", toasting(c, "QUOTA MET") and toasting(c, "Bonus 20g, shared by the 2 who chipped in"),
			c.ns.Quota.StatusLines()[1])
	end
	try("report after the quota", emp.ns.UI.ShowView, "week", true)
	Sim.advance(1)
	check("footer: bonus and who chipped in", emp:shows("Bonus |cff%x+20g|r  ·  2 chipped in") and emp:shows("Met"))
	for _, c in ipairs(ALL) do
		clear(c)
	end
	Sim.advance(70)
	check("the quota toast once a week", not toasting(emp, "QUOTA MET"))
	check("the quota counts this week's hunts", table.concat(emp.ns.Quota.StatusLines(), " "):find("Hunts this week: %d") ~= nil,
		table.concat(emp.ns.Quota.StatusLines(), " / "))
	Sim.advance(1800)
	check("the hunt's result shows the quota", toasting(emp, "HUNT OVER") and toasting(emp, "Quota: %d+ / %d+"))
	-- A new week: the CEO's copy carries the quota over; his memo lists the bonus and hunts.
	Sim.advance(7 * 86400)
	for _, c in ipairs(ALL) do
		local q = c.ns.Quota.Current()
		check(c.name .. ": quota repeats next week", q and q.target == target and q.week == c.ns.SG.weekId())
	end
	local lq, lcount, lwho = ceo.ns.Quota.LastWeek()
	check("last week's quota: met, two chipped in", lq and lcount >= target and #lwho == 2, lcount .. " " .. #lwho)
	clear(ceo)
	try("CEO memo with the quota", ceo.ns.UI.ShowMemo)
	Sim.advance(1)
	check("CEO memo: quota bonus to pay", ceo:shows("Quota: 2 staff, 10g each"))
	-- (The called-off one doesn't count, nor the one the form test ended the second it began.)
	check("CEO memo: hunts led", ceo:shows("Hunts led: Lih 3 %(3 gnomes%), Zaz 1"))
	ceo:slash("quota paid")
	check("CEO marks the quota bonus paid", said(ceo, "Marked last week's quota bonus paid"))
	Sim.advance(10)
	check("paid everywhere", emp.ns.Quota.Get(lq.week).paid == 1 and off.ns.Quota.Get(lq.week).paid == 1)
	ceo:slash("quota off")
	Sim.advance(10)
	check("quota off everywhere", ceo.ns.Quota.Current() == nil and emp.ns.Quota.Current() == nil)
	Sim.advance(7 * 86400)
	check("off stays off next week", ceo.ns.Quota.Current() == nil and emp.ns.Quota.Current() == nil)
	for _, c in ipairs(ALL) do
		clear(c)
		try(c.name .. " views after the quota", c.ns.UI.ShowView, "week", true)
	end
	Sim.advance(1)
	check("no quota strip when it's off", not emp:shows("Company quota"))
	noErrors("company quota")
end

-- ---------------------------------------------------------------- the guild channel
local chat = {} -- guild chat only: a hunt's whisper to its leader isn't posted anywhere
for _, l in ipairs(Sim.guildChat) do
	if l.kind == "GUILD" then
		chat[#chat + 1] = l
	end
end
local shown = {}
for _, l in ipairs(chat) do
	shown[#shown + 1] = l.from .. ": " .. l.text
end
check("guild chat: only the CEO's weekly line at most", #chat == 0
	or (#chat == 1 and chat[1].from == CEO), table.concat(shown, " / "))
local longest = 0
for _, m in ipairs(Sim.sent) do
	longest = math.max(longest, #m.text)
end
check("every addon message fits 255 bytes", longest <= 255, longest)
print(("%d addon messages sent, longest %d bytes"):format(#Sim.sent, longest))

print(("%d passed, %d failed"):format(passed, failed))
os.exit(failed > 0 and 1 or 0)
