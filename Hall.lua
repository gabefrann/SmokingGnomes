-- Smoking Gnomes Inc.: Employee of the Week records and the weekly bonus, and the
-- officers' recruiting race (Hiring, at the end of this file).
--
-- One record per week naming that week's Employee of the Week, the bonus and whether
-- it was paid. (The Hall of Fame view that listed them is switched off for now; the
-- records are still kept, so it can come back with the full history.) Only the guild master and officers create or change records
-- (checked against the guild roster); everyone stores and relays them like the others.
--   W|version|week|winner|points|gnomes|prize|paid|by|paidBy|u|signature
-- week = SG.weekId() of the week that was won (the day number of the reset ending it).
--
-- Guild chat (visible to everyone, addon or not), once a week at most:
--   - the new Employee of the Week, posted by the guild master's addon only,
--   - the prize being paid, posted by the officer who marks it paid.
-- Individual harvests are not posted: that was too much guild chat.

local _, ns = ...
local SG = ns.SG

local Hall = {}
ns.Hall = Hall

local START_WEEK = 20789        -- the week ending 2 Dec 2026 is the first in the Hall of Fame
local CHECK_DELAY = { 90, 150 } -- after login: wait for guildmates' numbers before naming a winner
local CHECK_EVERY = 300         -- and look again every 5 minutes (catches the reset while online)
local POST_TRIES = 60           -- wait up to 2 minutes for combat to end before giving up
local TAG = "Smoking Gnomes Inc.: "
local INSTALL = "Smoking Gnomes Inc. on CurseForge"
local ANNOUNCE_FROM = 20796     -- week ending 9 Dec 2026: older versions already posted the weeks before

local FIELDS = { "week", "winner", "pts", "n", "prize", "paid", "by", "paidBy", "u" }
local NUMBERS = { week = true, pts = true, n = true, prize = true, paid = true, u = true }

local function db()
	SG.db.hall = SG.db.hall or {}
	return SG.db.hall
end

Hall.FIRST_WEEK = START_WEEK

-- One week's record (winner, bonus, paid), or nil if nobody has been named yet.
function Hall.Week(week)
	return db()[week]
end

---------------------------------------------------------------------------
-- Records
---------------------------------------------------------------------------

local function encode(h)
	local out = {}
	for i, f in ipairs(FIELDS) do
		local v = h[f]
		if NUMBERS[f] then
			out[i] = tostring(math.max(0, math.floor(tonumber(v) or 0)))
		else
			out[i] = tostring(v or ""):gsub("|", "")
		end
	end
	return table.concat(out, "|")
end

local function decode(raw, sig)
	if type(raw) ~= "string" or sig ~= SG.sign("W", raw) then
		return nil
	end
	local p = { strsplit("|", raw) }
	if #p ~= #FIELDS then
		return nil
	end
	local h = {}
	for i, f in ipairs(FIELDS) do
		if NUMBERS[f] then
			h[f] = tonumber(p[i])
			if not h[f] then
				return nil
			end
		else
			h[f] = p[i]
		end
	end
	if h.winner == "" or h.by == "" then
		return nil
	end
	return h
end

-- Only the guild master and officers may name a winner or mark a prize paid.
-- nil (roster not loaded yet) is given the benefit of the doubt.
local function allowed(name)
	return name and name ~= "" and SG.IsOfficer(name) ~= false
end

local function save(h)
	db()[h.week] = h
	ns.Sync.MarkHeard("fame", tostring(h.week), h.u)
	ns.UI.RefreshSoon()
end

function Hall.Version(key)
	local h = db()[tonumber(key)]
	return h and h.u or 0
end

function Hall.Message(key)
	local h = db()[tonumber(key)]
	if not h then
		return nil
	end
	local raw = encode(h)
	return ("W|%d|%s|%s"):format(SG.VERSION, raw, SG.sign("W", raw))
end

-- Every week's record, or only weeks from `fromWeek` on.
function Hall.RelayList(fromWeek)
	local out = {}
	for week, h in pairs(db()) do
		if not h.test and (not fromWeek or week >= fromWeek) then
			out[#out + 1] = { "fame", tostring(week) }
		end
	end
	return out
end

-- Removes made-up winners from the old /gnomes test hall preview.
function Hall.ClearTests()
	for week, h in pairs(db()) do
		if h.test then
			db()[week] = nil
		end
	end
end

function Hall.Receive(raw, sig)
	local h = decode(raw, sig)
	if not h or h.week < START_WEEK or h.week > SG.weekId() then
		return
	end
	ns.Sync.MarkHeard("fame", tostring(h.week), h.u)
	if not allowed(h.by) or (h.paidBy ~= "" and not allowed(h.paidBy)) then
		return
	end
	local old = db()[h.week]
	if old and h.u <= (old.u or 0) then
		return
	end
	save(h)
end

local function share(h)
	save(h)
	ns.Sync.Enqueue("fame", tostring(h.week), true, true)
end

-- Weeks, newest first.
function Hall.List()
	local list = {}
	for _, h in pairs(db()) do
		list[#list + 1] = h
	end
	table.sort(list, function(a, b) return a.week > b.week end)
	return list
end

-- The date a week ended ("2 Dec").
function Hall.WeekLabel(week)
	return (date("!%d %b", week * 86400):gsub("^0", ""))
end

-- Employee of the Month: the most Employee of the Week titles among the weeks that ended
-- in a calendar month; ties go to the most points over those weeks, then most gnomes.
-- Worked out from the weekly records every client already has: nothing new is sent.
-- Shown on the Report tab's All time band and as a medal by the winner's name.
function Hall.MonthOf(week)
	return date("!%Y-%m", week * 86400)
end

function Hall.MonthLabel(key)
	local y, m = tostring(key):match("^(%d+)%-(%d+)$")
	if not y then
		return tostring(key)
	end
	return date("%B", time({ year = tonumber(y), month = tonumber(m), day = 15, hour = 12 }))
end

function Hall.MonthWinner(key)
	local tally, best, weeks = {}, nil, 0
	for week, h in pairs(db()) do
		local w = tonumber(week)
		if w and Hall.MonthOf(w) == key and h.winner and h.winner ~= "" then
			weeks = weeks + 1
			local t = tally[h.winner] or { name = h.winner, wins = 0, pts = 0, n = 0 }
			t.wins, t.pts, t.n = t.wins + 1, t.pts + (h.pts or 0), t.n + (h.n or 0)
			tally[h.winner] = t
		end
	end
	for _, t in pairs(tally) do
		if not best or t.wins > best.wins or (t.wins == best.wins and (t.pts > best.pts
			or (t.pts == best.pts and (t.n > best.n or (t.n == best.n and t.name < best.name))))) then
			best = t
		end
	end
	if best then
		best.weeks = weeks -- weeks with a winner that month
	end
	return best
end

-- The month that ended most recently, and its Employee of the Month (or nil). A month has
-- ended once the current week ends in a later month; it stays "last month" until the
-- next one ends.
function Hall.LastMonth()
	local cur = SG.weekId()
	local now = Hall.MonthOf(cur)
	local w = cur - 7
	while Hall.MonthOf(w) == now do
		w = w - 7
	end
	local key = Hall.MonthOf(w)
	return key, Hall.MonthWinner(key)
end

Hall.MEDAL = "Interface\\AddOns\\SmokingGnomes\\Media\\medal"

-- The medal: last month's Employee of the Month, worn until the next month ends. Their
-- name, the month ("November") and the tally { wins, pts, n, weeks }; nil if none. Kept a
-- few seconds: board rows and unit tooltips ask often.
local medal = {}
function Hall.Medal()
	local now = GetTime()
	if medal.db ~= SG.db or not medal.at or now - medal.at > 5 then
		local key, best = Hall.LastMonth()
		medal.db, medal.at, medal.key, medal.best = SG.db, now, key, best
	end
	if not medal.best then
		return nil
	end
	return medal.best.name, Hall.MonthLabel(medal.key), medal.best
end

function Hall.Prize()
	return SG.db.settings.prize or 0
end

---------------------------------------------------------------------------
-- Guild chat
---------------------------------------------------------------------------

local function chatLocked()
	if InCombatLockdown() then
		return true
	end
	if C_ChatInfo and C_ChatInfo.InChatMessagingLockdown then
		local ok, locked = pcall(C_ChatInfo.InChatMessagingLockdown)
		return ok and (SG.secret(locked) or locked == true)
	end
	return false
end

local function inGuild()
	local ok, g = pcall(IsInGuild)
	return ok and g == true
end

-- Posts once combat (and any chat lockdown) is over; gives up after a couple of minutes.
local function post(msg, tries)
	if not inGuild() or ns.Company.Get().announce ~= 1 then
		return -- the guild master can switch guild chat lines off (/gnomes company announce off)
	end
	tries = tries or 0
	if chatLocked() then
		if tries < POST_TRIES then
			C_Timer.After(2, function() post(msg, tries + 1) end)
		end
		return
	end
	local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
	pcall(send, msg, "GUILD")
end

local function prizeText(h)
	return (h.prize or 0) > 0 and (" Bonus: " .. h.prize .. "g.") or ""
end

-- The weekly guild chat line. Gnomes, not points: "7.75 points" means nothing to someone
-- without the addon, and the last sentence tells them why to get it.
function Hall.AnnounceText(h)
	local n = h.n or 0
	return ("%s%s is Employee of the Week with %d gnome%s harvested.%s Get your kills counted: %s"):format(TAG,
		SG.shortName(h.winner), n, n == 1 and "" or "s", prizeText(h), INSTALL)
end

-- One line a week, from the guild master's addon only, remembered in their saved data.
-- Officers' addons still name the winner, quietly: when each one posted, every officer
-- logging in before the week's record reached them (nobody online to pass it on) posted
-- the same line again.
local function announce(h)
	if not SG.isCEO(SG.myName) or h.week < ANNOUNCE_FROM or (SG.db.settings.announced or 0) >= h.week then
		return
	end
	SG.db.settings.announced = h.week
	post(Hall.AnnounceText(h))
end

---------------------------------------------------------------------------
-- Naming the winner and paying the prize (guild master and officers)
---------------------------------------------------------------------------

-- Officers' addons name last week's winner once it has had time to sync.
function Hall.Check()
	if SG.demo then
		return -- demo mode shows a made-up company; never announce from it
	end
	local week = SG.weekId() - 7
	-- Wait for the roster: until the guild master is known, they could be picked by mistake.
	if week < START_WEEK or SG.IsOfficer(SG.myName) ~= true or not SG.guildMaster then
		return
	end
	local winner, _, pts, n = SG.lastWeekWinner()
	local old = db()[week]
	if old then
		-- An older version may have named the guild master. While unpaid, give it to the
		-- top employee instead (quietly: guild chat already had its one line this week).
		if SG.isCEO(old.winner) and (old.paid or 0) == 0 and winner and (pts or 0) > 0 then
			old.winner, old.pts, old.n, old.by = winner, pts, n, SG.myName
			old.u = math.max(SG.now(), (old.u or 0) + 1)
			share(old)
			SG.print(("Employee of the Week corrected to %s: the CEO isn't eligible."):format(SG.shortName(winner)))
		end
		if not SG.isCEO(old.winner) then
			announce(old) -- an officer named the winner first: the CEO's addon still posts the line
		end
		return
	end
	if not winner or (pts or 0) <= 0 then
		return
	end
	local h = { week = week, winner = winner, pts = pts, n = n, prize = Hall.Prize(), paid = 0,
		by = SG.myName, paidBy = "", u = SG.now() }
	share(h)
	SG.print(("%s is Employee of the Week."):format(SG.shortName(winner)))
	announce(h)
end

function Hall.Start()
	Hall.ClearTests()
	C_Timer.After(math.random(CHECK_DELAY[1], CHECK_DELAY[2]), function()
		Hall.Check()
		C_Timer.NewTicker(CHECK_EVERY, Hall.Check)
	end)
end

-- Latest week whose prize hasn't been paid.
local function unpaid()
	for _, h in ipairs(Hall.List()) do
		if (h.paid or 0) == 0 and not h.test then
			return h
		end
	end
end

-- /gnomes prize <gold>: the bonus for future weeks, and for the latest unpaid week.
function Hall.SetPrize(gold)
	if SG.IsOfficer(SG.myName) ~= true then
		return false, "Only the guild master and officers can set the bonus."
	end
	gold = math.floor(tonumber(gold) or -1)
	if gold < 0 then
		return false, "Usage: /gnomes prize 50  (gold, 0 for none)"
	end
	SG.db.settings.prize = gold
	local h = unpaid()
	if h then
		h.prize, h.u = gold, math.max(SG.now(), (h.u or 0) + 1)
		share(h)
		return true, ("Bonus set to %dg, including %s's unpaid week."):format(gold, SG.shortName(h.winner))
	end
	return true, ("Bonus set to %dg from the next Employee of the Week."):format(gold)
end

-- /gnomes paid: marks the latest unpaid prize as paid and thanks the winner in guild chat.
function Hall.MarkPaid()
	if not SG.isCEO(SG.myName) then
		return false, SG.IsOfficer(SG.myName) == true and ns.Payroll.OFFICER_NOTE
			or "Only the CEO pays the Employee of the Week bonus."
	end
	local h = unpaid()
	if not h then
		return false, "Every Employee of the Week has been paid."
	end
	h.paid, h.paidBy, h.u = 1, SG.myName, math.max(SG.now(), (h.u or 0) + 1)
	share(h)
	if (h.prize or 0) > 0 and h.week >= ANNOUNCE_FROM then -- earlier weeks had their guild chat already
		post(("%s%dg bonus paid to %s, Employee of the Week. Keep up the good work."):format(TAG, h.prize, SG.shortName(h.winner)))
	end
	return true, ("Marked %s's bonus (week ending %s) as paid."):format(SG.shortName(h.winner), Hall.WeekLabel(h.week))
end

---------------------------------------------------------------------------
-- Hiring: the officers' recruiting race (Report tab, Hiring).
--
-- The guild master (CEO) sets goals ("first to 10 recruits wins 100g"); the first goal
-- starts the race, everyone at 0. A recruit is someone an officer invited who then
-- joined, as the guild log records it ("X invites Y", "Y joins the guild"). Recruits are
-- in training until they reach level 20 (the guild master can set another level), on trial
-- for 7 days, then wait for the guild master's approval: only approved hires count. The
-- level bar keeps officers from scoring with invites nobody plays. Recruits who left, who
-- were in the guild before, or who are alts (their own addon sees another character of the
-- same account already in the guild, or their rank or public note says alt) are left out
-- unless the guild master approves them anyway.
-- The guild master referees and pays, and isn't in the race. Nothing goes to guild chat.
--   N|version|recruit|recruiter|joined|left|alt|again|verdict|vt|vby|u|signature
--       one recruit. Any copy that reads the log writes the facts; only the guild
--       master's verdicts count (1 approved, 2 struck). Copies merge field by field, so
--       what each copy saw adds up, and the latest verdict wins.
--   J|version|start|goals|by|u|signature
--       the race: when it started and its goals, "n:gold:winner:paid,..." (guild master).
--       A level bar he set rides at the end of the goals as "L30": copies from before it
--       skip it as a goal they can't read.
---------------------------------------------------------------------------

local Hiring = {}
ns.Hiring = Hiring

local TRIAL = 7 * 86400
local LEVEL = 20                -- recruits count once they reach this level, unless the CEO sets another
local MAX_LEVEL = 60
local MAX_GOALS = 4             -- four goals keep the J message under the 255-byte limit
local MAX_BACKDATE = 14         -- days: the race may start up to two weeks back
local QUERY_FIRST, QUERY_EVERY = 20, 300
local FRESH = 2 * 3600          -- "New hire" popups only for joins this recent
local NEWS = 86400              -- goal and approval popups only for news this recent
local RELAY_DAYS = 120
local HFIELDS = { "recruit", "recruiter", "joined", "left", "alt", "again", "verdict", "vt", "vby", "u" }
local HNUM = { joined = true, left = true, alt = true, again = true, verdict = true, vt = true, u = true }
local JFIELDS = { "start", "goals", "by", "u" }
local JNUM = { start = true, u = true }

Hiring.TRIAL = TRIAL
Hiring.LEVEL = LEVEL

local function hires()
	SG.db.hires = SG.db.hires or {}
	return SG.db.hires
end

local function day(t)
	return (date("%d %b", t):gsub("^0", ""))
end

local function firstName(name)
	local s = SG.shortName(name) or ""
	return s:match("^(%S+)") or s
end

local function encodeWith(rec, fields, numbers)
	local out = {}
	for i, f in ipairs(fields) do
		if numbers[f] then
			out[i] = tostring(math.max(0, math.floor(tonumber(rec[f]) or 0)))
		else
			out[i] = (tostring(rec[f] or ""):gsub("|", ""))
		end
	end
	return table.concat(out, "|")
end

local function decodeWith(kind, raw, sig, fields, numbers)
	if type(raw) ~= "string" or type(sig) ~= "string" or sig ~= SG.sign(kind, raw) then
		return nil
	end
	local p = { strsplit("|", raw) }
	if #p ~= #fields then
		return nil
	end
	local rec = {}
	for i, f in ipairs(fields) do
		if numbers[f] then
			rec[f] = tonumber(p[i])
			if not rec[f] then
				return nil
			end
		else
			rec[f] = p[i]
		end
	end
	return rec
end

-- The guild master's word (verdicts, the race). With the roster not loaded yet it's kept
-- and checked again when used; demo mode's made-up company counts.
local function byCEO(name)
	return SG.demo or not SG.guildMaster or SG.isCEO(name)
end

-- In the race: officers (the company rules' top ranks), never the guild master.
function Hiring.Competes(name)
	if not name or name == "" then
		return false
	end
	if SG.demo then
		return true
	end
	return SG.IsOfficer(name) == true and not SG.isCEO(name)
end

---------------------------------------------------------------------------
-- The race: start and goals (J), set by the guild master only
---------------------------------------------------------------------------

local function parseGoals(s)
	local goals = {}
	for item in tostring(s or ""):gmatch("[^,]+") do
		local n, gold, winner, paid = strsplit(":", item)
		n, gold = tonumber(n), tonumber(gold)
		if n and gold and n > 0 then
			goals[#goals + 1] = { n = n, gold = gold, winner = winner or "", paid = tonumber(paid) or 0 }
		end
	end
	table.sort(goals, function(a, b) return a.n < b.n end)
	return goals
end

local function goalsText(goals)
	local out = {}
	for i, g in ipairs(goals) do
		out[i] = ("%d:%d:%s:%d"):format(g.n, g.gold, (tostring(g.winner or ""):gsub("[:,|]", "")), g.paid or 0)
	end
	return table.concat(out, ",")
end

-- The level bar in the goals field ("...,L30"), or nil if the guild master never set one.
local function parseLevel(s)
	local n = tonumber(("," .. tostring(s or "") .. ","):match(",L(%d+),"))
	return n and math.max(1, math.min(MAX_LEVEL, n)) or nil
end

local function copyPlan(p)
	local c = { start = p.start, by = p.by, u = p.u, level = p.level, goals = {} }
	for i, g in ipairs(p.goals) do
		c.goals[i] = { n = g.n, gold = g.gold, winner = g.winner, paid = g.paid }
	end
	return c
end

-- The race in force, or nil if the guild master hasn't started one.
function Hiring.Plan()
	local p = SG.db and SG.db.hiring
	if p and p.goals and byCEO(p.by) then
		return p
	end
	return nil
end

function Hiring.PlanVersion()
	local p = SG.db.hiring
	return p and p.u or 0
end

function Hiring.PlanMessage()
	local p = SG.db.hiring
	if not p then
		return nil
	end
	local goals = goalsText(p.goals)
	if p.level then
		goals = (goals ~= "" and (goals .. ",") or "") .. "L" .. p.level
	end
	local raw = encodeWith({ start = p.start, goals = goals, by = p.by, u = p.u }, JFIELDS, JNUM)
	return ("J|%d|%s|%s"):format(SG.VERSION, raw, SG.sign("J", raw))
end

-- The first goal nobody has won yet, its place in the list, and how many goals there are.
function Hiring.NextGoal()
	local p = Hiring.Plan()
	if not p then
		return nil
	end
	for i, g in ipairs(p.goals) do
		if g.winner == "" then
			return g, i, #p.goals
		end
	end
	return nil, nil, #p.goals
end

function Hiring.GoalText(g)
	return g.gold > 0 and ("first to %d  ·  %dg"):format(g.n, g.gold) or ("first to %d"):format(g.n)
end

-- Popups for a change to the race: a goal won (everyone), my prize paid, a new goal (officers).
local function planNews(old, p)
	if SG.demo or SG.now() - (p.u or 0) > NEWS then
		return
	end
	local before = {}
	for _, g in ipairs(old and old.goals or {}) do
		before[g.n] = g
	end
	for _, g in ipairs(p.goals) do
		local was = before[g.n]
		if g.winner ~= "" and (not was or was.winner == "") then
			local nextG = Hiring.NextGoal()
			local note = nextG and ("Next goal: " .. Hiring.GoalText(nextG)) or "That was the last goal."
			if g.winner == SG.myName then
				ns.UI.Notice(("You hired %d first"):format(g.n), "gold",
					g.gold > 0 and ("The %dg recruiting prize is yours"):format(g.gold) or "The recruiting goal is yours",
					g.gold > 0 and "The CEO pays it by mail." or note)
			else
				ns.UI.Notice(("%s hired %d first"):format(firstName(g.winner), g.n), "gold",
					g.gold > 0 and ("Wins the %dg recruiting goal"):format(g.gold) or "Wins the recruiting goal", note)
			end
			return
		elseif g.winner == SG.myName and g.paid == 1 and was and was.paid ~= 1 then
			ns.UI.Notice("Recruiting prize paid", "gold", ("%dg for hiring %d first"):format(g.gold, g.n), "Check your mailbox.")
			return
		elseif not was and Hiring.Competes(SG.myName) then
			ns.UI.Notice("New recruiting goal", "gold",
				g.gold > 0 and ("First to %d recruits wins %dg"):format(g.n, g.gold) or ("First to %d recruits"):format(g.n),
				old and ("Invites since %s count."):format(day(p.start)) or "Your invites count from now on.")
			return
		end
	end
end

-- Officers in the race hear when the level bar moves.
local function levelNews(old, p)
	local was, now = old and (old.level or LEVEL), p.level or LEVEL
	if SG.demo or not was or was == now or not Hiring.Competes(SG.myName) or SG.now() - (p.u or 0) > NEWS then
		return
	end
	ns.UI.Notice("Recruiting rule changed", "gold", now > 1 and ("Recruits count from level %d"):format(now)
		or "Recruits count at any level", "After 7 days in the guild and the CEO's approval.")
end

local function sharePlan(p)
	local old = SG.db.hiring
	p.by = SG.myName
	p.u = math.max(SG.now(), (old and old.u or 0) + 1)
	SG.db.hiring = p
	ns.Sync.MarkHeard("jobs", "1", p.u)
	ns.Sync.Enqueue("jobs", "1", true, true)
	planNews(old, p)
	levelNews(old, p)
	ns.UI.RefreshSoon()
end

function Hiring.ReceivePlan(raw, sig)
	local r = decodeWith("J", raw, sig, JFIELDS, JNUM)
	if not r or r.by == "" or r.u > SG.now() + 600 then
		return
	end
	ns.Sync.MarkHeard("jobs", "1", r.u)
	if SG.guildMaster and not SG.isCEO(r.by) then
		return -- only the guild master runs the race
	end
	local old = SG.db.hiring
	local level = parseLevel(r.goals)
	-- The same version only to pick up a level bar that a copy from before 0.27 dropped
	-- when it relayed the race.
	if old and (r.u < (old.u or 0) or (r.u == (old.u or 0) and (old.level or not level))) then
		return
	end
	local p = { start = r.start, goals = parseGoals(r.goals), level = level, by = r.by, u = r.u }
	SG.db.hiring = p
	planNews(old, p)
	levelNews(old, p)
	Hiring.Scan() -- a new or earlier start can bring recruits into the race
	ns.UI.RefreshSoon()
end

---------------------------------------------------------------------------
-- Recruits (N)
---------------------------------------------------------------------------

local function blank(name)
	return { recruit = name, recruiter = "", joined = 0, left = 0, alt = 0, again = 0, verdict = 0, vt = 0, vby = "", u = 0 }
end

local function earliest(a, b)
	if a == 0 then
		return b
	elseif b == 0 then
		return a
	end
	return math.min(a, b)
end

-- Two copies of a recruit's record make one: every fact either saw, the latest verdict.
-- The order doesn't matter, so every copy ends up the same.
local function merge(a, b)
	local c = blank(a.recruit)
	if a.recruiter ~= "" and b.recruiter ~= "" and a.recruiter ~= b.recruiter then
		-- Two copies disagree on who invited them (shouldn't happen): the earlier join's.
		local ja, jb = a.joined > 0 and a.joined or math.huge, b.joined > 0 and b.joined or math.huge
		c.recruiter = (ja < jb or (ja == jb and a.recruiter < b.recruiter)) and a.recruiter or b.recruiter
	else
		c.recruiter = a.recruiter ~= "" and a.recruiter or b.recruiter
	end
	c.joined = earliest(a.joined, b.joined)
	c.left = earliest(a.left, b.left)
	c.alt = math.max(a.alt, b.alt)
	c.again = math.max(a.again, b.again)
	local v = a
	if b.vt > a.vt or (b.vt == a.vt and (b.verdict > a.verdict or (b.verdict == a.verdict and b.vby > a.vby))) then
		v = b
	end
	c.verdict, c.vt, c.vby = v.verdict, v.vt, v.vby
	c.u = math.max(a.u, b.u)
	return c
end

local function same(a, b)
	for _, f in ipairs(HFIELDS) do
		if f ~= "u" and a[f] ~= b[f] then
			return false
		end
	end
	return true
end

-- The level a recruit must reach to count: the guild master's setting, else 20 (1: any).
function Hiring.Level()
	local p = Hiring.Plan()
	return p and p.level or LEVEL
end

-- "A recruit counts at level 20, after 7 days and the CEO's approval."
function Hiring.RuleText()
	local need = Hiring.Level()
	if need <= 1 then
		return "A recruit counts after 7 days and the CEO's approval."
	end
	return ("A recruit counts at level %d, after 7 days and the CEO's approval."):format(need)
end

-- A recruit's level, from the guild roster (nil when they aren't on it or it hasn't loaded).
local function levelOf(h)
	if SG.demo then
		return h.lvl -- demo mode's made-up recruits
	end
	return SG.rosterLevel and SG.rosterLevel[h.recruit] or nil
end
Hiring.LevelOf = levelOf

-- hired, struck, alt, again (in the guild before), left, training (below the level bar),
-- trial, review (waiting for the CEO)
local function status(h, now)
	if h.verdict == 1 and byCEO(h.vby) then
		return "hired"
	elseif h.verdict == 2 and byCEO(h.vby) then
		return "struck"
	elseif h.alt == 1 or (not SG.demo and SG.rosterAlts and SG.rosterAlts[h.recruit]) then
		return "alt"
	elseif h.again == 1 then
		return "again"
	elseif h.left > 0 then
		return "left"
	end
	local lv = levelOf(h)
	if lv and lv < Hiring.Level() then
		return "training"
	elseif (now or SG.now()) < h.joined + TRIAL then
		return "trial"
	end
	return "review"
end
Hiring.Status = status

function Hiring.StatusText(h)
	local s = status(h)
	if s == "hired" then
		return "hired, approved " .. day(h.vt)
	elseif s == "struck" then
		return "struck by the CEO"
	elseif s == "alt" then
		return "an alt of a guildmate: doesn't count"
	elseif s == "again" then
		return "was in the guild before: doesn't count"
	elseif s == "left" then
		return "left on " .. day(h.left)
	elseif s == "training" then
		return ("level %d of %d: in training"):format(levelOf(h) or 0, Hiring.Level())
	elseif s == "trial" then
		return "on trial until " .. day(h.joined + TRIAL)
	end
	return "waiting for the CEO's approval"
end

-- Each officer in the race: hires (approved), on trial (incl. waiting for approval), in
-- training (below the level bar) and their recruits since the start, best first. Officers
-- with none are listed too.
function Hiring.Board()
	local p = Hiring.Plan()
	if not p then
		return {}
	end
	local now, by = SG.now(), {}
	local function row(name)
		by[name] = by[name] or { name = name, hired = 0, trial = 0, training = 0, list = {} }
		return by[name]
	end
	if not SG.demo then
		for name in pairs(SG.roster or {}) do
			if Hiring.Competes(name) then
				row(name)
			end
		end
	end
	for _, h in pairs(hires()) do
		if h.joined >= p.start and Hiring.Competes(h.recruiter) then
			local r = row(h.recruiter)
			local s = status(h, now)
			if s == "hired" then
				r.hired = r.hired + 1
			elseif s == "trial" or s == "review" then
				r.trial = r.trial + 1
			elseif s == "training" then
				r.training = r.training + 1
			end
			r.list[#r.list + 1] = h
		end
	end
	local out = {}
	for _, r in pairs(by) do
		table.sort(r.list, function(a, b) return a.joined < b.joined end)
		out[#out + 1] = r
	end
	table.sort(out, function(a, b)
		if a.hired ~= b.hired then
			return a.hired > b.hired
		elseif a.trial ~= b.trial then
			return a.trial > b.trial
		elseif a.training ~= b.training then
			return a.training > b.training
		end
		return a.name < b.name
	end)
	return out
end

-- Everyone who joined since the start, whoever invited them (alts and returners left out).
function Hiring.CompanyCount()
	local p = Hiring.Plan()
	local n = 0
	for _, h in pairs(p and hires() or {}) do
		if h.joined >= p.start and h.recruiter ~= "" then
			local s = status(h)
			if s ~= "alt" and s ~= "again" and s ~= "struck" then
				n = n + 1
			end
		end
	end
	return n
end

-- Officers' recruits past their 7 days, waiting for the guild master, oldest first.
function Hiring.ToApprove()
	local p = Hiring.Plan()
	local out = {}
	for _, h in pairs(p and hires() or {}) do
		if h.joined >= p.start and Hiring.Competes(h.recruiter) and status(h) == "review" then
			out[#out + 1] = h
		end
	end
	table.sort(out, function(a, b) return a.joined < b.joined end)
	return out
end

-- "You: 6 hired, 2 on trial. 4 to the 100g goal." for officers in the race.
local function mineLine()
	for _, o in ipairs(Hiring.Board()) do
		if o.name == SG.myName then
			local s = ("You: %d hired, %d on trial%s."):format(o.hired, o.trial,
				o.training > 0 and (", %d in training"):format(o.training) or "")
			local g = Hiring.NextGoal()
			if g and g.n > o.hired then
				s = s .. (" %d to the %s goal."):format(g.n - o.hired, g.gold > 0 and (g.gold .. "g") or "next")
			end
			return s
		end
	end
	return nil
end

-- Popups for the officer whose recruit it is: a new hire, an approval. Chat for a strike.
local function news(old, h)
	if SG.demo or h.recruiter ~= SG.myName or not Hiring.Competes(SG.myName) then
		return
	end
	local now = SG.now()
	if (not old or old.joined == 0) and h.joined > 0 and now - h.joined < FRESH and h.alt == 0 and h.again == 0 then
		local lv, need = levelOf(h), Hiring.Level()
		ns.UI.Notice("New hire: " .. SG.shortName(h.recruit), "green", (lv and lv < need)
			and ("Your recruit  ·  counts from level %d"):format(need)
			or ("Your recruit  ·  on trial until %s"):format(day(h.joined + TRIAL)), mineLine())
	elseif h.verdict == 1 and (not old or old.verdict ~= 1) and now - h.vt < NEWS and byCEO(h.vby) then
		ns.UI.Notice("Hire approved: " .. SG.shortName(h.recruit), "green", "The CEO signed it off. It counts.", mineLine())
	elseif h.verdict == 2 and (not old or old.verdict ~= 2) and now - h.vt < NEWS and byCEO(h.vby) then
		SG.print(("The CEO struck %s from your hires."):format(SG.shortName(h.recruit)))
	end
end

local function store(h)
	hires()[h.recruit] = h
	ns.Sync.MarkHeard("hire", h.recruit, h.u)
end

function Hiring.Version(key)
	local h = hires()[key]
	return h and h.u or 0
end

function Hiring.Message(key)
	local h = hires()[key]
	if not h then
		return nil
	end
	local raw = encodeWith(h, HFIELDS, HNUM)
	return ("N|%d|%s|%s"):format(SG.VERSION, raw, SG.sign("N", raw))
end

-- What this copy found out (from the log, its own account, a verdict): merged in, and
-- sent if it adds anything.
local function update(name, facts)
	local cand = blank(name)
	for k, v in pairs(facts) do
		cand[k] = v
	end
	local old = hires()[name]
	local m = old and merge(old, cand) or cand
	if old and same(m, old) then
		return false
	end
	m.u = math.max(SG.now(), old and (old.u + 1) or 0)
	store(m)
	ns.Sync.Enqueue("hire", name, false, true)
	news(old, m)
	return true
end

function Hiring.Receive(raw, sig)
	local h = decodeWith("N", raw, sig, HFIELDS, HNUM)
	local now = SG.now()
	if not h or h.recruit == "" or h.u > now + 600 or h.joined > now + 600 or h.vt > now + 600 then
		return
	end
	if h.verdict ~= 0 and SG.guildMaster and not SG.isCEO(h.vby) then
		h.verdict, h.vt, h.vby = 0, 0, "" -- only the guild master approves or strikes
	end
	ns.Sync.MarkHeard("hire", h.recruit, h.u)
	local old = hires()[h.recruit]
	local m = old and merge(old, h) or h
	local theirs, mine = same(m, h), old and same(m, old)
	if mine and theirs then
		return
	elseif mine then
		-- They're missing something I know: send my copy (a newer version if theirs is newer).
		if h.u >= old.u then
			old.u = h.u + 1
			store(old)
			ns.Sync.Enqueue("hire", old.recruit, false, true)
		else
			ns.Sync.Enqueue("hire", old.recruit)
		end
		return
	end
	if theirs then
		m.u = math.max(h.u, old and old.u or 0)
	else
		m.u = math.max(h.u, old.u) + 1 -- facts from both copies: a new version
	end
	store(m)
	if not theirs then
		ns.Sync.Enqueue("hire", m.recruit, false, true)
	end
	news(old, m)
	if m.recruit == SG.myName then
		Hiring.CheckAccount()
	end
	if SG.isCEO(SG.myName) then
		Hiring.CheckGoals()
	end
	ns.UI.RefreshSoon()
end

-- Records of the last few months, and the race.
function Hiring.RelayList()
	local out = {}
	if SG.db.hiring then
		out[1] = { "jobs", "1" }
	end
	local cutoff = SG.now() - RELAY_DAYS * 86400
	for name, h in pairs(hires()) do
		if h.joined >= cutoff then
			out[#out + 1] = { "hire", name }
		end
	end
	return out
end

---------------------------------------------------------------------------
-- Finding recruits: the guild log, the roster and this account's characters
---------------------------------------------------------------------------

-- The guild log's invites, joins and leaves, with rough times (it says "2 hours ago").
-- nil if this client has no guild log.
local function readLog()
	if type(GetNumGuildEvents) ~= "function" or type(GetGuildEventInfo) ~= "function" then
		return nil
	end
	local ok, n = pcall(GetNumGuildEvents)
	n = ok and SG.num(n)
	if not n then
		return nil
	end
	local now, out = SG.now(), {}
	for i = 1, n do
		local ok2, kind, p1, p2, _, y, mo, d, hr = pcall(GetGuildEventInfo, i)
		kind = ok2 and SG.str(kind)
		if kind == "invite" or kind == "join" or kind == "quit" or kind == "remove" then
			local ago = (((SG.num(y) or 0) * 365 + (SG.num(mo) or 0) * 30 + (SG.num(d) or 0)) * 24 + (SG.num(hr) or 0)) * 3600
			local who, by
			if kind == "join" or kind == "quit" then
				who = SG.fullName(p1) -- "Y joins the guild", "Y has quit the guild"
			else
				who, by = SG.fullName(p2), SG.fullName(p1) -- "X invites Y", "X removes Y from the guild"
			end
			if who then
				out[#out + 1] = { kind = kind, who = who, by = by, t = now - ago }
			end
		end
	end
	return out
end

local function hasLog()
	return type(GetGuildEventInfo) == "function" and type(QueryGuildEventLog) == "function"
end

local function inGuildNow()
	local ok, g = pcall(IsInGuild)
	return ok and g == true
end

-- Ask the server for the guild log; GUILD_EVENT_LOG_UPDATE (or the timer) reads it.
local queryPending = false
local function queryLog(delay)
	if queryPending or not hasLog() then
		return
	end
	queryPending = true
	C_Timer.After(delay or 0, function()
		queryPending = false
		if not Hiring.Plan() or not inGuildNow() then
			return
		end
		pcall(QueryGuildEventLog)
		C_Timer.After(5, Hiring.Scan) -- in case the update event doesn't come
	end)
end

-- This account's characters (the saved data is shared by all of them): the guild each
-- is in and when this addon first saw it there. Never sent anywhere.
local function myGuild()
	local ok, g = pcall(GetGuildInfo, "player")
	return ok and SG.str(g) or nil
end

-- If I'm a recruit and another character of this account was in the guild before me,
-- I'm an alt: my record says so (not whose).
function Hiring.CheckAccount()
	if SG.demo or not SG.myName then
		return
	end
	local g = myGuild()
	if not g then
		return
	end
	SG.db.chars = SG.db.chars or {}
	local chars = SG.db.chars
	local me = chars[SG.myName]
	if not me or me.g ~= g then
		me = { g = g, t = SG.now() }
		chars[SG.myName] = me
	end
	local h = hires()[SG.myName]
	if not h or h.alt == 1 then
		return
	end
	for name, c in pairs(chars) do
		if name ~= SG.myName and c.g == g and (c.t or 0) < me.t then
			update(SG.myName, { alt = 1 })
			ns.UI.RefreshSoon()
			return
		end
	end
end

-- Every name on the roster and when this copy first saw it: someone already in the guild
-- before the race started who leaves and comes back isn't a new recruit.
function Hiring.OnRoster()
	if SG.demo or not SG.roster then
		return
	end
	local now = SG.now()
	local seen = SG.db.hireSeen
	if not seen then
		seen = {}
		SG.db.hireSeen = seen
	end
	local grew = false
	for name in pairs(SG.roster) do
		if not seen[name] then
			seen[name] = now
			grew = true
		end
	end
	Hiring.CheckAccount()
	if grew then
		queryLog(3) -- someone joined: who invited them?
	end
end

-- Reads the guild log into recruit records: each join since the race started, with the
-- invite before it; a leave after it; anything before it means they'd been in the guild.
function Hiring.Scan()
	local p = Hiring.Plan()
	if not p or SG.demo then
		return
	end
	local events = readLog()
	if not events then
		return
	end
	local byName = {}
	for _, e in ipairs(events) do
		byName[e.who] = byName[e.who] or {}
		table.insert(byName[e.who], e)
	end
	local seen = SG.db.hireSeen or {}
	local changed = false
	for who, list in pairs(byName) do
		local join
		for _, e in ipairs(list) do
			if e.kind == "join" and e.t >= p.start and (not join or e.t < join.t) then
				join = e
			end
		end
		if join then
			local inviter, again, left
			for _, e in ipairs(list) do
				if e.kind == "invite" then
					-- the latest invite before they joined (the log counts in whole hours)
					if e.by and e.t <= join.t + 3600 and (not inviter or e.t > inviter.t) then
						inviter = e
					end
				elseif e.t < join.t then
					again = true -- joined or left before: they'd been in the guild
				elseif e.kind ~= "join" then
					left = left and math.min(left, e.t) or e.t
				end
			end
			if seen[who] and seen[who] < p.start - 3600 then
				again = true -- on the roster before the race started
			end
			if inviter then
				local old = hires()[who]
				local t = join.t
				if old and old.joined > 0 and t > old.joined - 3600 then
					t = old.joined -- the log only counts hours: don't resend for a few minutes
				end
				if update(who, { recruiter = inviter.by, joined = t, left = left or 0, again = again and 1 or 0 }) then
					changed = true
				end
			end
		end
	end
	Hiring.CheckAccount()
	if SG.isCEO(SG.myName) then
		Hiring.CheckGoals()
	end
	if changed then
		ns.UI.RefreshSoon()
	end
end

-- Without a guild log: my own invites, from "You have invited X..." then "X has joined...".
local invited = {}
local function pattern(fmt)
	if type(fmt) ~= "string" or not fmt:find("%s", 1, true) then
		return nil
	end
	local escaped = fmt:gsub("[%^%$%(%)%.%[%]%*%+%-%?]", "%%%0") -- "%s" itself is left alone
	return "^" .. escaped:gsub("%%s", "(.+)") .. "$"
end

local invitePat, joinPat -- built once from the game's own messages

function Hiring.OnSystem(text)
	text = SG.str(text)
	if not text or SG.demo then
		return
	end
	if invitePat == nil then
		invitePat, joinPat = pattern(ERR_GUILD_INVITE_S) or false, pattern(ERR_GUILD_JOIN_S) or false
	end
	local who = invitePat and text:match(invitePat)
	if who then
		invited[SG.fullName(who) or who] = SG.now()
		return
	end
	who = joinPat and text:match(joinPat)
	if not who then
		return
	end
	who = SG.fullName(who) or who
	if hasLog() then
		queryLog(2)
		return
	end
	local p, t = Hiring.Plan(), invited[who]
	if p and t and SG.now() - t < 3600 and SG.now() >= p.start and Hiring.Competes(SG.myName) then
		update(who, { recruiter = SG.myName, joined = SG.now() })
		ns.UI.RefreshSoon()
	end
end

do
	local watch = CreateFrame("Frame")
	pcall(watch.RegisterEvent, watch, "GUILD_EVENT_LOG_UPDATE")
	pcall(watch.RegisterEvent, watch, "CHAT_MSG_SYSTEM")
	watch:SetScript("OnEvent", function(_, event, text)
		if not SG.db or not SG.myName then
			return
		end
		if event == "GUILD_EVENT_LOG_UPDATE" then
			Hiring.Scan()
		else
			Hiring.OnSystem(text)
		end
	end)
end

function Hiring.Start()
	C_Timer.After(QUERY_FIRST, function()
		queryLog()
		C_Timer.NewTicker(QUERY_EVERY, function()
			queryLog()
		end)
	end)
end

---------------------------------------------------------------------------
-- The guild master: goals, start, approvals, strikes, prizes
---------------------------------------------------------------------------

-- Goals won: on the guild master's copy, after each approval. The winner is the officer
-- whose approved hires reached the goal first (by approval, then by join).
function Hiring.CheckGoals()
	if SG.demo or not SG.isCEO(SG.myName) then
		return
	end
	local p = Hiring.Plan()
	if not p then
		return
	end
	local approved = {}
	for _, h in pairs(hires()) do
		if h.joined >= p.start and Hiring.Competes(h.recruiter) and status(h) == "hired" then
			approved[h.recruiter] = approved[h.recruiter] or {}
			table.insert(approved[h.recruiter], h)
		end
	end
	for _, list in pairs(approved) do
		table.sort(list, function(a, b)
			if a.vt ~= b.vt then
				return a.vt < b.vt
			end
			return a.joined < b.joined
		end)
	end
	local np, changed = copyPlan(p), false
	for _, g in ipairs(np.goals) do
		if g.winner == "" then
			local best, bestH
			for name, list in pairs(approved) do
				local h = list[g.n]
				if h and (not bestH or h.vt < bestH.vt or (h.vt == bestH.vt and (h.joined < bestH.joined
					or (h.joined == bestH.joined and name < best)))) then
					best, bestH = name, h
				end
			end
			if best then
				g.winner, changed = best, true
			end
		end
	end
	if changed then
		sharePlan(np)
	end
end

local function ceoOnly()
	if SG.isCEO(SG.myName) then
		return nil
	elseif not SG.guildMaster then
		return "The guild roster hasn't loaded yet. Try again in a moment."
	end
	return "Only the guild master (CEO) runs the recruiting race."
end

local function findRecruit(name)
	name = SG.str(name and (name:gsub("^%s+", ""):gsub("%s+$", "")))
	if not name then
		return nil
	end
	for key, h in pairs(hires()) do
		if SG.sameName(key, name) then
			return h
		end
	end
	return nil
end

-- /gnomes hiring goal <recruits> <gold>: adds a goal (or changes its prize). The first
-- goal starts the race.
function Hiring.SetGoal(n, gold)
	local err = ceoOnly()
	if err then
		return false, err
	end
	n, gold = math.floor(tonumber(n) or 0), math.floor(tonumber(gold) or -1)
	if n < 1 or n > 500 or gold < 0 or gold > 100000 then
		return false, "Usage: /gnomes hiring goal 10 100  (first to 10 recruits wins 100g)"
	end
	local old = Hiring.Plan()
	local p = old and copyPlan(old) or { start = SG.now(), goals = {} }
	local found
	for _, g in ipairs(p.goals) do
		if g.n == n then
			found = g
		end
	end
	if found and found.winner ~= "" then
		return false, ("%s already won the first-to-%d goal."):format(SG.shortName(found.winner), n)
	elseif found then
		found.gold = gold
	elseif #p.goals >= MAX_GOALS then
		return false, ("%d goals at most. Remove one first: /gnomes hiring remove <recruits>."):format(MAX_GOALS)
	else
		p.goals[#p.goals + 1] = { n = n, gold = gold, winner = "", paid = 0 }
		table.sort(p.goals, function(a, b) return a.n < b.n end)
	end
	sharePlan(p)
	Hiring.Scan()
	local msg = ("Recruiting goal: first to %d recruits wins %dg."):format(n, gold)
	if not old then
		msg = msg .. " The race starts now: officers' invites from today on count. /gnomes hiring start <days> counts earlier ones."
	end
	return true, msg
end

function Hiring.RemoveGoal(n)
	local err = ceoOnly()
	if err then
		return false, err
	end
	local old = Hiring.Plan()
	n = math.floor(tonumber(n) or 0)
	if not old then
		return false, "There's no recruiting race yet."
	end
	local p = copyPlan(old)
	for i, g in ipairs(p.goals) do
		if g.n == n then
			if g.winner ~= "" then
				return false, ("%s already won that goal; it stays on record."):format(SG.shortName(g.winner))
			end
			table.remove(p.goals, i)
			sharePlan(p)
			return true, ("Removed the first-to-%d goal."):format(n)
		end
	end
	return false, ("No first-to-%d goal. Usage: /gnomes hiring remove 10"):format(n)
end

-- /gnomes hiring start <days>: count officers' invites from that many days back (0 = now),
-- until a goal has been won.
function Hiring.SetStart(days)
	local err = ceoOnly()
	if err then
		return false, err
	end
	days = math.floor(tonumber(days) or -1)
	if days < 0 or days > MAX_BACKDATE then
		return false, ("Usage: /gnomes hiring start 3  (count invites from 3 days ago; 0 to %d)"):format(MAX_BACKDATE)
	end
	local old = Hiring.Plan()
	local p = old and copyPlan(old) or { goals = {} }
	for _, g in ipairs(p.goals) do
		if g.winner ~= "" then
			return false, "A goal has been won: the race's start can't move any more."
		end
	end
	p.start = SG.now() - days * 86400
	sharePlan(p)
	Hiring.Scan()
	return true, ("The recruiting race counts officers' invites from %s on."):format(day(p.start))
		.. (#p.goals == 0 and " Add a goal next: /gnomes hiring goal 10 100" or "")
end

-- /gnomes hiring level <level>: recruits count once they reach it (1: at any level).
function Hiring.SetLevel(n)
	local err = ceoOnly()
	if err then
		return false, err
	end
	n = math.floor(tonumber(n) or 0)
	if n < 1 or n > MAX_LEVEL then
		return false, ("Usage: /gnomes hiring level 20  (recruits count once they reach it; 1 for any level). Now: %d."):format(Hiring.Level())
	end
	local old = Hiring.Plan()
	if not old then
		return false, "There's no recruiting race yet. Start one with a goal: /gnomes hiring goal 10 100"
	end
	local p = copyPlan(old)
	p.level = n
	sharePlan(p)
	ns.UI.RefreshSoon()
	if n <= 1 then
		return true, "Recruits now count at any level, after 7 days and your approval."
	end
	return true, ("Recruits now count once they reach level %d, after 7 days and your approval."):format(n)
end

function Hiring.Approve(name)
	local err = ceoOnly()
	if err then
		return false, err
	end
	local h = findRecruit(name)
	if not h then
		return false, ("No recruit called %s on record. /gnomes hiring lists them."):format(tostring(name or "?"))
	end
	local who = SG.shortName(h.recruit)
	local was = status(h)
	local lv, need = levelOf(h), Hiring.Level()
	if was == "hired" then
		return false, who .. " is already approved."
	elseif lv and lv < need then
		return false, ("%s is level %d: recruits count once they reach level %d."):format(who, lv, need)
	elseif SG.now() < h.joined + TRIAL then
		return false, ("%s is on trial until %s: a recruit counts after 7 days in the guild."):format(who, day(h.joined + TRIAL))
	end
	update(h.recruit, { verdict = 1, vt = SG.now(), vby = SG.myName })
	Hiring.CheckGoals()
	ns.UI.RefreshSoon()
	local note = ({ alt = " It was flagged as an alt: your call.", again = " They'd been in the guild before.",
		left = " They've left the guild.", struck = " You had struck it before." })[was] or ""
	if not Hiring.Competes(h.recruiter) then
		note = note .. (" %s isn't in the race, so it only counts for the company."):format(firstName(h.recruiter))
	end
	return true, ("Approved %s as %s's hire.%s"):format(who, firstName(h.recruiter), note)
end

function Hiring.Strike(name)
	local err = ceoOnly()
	if err then
		return false, err
	end
	local h = findRecruit(name)
	if not h then
		return false, ("No recruit called %s on record. /gnomes hiring lists them."):format(tostring(name or "?"))
	end
	update(h.recruit, { verdict = 2, vt = SG.now(), vby = SG.myName })
	ns.UI.RefreshSoon()
	return true, ("Struck %s: it doesn't count for %s."):format(SG.shortName(h.recruit), firstName(h.recruiter))
end

-- The earliest goal won and not yet paid.
function Hiring.Unpaid()
	local p = Hiring.Plan()
	for _, g in ipairs(p and p.goals or {}) do
		if g.winner ~= "" and g.paid ~= 1 and g.gold > 0 then
			return g
		end
	end
	return nil
end

function Hiring.MarkPaid()
	local err = ceoOnly()
	if err then
		return false, err
	end
	local g = Hiring.Unpaid()
	if not g then
		return false, "No recruiting prize is waiting to be paid."
	end
	local p = copyPlan(Hiring.Plan())
	for _, x in ipairs(p.goals) do
		if x.n == g.n then
			x.paid = 1
		end
	end
	sharePlan(p)
	return true, ("Marked the %dg recruiting prize (first to %d) paid to %s."):format(g.gold, g.n, SG.shortName(g.winner))
end

-- The guild master's to-do in chat: hires to approve (whenever new ones are ready) and
-- a prize to pay (once per session per goal). Called by the 30-second ticker.
local remindedHire, remindedPrize = {}, {}
function Hiring.Remind()
	if SG.demo or not SG.guildMaster or not SG.isCEO(SG.myName) then
		return
	end
	local list = Hiring.ToApprove()
	local fresh = false
	for _, h in ipairs(list) do
		if not remindedHire[h.recruit] then
			fresh = true
		end
		remindedHire[h.recruit] = true
	end
	if fresh then
		local names = {}
		for i, h in ipairs(list) do
			if i <= 4 then
				names[i] = ("%s (%s)"):format(SG.shortName(h.recruit), firstName(h.recruiter))
			end
		end
		SG.print(("%d hire%s to approve: %s%s. Real recruits, not alts? /gnomes hiring, then click each one."):format(
			#list, #list == 1 and "" or "s", table.concat(names, ", "), #list > 4 and (" and %d more"):format(#list - 4) or ""))
	end
	local g = Hiring.Unpaid()
	if g and not remindedPrize[g.n] then
		remindedPrize[g.n] = true
		SG.print(("Recruiting prize to pay: %dg to %s (first to %d). Mail it, then type /gnomes hiring paid."):format(
			g.gold, SG.shortName(g.winner), g.n))
	end
end

-- /gnomes test hiring: what this copy reads from the guild log, and the records it holds.
-- Nothing is recorded or sent. Also shows the "New hire" popup.
function Hiring.Debug()
	local p = Hiring.Plan()
	if not hasLog() then
		SG.print("Guild log: not available on this client. Only your own invites can be counted (from the chat lines).")
	else
		pcall(QueryGuildEventLog)
		SG.print("Reading the guild log...")
	end
	ns.UI.Notice("New hire: Brakkas Ironhide", "green", ("Your recruit  ·  on trial until %s"):format(day(SG.now() + TRIAL)),
		"Test popup: nothing was recorded.")
	C_Timer.After(3, function()
		local events = readLog()
		local from = p and p.start or (SG.now() - MAX_BACKDATE * 86400)
		if events then
			print(("  %d invite, join and leave entries in the log. Joins since %s:"):format(#events, day(from)))
			local shown = 0
			for _, e in ipairs(events) do
				if e.kind == "join" and e.t >= from then
					local inv
					for _, x in ipairs(events) do
						if x.kind == "invite" and x.who == e.who and x.by and x.t <= e.t + 3600 and (not inv or x.t > inv.t) then
							inv = x
						end
					end
					print(("    %s joined %s, invited by %s%s"):format(SG.shortName(e.who), SG.ago(e.t),
						inv and SG.shortName(inv.by) or "? (invite not in the log)",
						inv and Hiring.Competes(inv.by) and "  (in the race)" or ""))
					shown = shown + 1
				end
			end
			if shown == 0 then
				print("    none")
			end
		end
		if not p then
			print("  No race yet: the CEO starts it with /gnomes hiring goal 10 100.")
			return
		end
		print(("  Race since %s, %d goal%s. Recruits on record:"):format(day(p.start), #p.goals, #p.goals == 1 and "" or "s"))
		local n = 0
		for name, h in pairs(hires()) do
			if h.joined >= p.start then
				print(("    %s  (by %s): %s"):format(SG.shortName(name), h.recruiter ~= "" and firstName(h.recruiter) or "?",
					Hiring.StatusText(h)))
				n = n + 1
			end
		end
		if n == 0 then
			print("    none yet")
		end
	end)
end
