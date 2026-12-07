-- The whole addon in simulated game clients: log in, sync over the guild channel, fire
-- the game's events, open every window, run contests and the recruiting race, and check
-- the performance guards. Lua 5.1 (setfenv).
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
try("demo on", off.ns.UI.Demo, true)
Sim.advance(1)
check("demo mode on", off.ns.SG.demo == true)
everyView(off, "demo")
try("demo contest form", off.ns.UI.ContestForm)
Sim.advance(1)
check("demo: the contest form shows", off:shows("NEW CONTEST"))
try("demo memo", off.ns.UI.ShowMemo)
try("demo off", off.ns.UI.Demo, false)
Sim.advance(1)
check("demo mode off", not off.ns.SG.demo)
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
	try("ceo contest view", ceo.ns.UI.ShowView, "contest", true)
	Sim.advance(1)
	check("CEO sees NEW CONTEST", ceo:shows("NEW CONTEST"))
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

-- ---------------------------------------------------------------- the guild channel
local chat = {}
for _, l in ipairs(Sim.guildChat) do
	chat[#chat + 1] = l.from .. ": " .. l.text
end
check("guild chat: only the CEO's weekly line at most", #Sim.guildChat == 0
	or (#Sim.guildChat == 1 and Sim.guildChat[1].from == CEO), table.concat(chat, " / "))
local longest = 0
for _, m in ipairs(Sim.sent) do
	longest = math.max(longest, #m.text)
end
check("every addon message fits 255 bytes", longest <= 255, longest)
print(("%d addon messages sent, longest %d bytes"):format(#Sim.sent, longest))

print(("%d passed, %d failed"):format(passed, failed))
os.exit(failed > 0 and 1 or 0)
