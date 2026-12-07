-- Smoking Gnomes Inc.: weekly payroll.
--
-- Every job title has a weekly salary (SG.TITLES in Core.lua). After the weekly reset,
-- everyone who harvested at least one honorable gnome last week is owed their title's
-- salary ("no work, no pay"); the guild master (CEO) is not on the payroll. Officers can
-- cap the total: above the cap, every salary is cut by the same share.
-- Officers pay by hand, then mark the week paid. That makes one signed record per week,
-- relayed like the others and accepted only from the guild master and officers:
--   P|version|week|total|count|percent|by|u|signature
-- Employees on that payroll get a popup when it arrives. Nothing goes to guild chat.

local _, ns = ...
local SG = ns.SG

local Payroll = {}
ns.Payroll = Payroll

local START_WEEK = 20789 -- the week ending 2 Dec 2026 is the first payroll
local FIELDS = { "week", "total", "count", "percent", "by", "u" }
local NUMBERS = { week = true, total = true, count = true, percent = true, u = true }

local function db()
	SG.db.payroll = SG.db.payroll or {}
	return SG.db.payroll
end

Payroll.START_WEEK = START_WEEK

-- The first week the payroll covers: from when the guild master switched it on.
function Payroll.FirstWeek()
	return math.max(START_WEEK, ns.Company.Get().from or START_WEEK)
end

-- The cap in gold (0 = no cap): a company rule, the same for everyone.
function Payroll.Cap()
	return ns.Company.Get().cap or 0
end

-- The payroll for the week ending `week`. With `live`, the current week so far.
-- Everyone who worked is listed, unpaid titles too (pay 0), so people see where they stand.
-- Returns rows { name, honor, title, pay } (highest pay first), the total, and the
-- percentage paid (100 unless the cap cut it). `percent` forces a percentage (a paid week).
function Payroll.Compute(week, live, percent)
	local cur = SG.weekId()
	local rows, total = {}, 0
	if ns.Company.Get().payroll ~= 1 then
		return rows, 0, 100 -- this company doesn't pay salaries
	end
	for name, e in pairs(SG.db.players) do
		local worked, lifetime
		if live then
			worked = e.weekId == cur and (e.hw or e.week or 0) or 0
			lifetime = SG.honorCount(e)
		else
			worked = SG.lastWeekHonor(e, week + 7)
			-- The title held at the end of that week: this week's gnomes don't count yet.
			lifetime = SG.honorCount(e) - (e.weekId == cur and week + 7 == cur and (e.hw or e.week or 0) or 0)
		end
		-- The guild master (CEO) is never paid, so isn't listed.
		local ceo = SG.guildMaster and SG.sameName(name, SG.guildMaster)
		if worked > 0 and not ceo then
			local title, _, _, pay = SG.jobTitle(name, lifetime)
			rows[#rows + 1] = { name = name, honor = worked, title = title, pay = pay, lifetime = lifetime, e = e }
			total = total + pay
		end
	end
	if not percent then
		percent = 100
		local cap = Payroll.Cap() * 10000
		if cap > 0 and total > cap then
			percent = math.floor(cap / total * 100)
		end
	end
	if percent < 100 then
		total = 0
		for _, r in ipairs(rows) do
			r.pay = math.floor(r.pay * percent / 100 / 100) * 100 -- whole silver
			total = total + r.pay
		end
	end
	table.sort(rows, function(a, b)
		if a.pay ~= b.pay then
			return a.pay > b.pay
		end
		if a.honor ~= b.honor then
			return a.honor > b.honor
		end
		return a.name < b.name
	end)
	return rows, total, percent
end

-- The week the payroll view shows: last week, or the current week as a preview while
-- the first payroll week is still running.
function Payroll.ViewWeek()
	local last = SG.weekId() - 7
	if last < Payroll.FirstWeek() then
		return SG.weekId(), true
	end
	return last, false
end

function Payroll.Record(week)
	return db()[week]
end

---------------------------------------------------------------------------
-- Paid records
---------------------------------------------------------------------------

local function encode(p)
	local out = {}
	for i, f in ipairs(FIELDS) do
		local v = p[f]
		if NUMBERS[f] then
			out[i] = tostring(math.max(0, math.floor(tonumber(v) or 0)))
		else
			out[i] = tostring(v or ""):gsub("|", "")
		end
	end
	return table.concat(out, "|")
end

local function decode(raw, sig)
	if type(raw) ~= "string" or sig ~= SG.sign("P", raw) then
		return nil
	end
	local parts = { strsplit("|", raw) }
	if #parts ~= #FIELDS then
		return nil
	end
	local p = {}
	for i, f in ipairs(FIELDS) do
		if NUMBERS[f] then
			p[f] = tonumber(parts[i])
			if not p[f] then
				return nil
			end
		else
			p[f] = parts[i]
		end
	end
	return p.by ~= "" and p or nil
end

function Payroll.Version(key)
	local p = db()[tonumber(key)]
	return p and p.u or 0
end

function Payroll.Message(key)
	local p = db()[tonumber(key)]
	if not p then
		return nil
	end
	local raw = encode(p)
	return ("P|%d|%s|%s"):format(SG.VERSION, raw, SG.sign("P", raw))
end

-- Every paid week, or only weeks from `fromWeek` on.
function Payroll.RelayList(fromWeek)
	local out = {}
	for week in pairs(db()) do
		if not fromWeek or week >= fromWeek then
			out[#out + 1] = { "payroll", tostring(week) }
		end
	end
	return out
end

-- Tell me if I was on a payroll that was just paid.
local function notifyMine(p)
	if p.by == SG.myName then
		return
	end
	local rows = Payroll.Compute(p.week, false, p.percent)
	for _, r in ipairs(rows) do
		if r.name == SG.myName and r.pay > 0 then
			ns.UI.Notice("Payroll processed", "gold", ("Your salary: %s"):format(SG.money(r.pay)),
				("%s as %s, week ending %s. Check your mail."):format(SG.shortName(p.by), r.title, ns.Hall.WeekLabel(p.week)))
			return
		end
	end
end

function Payroll.Receive(raw, sig)
	local p = decode(raw, sig)
	if not p or p.week < START_WEEK or p.week > SG.weekId() then
		return
	end
	ns.Sync.MarkHeard("payroll", tostring(p.week), p.u)
	if SG.IsOfficer(p.by) == false then
		return
	end
	local old = db()[p.week]
	if old and p.u <= (old.u or 0) then
		return
	end
	db()[p.week] = p
	if not old and SG.now() - p.u < 7 * 86400 then
		notifyMine(p)
	end
	ns.UI.RefreshSoon()
end

---------------------------------------------------------------------------
-- Officer commands
---------------------------------------------------------------------------

-- For now only the guild master (CEO) pays, so nobody is ever paid twice.
Payroll.OFFICER_NOTE = "The CEO pays salaries and bonuses, so nobody gets paid twice. To chip in, deposit gold in the guild bank."

-- /gnomes payroll paid: last week's payroll has been paid out.
function Payroll.MarkPaid()
	if not SG.isCEO(SG.myName) then
		return false, SG.IsOfficer(SG.myName) == true and Payroll.OFFICER_NOTE or "Only the CEO can mark the payroll paid."
	end
	local week, preview = Payroll.ViewWeek()
	if preview then
		return false, ("The first payroll is for the week ending %s. Pay it after that reset."):format(ns.Hall.WeekLabel(Payroll.FirstWeek()))
	end
	if db()[week] then
		return false, ("The payroll for the week ending %s is already marked paid."):format(ns.Hall.WeekLabel(week))
	end
	local rows, total, percent = Payroll.Compute(week)
	local paidRows = 0
	for _, r in ipairs(rows) do
		if r.pay > 0 then
			paidRows = paidRows + 1
		end
	end
	if paidRows == 0 then
		return false, "Nobody is owed a salary for last week."
	end
	local p = { week = week, total = total, count = paidRows, percent = percent, by = SG.myName, u = SG.now() }
	db()[week] = p
	ns.Sync.MarkHeard("payroll", tostring(week), p.u)
	ns.Sync.Enqueue("payroll", tostring(week), true, true)
	ns.UI.RefreshSoon()
	return true, ("Payroll for the week ending %s marked paid: %d employee%s, %s in total."):format(
		ns.Hall.WeekLabel(week), paidRows, paidRows == 1 and "" or "s", SG.money(total))
end

-- The CEO's pay to-do for last week, in chat: salaries not yet marked paid, and an
-- Employee of the Week bonus not yet marked paid. (Spy rewards: see Bounty.Load.)
-- Called by the 30-second ticker, so it comes shortly after login, and shortly after the
-- weekly reset for a CEO who is online then; once per session per week.
local remindedWeek
function Payroll.Remind()
	local cur = SG.weekId()
	if remindedWeek == cur or not SG.guildMaster then
		return -- already said, or the roster hasn't loaded yet (asked again in 30 s)
	end
	remindedWeek = cur
	if not SG.isCEO(SG.myName) then
		return
	end
	local week, preview = Payroll.ViewWeek()
	if not preview and not db()[week] then
		local rows, total = Payroll.Compute(week)
		local n = 0
		for _, r in ipairs(rows) do
			if r.pay > 0 then
				n = n + 1
			end
		end
		if n > 0 then
			SG.print(("Payroll to pay for the week ending %s: %d employee%s, %s in total. Mail it, then type /gnomes payroll paid. /gnomes payroll shows who."):format(
				ns.Hall.WeekLabel(week), n, n == 1 and "" or "s", SG.money(total)))
		end
	end
	local h = ns.Hall.Week(cur - 7)
	if h and (h.prize or 0) > 0 and (h.paid or 0) == 0 and not SG.isCEO(h.winner) then
		SG.print(("Employee of the Week bonus to pay: %dg to %s. Mail it, then type /gnomes paid."):format(h.prize, SG.shortName(h.winner)))
	end
end

-- /gnomes payroll cap <gold>: the most the payroll may cost in a week (0 = no cap). A
-- company rule now, so only the guild master sets it (also /gnomes company cap).
function Payroll.SetCap(gold)
	gold = math.floor(tonumber(gold) or -1)
	if gold < 0 then
		return false, "Usage: /gnomes payroll cap 25  (gold per week, 0 for no cap)"
	end
	local ok, err = ns.Company.Set("cap", gold)
	if not ok then
		return false, err
	end
	return true, gold > 0 and ("Payroll capped at %dg a week. Above that, every salary is cut by the same share."):format(gold)
		or "Payroll cap removed."
end

---------------------------------------------------------------------------
-- Company rules: set by the guild master and the same for the whole guild, so the addon
-- fits any guild (a "franchise") without code changes. One signed record, relayed like
-- the others and only counted when it comes from the current guild master:
--   G|version|officers|payroll|scale|cap|announce|from|by|u|signature
-- officers: how many top guild ranks count as officers (spy reports, the bonus, naming
-- the Employee of the Week); payroll: 1 when job titles earn salaries; scale: salaries as
-- a percentage of the ladder; cap: the most a week's payroll may cost, in gold (0 = none);
-- announce: 1 to post the Employee of the Week in guild chat; from: the first week the
-- payroll covers. Older versions ignore G messages and keep Smoking Gnomes' own rules.
---------------------------------------------------------------------------

local Company = {}
ns.Company = Company

local GFIELDS = { "officers", "payroll", "scale", "cap", "announce", "from", "by", "u" }
local GNUM = { officers = true, payroll = true, scale = true, cap = true, announce = true, from = true, u = true }
local HOME_GUILD = "Smoking Gnomes" -- the original company: these were its rules before
local isHomeGuild -- true or false once the game has said which guild we're in

local function home()
	if isHomeGuild == nil then
		local ok, name = pcall(GetGuildInfo, "player")
		name = ok and SG.str(name)
		if name then
			isHomeGuild = name == HOME_GUILD
		end
	end
	return isHomeGuild ~= false -- unknown yet: keep the old rules rather than switch them off
end

-- The rules before the guild master sets any: Smoking Gnomes keeps what it had; any other
-- guild starts without a payroll, so nobody is "owed" salaries their guild never offered.
local function defaults()
	local mine = home()
	return {
		officers = 2, payroll = mine and 1 or 0, scale = 100, announce = 1, from = START_WEEK,
		cap = mine and SG.db and SG.db.settings.payrollCap or 0, -- the old per-computer cap, if set
	}
end

local function encodeG(c)
	local out = {}
	for i, f in ipairs(GFIELDS) do
		if GNUM[f] then
			out[i] = tostring(math.max(0, math.floor(tonumber(c[f]) or 0)))
		else
			out[i] = (tostring(c[f] or ""):gsub("|", ""))
		end
	end
	return table.concat(out, "|")
end

local function decodeG(raw, sig)
	if type(raw) ~= "string" or sig ~= SG.sign("G", raw) then
		return nil
	end
	local p = { strsplit("|", raw) }
	if #p ~= #GFIELDS then
		return nil
	end
	local c = { raw = raw, sig = sig }
	for i, f in ipairs(GFIELDS) do
		if GNUM[f] then
			c[f] = tonumber(p[i])
			if not c[f] then
				return nil
			end
		else
			c[f] = p[i]
		end
	end
	if c.by == "" or c.officers < 1 or c.officers > 10 or c.scale < 10 or c.scale > 500 then
		return nil
	end
	return c
end

local checked = false
-- The rules in force: the guild master's record, or the defaults until there is one.
function Company.Get()
	if SG.pretendFranchise then
		return { officers = 2, payroll = 0, scale = 100, announce = 1, from = START_WEEK, cap = 0 } -- /gnomes test franchise
	end
	local c = SG.db and SG.db.company
	if c and not checked then
		checked = true
		c = decodeG(c.raw, c.sig) -- a hand-edited saved file doesn't count
		SG.db.company = c
	end
	if c and SG.isCEO(c.by) then
		return c
	end
	return defaults()
end

function Company.Version()
	local c = SG.db.company
	return c and c.u or 0
end

function Company.Message()
	local c = SG.db.company
	return c and ("G|%d|%s|%s"):format(SG.VERSION, c.raw, c.sig)
end

function Company.Receive(raw, sig)
	local c = decodeG(raw, sig)
	if not c or c.u > SG.now() + 600 then
		return
	end
	ns.Sync.MarkHeard("company", "1", c.u)
	if SG.guildMaster and not SG.isCEO(c.by) then
		return -- only the guild master sets the rules
	end
	local old = SG.db.company
	if old and c.u <= (old.u or 0) then
		return
	end
	SG.db.company = c
	if old and SG.now() - c.u < 600 then
		SG.print(("%s updated the company rules. /gnomes company shows them."):format(SG.shortName(c.by)))
	end
	ns.UI.RefreshSoon()
end

-- The guild master changes one rule; everyone online gets it at once, others at login.
function Company.Set(key, value)
	if not SG.isCEO(SG.myName) then
		return false, "Only the guild master (the CEO) sets the company rules."
	end
	local now = Company.Get()
	local c = {}
	for k in pairs(GNUM) do
		c[k] = now[k]
	end
	if key == "payroll" and value == 1 and c.payroll ~= 1 then
		c.from = SG.weekId() -- salaries start with the week running now
	end
	c[key] = value
	c.by = SG.myName
	local old = SG.db.company
	c.u = math.max(SG.now(), (old and old.u or 0) + 1)
	c.raw = encodeG(c)
	c.sig = SG.sign("G", c.raw)
	SG.db.company = c
	ns.Sync.MarkHeard("company", "1", c.u)
	ns.Sync.Enqueue("company", "1", true, true)
	ns.UI.RefreshSoon()
	return true
end

-- /gnomes company: the rules in force, as chat lines.
function Company.Describe()
	local c = Company.Get()
	local rec = SG.db.company
	local set = rec and SG.isCEO(rec.by)
	local lines = {
		("Company rules%s:"):format(set and (" (set by " .. SG.shortName(rec.by) .. ")") or " (defaults: the guild master hasn't set any)"),
		("  Officers: the top %d guild rank%s. They report spies, set the bonus and name the Employee of the Week."):format(
			c.officers, c.officers == 1 and "" or "s"),
	}
	if c.payroll == 1 then
		lines[#lines + 1] = ("  Payroll: on, %d%% of the job-title salaries%s, from the week ending %s."):format(c.scale,
			c.cap > 0 and (", capped at " .. c.cap .. "g a week") or "", ns.Hall.WeekLabel(math.max(START_WEEK, c.from)))
	else
		lines[#lines + 1] = "  Payroll: off. Job titles are for bragging rights only."
	end
	lines[#lines + 1] = ("  Employee of the Week in guild chat: %s."):format(c.announce == 1 and "on" or "off")
	return lines
end
