-- Smoking Gnomes Inc.: contests. The guild master (CEO) starts a timed hunt and picks the
-- targets: an Alliance race, a class, or both (or anyone), fair fights only or every kill,
-- the start, the length and a gold prize. Every employee's killing blows on those targets
-- score, with the weekly board's points, and the CEO's copy names the winner after the end.
-- The CEO is the referee and pays the prize: his own kills count for the company only.
--
-- Records (signed, relayed like the others):
--   T|version|id|race|class|fair|start|stop|prize|by|winner|final|paid|u|signature  a contest
--   X|version|id|contest|killer|t|victim|race|class|pts|signature                   a kill in one
-- Only the guild master's contest records count. Kill records never change. A contest the
-- CEO cancels before it starts gets stop = start; one he ends early, stop = the time he did.

local _, ns = ...
local SG = ns.SG

local Contest = {}
ns.Contest = Contest

local GRACE = 120               -- the CEO's copy names the winner this long after the end
local SHOW_DAYS = 7             -- the PvP tab's Contest view stays this long after the end
local KEEP_DAYS = 60            -- kill records kept this long after their contest ended
local RELAY_DAYS = 14           -- contests and their kills relayed this long after the end
local PRIZE_DAYS = 60           -- an unpaid prize stays on the CEO's to-do this long
local NEWS = 86400              -- popups only for news this recent
local MAX_PRIZE = 100000

local CFIELDS = { "id", "race", "class", "fair", "start", "stop", "prize", "by", "winner", "final", "paid", "u" }
local CNUM = { fair = true, start = true, stop = true, prize = true, final = true, paid = true, u = true }
local KFIELDS = { "id", "contest", "killer", "t", "victim", "race", "class", "pts" }
local KNUM = { t = true, pts = true }

-- The choices on the CEO's form: the game's own race and class tokens, everything the
-- Alliance plays on Forever (Dwarf shamans and the Skyborne race too, unlike classic).
-- Older copies don't need these lists to score a kill, only to name the contest.
Contest.RACES = {
	{ "Gnome", "Gnome", "Gnomes" }, { "Human", "Human", "Humans" },
	{ "Dwarf", "Dwarf", "Dwarves" }, { "NightElf", "Night Elf", "Night Elves" },
	{ "Skyborne", "Skyborne", "Skyborne" },
}
Contest.CLASSES = {
	{ "WARRIOR", "Warrior" }, { "PALADIN", "Paladin" }, { "HUNTER", "Hunter" }, { "ROGUE", "Rogue" },
	{ "PRIEST", "Priest" }, { "SHAMAN", "Shaman" }, { "MAGE", "Mage" }, { "WARLOCK", "Warlock" },
	{ "DRUID", "Druid" },
}
Contest.STARTS = {
	{ 0, "Now" }, { 1800, "In 30 min" }, { 3600, "In 1 hour" }, { 7200, "In 2 hours" },
	{ 14400, "In 4 hours" }, { 43200, "In 12 hours" }, { 86400, "In 24 hours" },
}
Contest.LENGTHS = {
	{ 3600, "1 hour" }, { 7200, "2 hours" }, { 10800, "3 hours" }, { 21600, "6 hours" }, { 43200, "12 hours" },
	{ 86400, "1 day" }, { 2 * 86400, "2 days" }, { 3 * 86400, "3 days" }, { 7 * 86400, "1 week" },
}

local function contests()
	SG.db.contests = SG.db.contests or {}
	return SG.db.contests
end

local function kills()
	SG.db.ckills = SG.db.ckills or {}
	return SG.db.ckills
end

local function find(list, token)
	for _, item in ipairs(list) do
		if item[1] == token then
			return item
		end
	end
	return nil
end

local function firstName(name)
	local s = SG.shortName(name) or ""
	return s:match("^(%S+)") or s
end

local function ordinal(n)
	local m = n % 100
	return n .. ((m >= 11 and m <= 13) and "th" or ({ "st", "nd", "rd" })[n % 10] or "th")
end

-- "20:00", or "Sat 20:00" when it isn't today.
local function clock(t)
	if date("%Y%m%d", t) == date("%Y%m%d", SG.now()) then
		return date("%H:%M", t)
	end
	return date("%a %H:%M", t)
end
Contest.Clock = clock

local function copy(c)
	local n = {}
	for k, v in pairs(c) do
		n[k] = v
	end
	return n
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

-- The guild master's word. With the roster not loaded yet it's kept and checked again
-- when used; demo mode's made-up company counts.
local function byCEO(name)
	return SG.demo or not SG.guildMaster or SG.isCEO(name)
end

---------------------------------------------------------------------------
-- Names and states
---------------------------------------------------------------------------

-- "Night Elf Druid Hunt", "Mage Hunt", "Dwarf Hunt", "Gnome Harvest", "Alliance Hunt".
function Contest.Name(c)
	local r, cl = find(Contest.RACES, c.race), find(Contest.CLASSES, c.class)
	if r and r[1] == "Gnome" and not cl then
		return "Gnome Harvest"
	end
	local parts = {}
	parts[#parts + 1] = r and r[2] or nil
	parts[#parts + 1] = cl and cl[2] or nil
	return (#parts > 0 and table.concat(parts, " ") or "Alliance") .. " Hunt"
end

-- "Night Elf Druids", "Mages", "Dwarves", "Alliance players".
function Contest.Targets(c)
	local r, cl = find(Contest.RACES, c.race), find(Contest.CLASSES, c.class)
	if cl then
		return (r and (r[2] .. " ") or "") .. cl[2] .. "s"
	end
	return r and r[3] or "Alliance players"
end

-- "Night Elf Druid", for a kill: the game's race and class tokens in words.
function Contest.VictimText(race, class)
	local r, cl = find(Contest.RACES, race), find(Contest.CLASSES, class)
	local rt = r and r[2] or (race ~= "" and race) or nil
	local ct = cl and cl[2] or (class ~= "" and (class:sub(1, 1) .. class:sub(2):lower())) or nil
	if rt and ct then
		return rt .. " " .. ct
	end
	return rt or ct or "Alliance player"
end

-- "soon", "live", "over" or "cancelled".
function Contest.State(c, now)
	now = now or SG.now()
	if c.stop <= c.start then
		return "cancelled"
	elseif now < c.start then
		return "soon"
	elseif now < c.stop then
		return "live"
	end
	return "over"
end

local function open(c, now)
	local s = Contest.State(c, now)
	return s == "soon" or s == "live"
end

-- The contest to show: the one running or coming up, else the latest that ended in the
-- last week. nil if none.
function Contest.Current()
	local now, best = SG.now(), nil
	for _, c in pairs(contests()) do
		local s = Contest.State(c, now)
		if byCEO(c.by) and s ~= "cancelled" and (s ~= "over" or now - c.stop < SHOW_DAYS * 86400) then
			if not best then
				best = c
			else
				local a, b = open(c, now), open(best, now)
				if a ~= b then
					best = a and c or best
				elseif a then
					best = c.start < best.start and c or best
				else
					best = c.stop > best.stop and c or best
				end
			end
		end
	end
	return best
end

-- The PvP tab's Contest view shows a contest only while it's coming up or running; once
-- it's over it's gone from there (the winner's popup and the CEO's prize to-do stay).
function Contest.IsOpen(c)
	return c ~= nil and open(c)
end

-- The standings: one row per employee who scored, best first, and the company's total
-- kills (the CEO's included; he doesn't compete).
function Contest.Board(c)
	local by, total = {}, 0
	for _, k in pairs(kills()) do
		if k.contest == c.id and k.t >= c.start and k.t < c.stop then
			total = total + 1
			if k.killer ~= c.by and not SG.isCEO(k.killer) then
				local r = by[k.killer]
				if not r then
					r = { name = k.killer, q = 0, n = 0, last = 0 }
					by[k.killer] = r
				end
				r.q, r.n = r.q + k.pts, r.n + 1
				if k.t > r.last then
					r.last, r.lastKill = k.t, k
				end
			end
		end
	end
	local list = {}
	for _, r in pairs(by) do
		list[#list + 1] = r
	end
	-- Points, then kills, then whoever got there first.
	table.sort(list, function(a, b)
		if a.q ~= b.q then
			return a.q > b.q
		elseif a.n ~= b.n then
			return a.n > b.n
		elseif a.last ~= b.last then
			return a.last < b.last
		end
		return a.name < b.name
	end)
	return list, total
end

-- "2nd, 0.5 behind Grimtusk" for an employee in the contest, or nil.
function Contest.Standing(c, name)
	local list = Contest.Board(c)
	for i, r in ipairs(list) do
		if r.name == name then
			if i == 1 then
				local second = list[2]
				if not second then
					return "1st"
				elseif second.q < r.q then
					return ("1st, %s ahead"):format(SG.points(r.q - second.q))
				end
				return "1st, tied on points"
			end
			local above = list[i - 1]
			if above.q > r.q then
				return ("%s, %s behind %s"):format(ordinal(i), SG.points(above.q - r.q), firstName(above.name))
			end
			return ("%s, tied with %s on points"):format(ordinal(i), firstName(above.name))
		end
	end
	return nil
end

-- The line under a kill popup: where my kill leaves me.
function Contest.StandingLine(c)
	if c.by == SG.myName or SG.isCEO(SG.myName) then
		return Contest.Name(c) .. ": counts for the company (you're the referee)."
	end
	local s = Contest.Standing(c, SG.myName)
	return s and (Contest.Name(c) .. ": " .. s .. ".") or nil
end

-- "Prize 100g  ·  fair fights only" (the popups' last line).
local function terms(c)
	local parts = {}
	if c.prize > 0 then
		parts[#parts + 1] = ("Prize %dg"):format(c.prize)
	end
	parts[#parts + 1] = c.fair == 1 and "fair fights only" or "every kill counts"
	local s = table.concat(parts, "  ·  ")
	return (s:gsub("^%l", string.upper))
end

---------------------------------------------------------------------------
-- Popups
---------------------------------------------------------------------------

local announced = {} -- contests whose start this session has already shown

local function announce(c)
	if announced[c.id] or SG.demo then
		return
	end
	announced[c.id] = true
	local now = SG.now()
	ns.UI.Notice((now - c.start < 300 and "Contest started: " or "Contest on: ") .. Contest.Name(c), "gold",
		("%s  ·  until %s"):format(Contest.Targets(c), clock(c.stop)), terms(c) .. ".")
end

local function winnerNews(c)
	local name = Contest.Name(c)
	if c.winner == "" then
		ns.UI.Notice(name .. " is over", "white", "Nobody scored.", "Better luck next time.")
		return
	end
	local list = Contest.Board(c)
	local w, mine
	for i, r in ipairs(list) do
		if r.name == c.winner then
			w = r
		end
		if r.name == SG.myName then
			mine = i
		end
	end
	local score = w and ("%s points, %d kill%s"):format(SG.points(w.q), w.n, w.n == 1 and "" or "s") or ""
	if c.winner == SG.myName then
		ns.UI.Notice("You win the " .. name, "gold", score,
			c.prize > 0 and ("The CEO mails you the %dg prize."):format(c.prize) or "Bragging rights are yours.")
	else
		ns.UI.Notice(("%s wins the %s"):format(firstName(c.winner), name), "gold",
			score .. (c.prize > 0 and ("  ·  prize %dg"):format(c.prize) or ""), mine and ("You finished %s."):format(ordinal(mine)) or nil)
	end
end

-- A contest record changed (mine or received): popups for what's new.
local function news(old, c)
	if SG.demo then
		return
	end
	local now = SG.now()
	local s = Contest.State(c, now)
	if s == "soon" and not old and now - c.u < NEWS then
		ns.UI.Notice("New contest: " .. Contest.Name(c), "gold",
			("%s  ·  %s to %s"):format(Contest.Targets(c), clock(c.start), clock(c.stop)), terms(c) .. ".")
	elseif s == "live" then
		announce(c)
	elseif s == "cancelled" and old and Contest.State(old, now) ~= "cancelled" then
		ns.UI.Notice("Contest cancelled", "red", Contest.Name(c), "The CEO called it off.")
	elseif c.final == 1 and (not old or old.final ~= 1) and now - c.stop < NEWS then
		winnerNews(c)
	elseif c.paid == 1 and old and old.paid ~= 1 and c.winner == SG.myName then
		ns.UI.Notice("Contest prize paid", "gold", ("%dg for winning the %s"):format(c.prize, Contest.Name(c)), "Check your mailbox.")
	end
end

---------------------------------------------------------------------------
-- Records and sync
---------------------------------------------------------------------------

function Contest.Version(id)
	local c = contests()[id]
	return c and c.u or 0
end

function Contest.KillVersion(id)
	return kills()[id] and 1 or 0 -- kill records never change
end

function Contest.Message(id)
	local c = contests()[id]
	if not c then
		return nil
	end
	local raw = encodeWith(c, CFIELDS, CNUM)
	return ("T|%d|%s|%s"):format(SG.VERSION, raw, SG.sign("T", raw))
end

function Contest.KillMessage(id)
	local k = kills()[id]
	if not k then
		return nil
	end
	local raw = encodeWith(k, KFIELDS, KNUM)
	return ("X|%d|%s|%s"):format(SG.VERSION, raw, SG.sign("X", raw))
end

local function share(c)
	local old = contests()[c.id]
	c.u = math.max(SG.now(), (old and old.u or 0) + 1)
	contests()[c.id] = c
	ns.Sync.MarkHeard("contest", c.id, c.u)
	ns.Sync.Enqueue("contest", c.id, true, true)
	news(old, c)
	ns.UI.RefreshSoon()
end

function Contest.Receive(raw, sig)
	local c = decodeWith("T", raw, sig, CFIELDS, CNUM)
	if not c or c.id == "" or c.by == "" or c.u > SG.now() + 600 then
		return
	end
	ns.Sync.MarkHeard("contest", c.id, c.u)
	if SG.guildMaster and not SG.isCEO(c.by) then
		return -- only the guild master runs contests
	end
	local old = contests()[c.id]
	if old and c.u <= old.u then
		return
	end
	contests()[c.id] = c
	news(old, c)
	ns.UI.RefreshSoon()
end

function Contest.ReceiveKill(raw, sig)
	local k = decodeWith("X", raw, sig, KFIELDS, KNUM)
	if not k or k.id == "" or k.contest == "" or k.killer == "" or k.t > SG.now() + 600 or k.pts > 8 then
		return
	end
	ns.Sync.MarkHeard("ckill", k.id, 1)
	if kills()[k.id] then
		return
	end
	kills()[k.id] = k
	ns.UI.RefreshSoon()
end

-- Contests of the last two weeks (and any prize still unpaid), and their kills made after
-- `since` (a returning player's last login; all of them if unknown).
function Contest.RelayList(since)
	local out, now, recent = {}, SG.now(), {}
	for id, c in pairs(contests()) do
		if c.stop > now - RELAY_DAYS * 86400 or (c.final == 1 and c.paid ~= 1 and c.prize > 0 and c.winner ~= "") then
			out[#out + 1] = { "contest", id }
			recent[id] = true
		end
	end
	local from = since and (since - 3600) or 0
	local list = {}
	for _, k in pairs(kills()) do
		if recent[k.contest] and k.t >= from then
			list[#list + 1] = k
		end
	end
	table.sort(list, function(a, b) return a.t < b.t end)
	for _, k in ipairs(list) do
		out[#out + 1] = { "ckill", k.id }
	end
	return out
end

---------------------------------------------------------------------------
-- Scoring my kills
---------------------------------------------------------------------------

-- My killing blow (or my pet's) on an Alliance player in the open world. If a contest is
-- running and they're a target, the kill is recorded and shared. Returns the contest and
-- the kill record, or nil. info: victim, race, class (the game's tokens), level, myLevel.
function Contest.OnKill(info)
	if SG.demo then
		return nil
	end
	local c = Contest.Current()
	local now = SG.now()
	if not c or Contest.State(c, now) ~= "live" then
		return nil
	end
	if (c.race ~= "" and c.race ~= info.race) or (c.class ~= "" and c.class ~= info.class) then
		return nil
	end
	if c.fair == 1 and not SG.honorable(info.myLevel, info.level) then
		return nil
	end
	local k = { contest = c.id, killer = SG.myName, t = now, victim = SG.shortName(info.victim) or "?",
		race = info.race or "", class = info.class or "", pts = SG.killPoints(info.myLevel, info.level) }
	local prefix = now .. "." .. SG.sign("id", SG.myName):sub(1, 6) .. "."
	local seq = 1
	while kills()[prefix .. seq] do
		seq = seq + 1
	end
	k.id = prefix .. seq
	kills()[k.id] = k
	ns.Sync.MarkHeard("ckill", k.id, 1)
	ns.Sync.Enqueue("ckill", k.id, true, true)
	ns.UI.RefreshSoon()
	return c, k
end

-- The popup for a contest kill that isn't a gnome (gnome kills put the standing under
-- their own "Gnome smoked!" popup instead).
function Contest.KillNotice(c, k)
	ns.UI.Notice("Contest kill: " .. Contest.VictimText(k.race, k.class), "green",
		("%s  ·  +%s pts"):format(k.victim, SG.points(k.pts)), Contest.StandingLine(c))
end

---------------------------------------------------------------------------
-- The guild master: start, end, name the winner, pay
---------------------------------------------------------------------------

local function ceoOnly()
	if SG.isCEO(SG.myName) then
		return nil
	elseif not SG.guildMaster then
		return "The guild roster hasn't loaded yet. Try again in a moment."
	end
	return "Only the guild master (CEO) runs contests."
end

-- o: { race, class (tokens, "" for any), fair (true/false), startIn, length (seconds), prize (gold) }
function Contest.Begin(o)
	local err = ceoOnly()
	if err then
		return false, err
	end
	local cur = Contest.Current()
	if cur and open(cur) then
		return false, ("The %s is still on. End it first."):format(Contest.Name(cur))
	end
	local race, class = o.race or "", o.class or ""
	if (race ~= "" and not find(Contest.RACES, race)) or (class ~= "" and not find(Contest.CLASSES, class)) then
		return false, "Pick a race and a class from the lists."
	end
	local startIn, length = math.floor(tonumber(o.startIn) or 0), math.floor(tonumber(o.length) or 0)
	local prize = math.floor(tonumber(o.prize) or 0)
	if startIn < 0 or startIn > 86400 or length < 3600 or length > 7 * 86400 then
		return false, "A contest starts within a day and runs from 1 hour to a week."
	elseif prize < 0 or prize > MAX_PRIZE then
		return false, ("The prize is in gold, 0 to %d."):format(MAX_PRIZE)
	end
	local now = SG.now()
	local id = tostring(now)
	if contests()[id] then
		id = id .. "b"
	end
	local c = { id = id, race = race, class = class, fair = o.fair and 1 or 0, start = now + startIn,
		stop = now + startIn + length, prize = prize, by = SG.myName, winner = "", final = 0, paid = 0, u = 0 }
	share(c)
	return true, ("Contest set: the %s, %s, %s to %s. %s."):format(Contest.Name(c), Contest.Targets(c),
		clock(c.start), clock(c.stop), terms(c))
end

-- End the running contest now, or call off one that hasn't started.
function Contest.End()
	local err = ceoOnly()
	if err then
		return false, err
	end
	local c = Contest.Current()
	local s = c and Contest.State(c)
	if s ~= "live" and s ~= "soon" then
		return false, "No contest is on."
	end
	local n = copy(c)
	n.stop = s == "soon" and n.start or SG.now()
	share(n)
	if s == "soon" then
		return true, ("Called off the %s."):format(Contest.Name(c))
	end
	return true, ("Ended the %s. The winner is named in %d minutes, once late kills have come in."):format(
		Contest.Name(c), math.ceil(GRACE / 60))
end

-- On the CEO's copy, a little after each contest ends: the winner, for everyone.
local function finalize()
	if SG.demo or not SG.isCEO(SG.myName) then
		return
	end
	local now = SG.now()
	local due = {}
	for _, c in pairs(contests()) do
		if c.final ~= 1 and c.stop > c.start and now >= c.stop + GRACE and byCEO(c.by) then
			due[#due + 1] = c
		end
	end
	for _, c in ipairs(due) do
		local list = Contest.Board(c)
		local n = copy(c)
		n.winner = list[1] and list[1].name or ""
		n.final = 1
		share(n)
	end
end

-- The earliest contest won and not paid yet.
function Contest.Unpaid()
	local best, now = nil, SG.now()
	for _, c in pairs(contests()) do
		if c.final == 1 and c.winner ~= "" and c.prize > 0 and c.paid ~= 1 and byCEO(c.by)
			and now - c.stop < PRIZE_DAYS * 86400 and (not best or c.stop < best.stop) then
			best = c
		end
	end
	return best
end

function Contest.MarkPaid(id)
	local err = ceoOnly()
	if err then
		return false, err
	end
	local c = id and contests()[id] or Contest.Unpaid()
	if not c or c.final ~= 1 or c.winner == "" or c.prize <= 0 then
		return false, "No contest prize is waiting to be paid."
	elseif c.paid == 1 then
		return false, "That prize is already marked paid."
	end
	local n = copy(c)
	n.paid = 1
	share(n)
	return true, ("Marked the %dg %s prize paid to %s."):format(c.prize, Contest.Name(c), SG.shortName(c.winner))
end

-- Every 30 seconds (Core's ticker): start popups, the CEO's winner and his prize to-do.
local reminded = {}
function Contest.Tick()
	if not SG.db or SG.demo then
		return
	end
	local c = Contest.Current()
	if c and Contest.State(c) == "live" then
		announce(c)
	end
	finalize()
	ns.Quota.Tick() -- the weekly quota (defined further down)
	ns.Hunt.Tick()  -- hunt calls and results
	if SG.isCEO(SG.myName) then
		local u = Contest.Unpaid()
		if u and not reminded[u.id] then
			reminded[u.id] = true
			SG.print(("Contest prize to pay: %dg to %s (%s). Mail it, then type /gnomes contest paid."):format(
				u.prize, SG.shortName(u.winner), Contest.Name(u)))
		end
	end
end

-- At login: drop old kill records (their contest's result stays).
function Contest.Init()
	local now = SG.now()
	local list = contests()
	for id, k in pairs(kills()) do
		local c = list[k.contest]
		local ended = c and c.stop or k.t
		if now - ended > KEEP_DAYS * 86400 then
			kills()[id] = nil
		end
	end
end

-- /gnomes test contest: the contest kill popup, made up. Nothing is recorded or sent.
function Contest.Test()
	local c = Contest.Current() or { id = "test", race = "NightElf", class = "DRUID", fair = 1, start = SG.now(),
		stop = SG.now() + 10800, prize = 100, by = "", winner = "", final = 0, paid = 0, u = 0 }
	ns.UI.Notice("Contest kill: Night Elf Druid", "green", "Thalindra Moonwhisper  ·  +1.25 pts",
		Contest.Name(c) .. ": test popup, nothing was recorded.")
end

---------------------------------------------------------------------------
-- Staff survey: R&D asks the staff what to build next. The question comes with the
-- release (nothing for the guild master to set up); everyone votes in the window, one
-- ballot per account (alts share the saved data, so they share the ballot), ticking as
-- many options as they like, and can change it until the survey closes. Lives here
-- rather than in a new file: a new file only loads after a full restart.
--   Y|version|survey|voter|choice|u|signature   one account's ballot (the latest u counts)
-- choice: one option as its number (1-4, as 0.27.0 sends it), several as MULTI + one bit
-- per option. 0.27.0 only knows 1-4, so it skips those until it's updated.
-- An option that got built is retired (gone = true) rather than removed, so every
-- ballot keeps its numbers: it's no longer shown, ticked or counted, and a ballot that
-- only ticked it counts as no ballot, so that account is asked again.
---------------------------------------------------------------------------

local Survey = {}
ns.Survey = Survey

local SHOW_AFTER = 7 * 86400 -- results stay reachable this long after it closes

-- The survey in this release. closes: 23 Dec 2026 00:00 UTC (the last day is 22 Dec).
Survey.CURRENT = {
	id = "rd1",
	seen = "rd1:2", -- the popup's once-per-account mark; new when an option is retired, to ask again
	question = "What should the lab build next?",
	closes = 1797984000,
	options = {
		{ "More contests", "Class, zone and level hunts, a wall of past winners" },
		{ "Arena night", "Last one standing in Gurubashi, sign-ups, winners list" },
		{ "Company quota", "A weekly goal the whole guild fills: 16 / 25 gnomes", gone = true }, -- built in 0.27.1
		{ "Rival companies", "See which other guilds run the addon" },
	},
}

-- The options still on the ballot: { i, option } in order.
function Survey.Options()
	local out = {}
	for i, o in ipairs(Survey.CURRENT.options) do
		if not o.gone then
			out[#out + 1] = { i, o }
		end
	end
	return out
end

local YFIELDS = { "survey", "voter", "choice", "u" }
local YNUM = { choice = true, u = true }
local MULTI = 100

-- The options a ballot ticks, as { [i] = true }, or nil if it isn't a valid ballot.
local function picksOf(choice)
	local n = #Survey.CURRENT.options
	choice = tonumber(choice)
	if not choice or choice ~= math.floor(choice) then
		return nil
	end
	if choice >= 1 and choice <= n then
		return { [choice] = true }
	end
	local mask = choice - MULTI
	if mask < 1 or mask >= 2 ^ n then
		return nil
	end
	local set, bit = {}, 1
	for i = 1, n do
		if math.floor(mask / bit) % 2 == 1 then
			set[i] = true
		end
		bit = bit * 2
	end
	return set
end
Survey.PicksOf = picksOf

-- The ticks that still count (retired options dropped), or nil if none do.
local function livePicks(choice)
	local set = picksOf(choice)
	if not set then
		return nil
	end
	local live
	for i in pairs(set) do
		local o = Survey.CURRENT.options[i]
		if o and not o.gone then
			live = live or {}
			live[i] = true
		end
	end
	return live
end

-- Ticked options as one number: a single option as itself, so 0.27.0 still counts it.
local function choiceOf(set)
	local mask, count, only, bit = 0, 0, nil, 1
	for i = 1, #Survey.CURRENT.options do
		if set[i] and not Survey.CURRENT.options[i].gone then
			mask, count, only = mask + bit, count + 1, i
		end
		bit = bit * 2
	end
	if count == 0 then
		return nil
	end
	return count == 1 and only or MULTI + mask
end

-- "More contests", "More contests and Arena night", "A, B and C".
local function namesOf(set)
	local out = {}
	for i, o in ipairs(Survey.CURRENT.options) do
		if set[i] and not o.gone then
			out[#out + 1] = o[1]
		end
	end
	if #out < 2 then
		return out[1] or ""
	end
	return table.concat(out, ", ", 1, #out - 1) .. " and " .. out[#out]
end
Survey.NamesOf = namesOf

local function votes()
	local id = Survey.CURRENT.id
	SG.db.votes = SG.db.votes or {}
	SG.db.votes[id] = SG.db.votes[id] or {}
	return SG.db.votes[id]
end

-- "open" (voting), "closed" (results only, for a week) or nil (nothing to show).
function Survey.State(now)
	local s = Survey.CURRENT
	if not s then
		return nil
	end
	now = now or SG.now()
	if now < s.closes then
		return "open"
	elseif now < s.closes + SHOW_AFTER then
		return "closed"
	end
	return nil
end

-- The last day to vote, "22 Dec".
function Survey.LastDay()
	return (date("!%d %b", Survey.CURRENT.closes - 1):gsub("^0", ""))
end

-- Who this account votes as: the character that voted first, if it's in the same guild,
-- else the one playing. Alts change the account's vote instead of adding one.
function Survey.Voter()
	local id = Survey.CURRENT.id
	local by = SG.db.voters and SG.db.voters[id]
	if by and by ~= SG.myName then
		local chars, mine = SG.db.chars or {}, SG.db.chars and SG.db.chars[SG.myName]
		local theirs = chars[by]
		if theirs and mine and theirs.g ~= mine.g then
			return SG.myName -- that character is in another guild
		end
		return by
	end
	return SG.myName
end

-- This account's ballot as sent (see choice above), or nil if it hasn't voted (or only
-- ticked a retired option).
function Survey.MyChoice()
	local v = votes()[Survey.Voter()]
	return v and livePicks(v.choice) and v.choice or nil
end

-- The options this account ticked that still count, { [i] = true }, or nil.
function Survey.MyPicks()
	local v = votes()[Survey.Voter()]
	return v and livePicks(v.choice) or nil
end

-- Ticks per option, the number of ballots, and the leading option (nil on a tie or none).
-- Retired options stay at 0 and a ballot with nothing else on it isn't counted.
function Survey.Results()
	local n = #Survey.CURRENT.options
	local counts, total = {}, 0
	for i = 1, n do
		counts[i] = 0
	end
	for _, v in pairs(votes()) do
		local set = livePicks(v.choice)
		if set then
			for i in pairs(set) do
				counts[i] = counts[i] + 1
			end
			total = total + 1
		end
	end
	local lead, best, tie = nil, 0, false
	for i = 1, n do
		if counts[i] > best then
			lead, best, tie = i, counts[i], false
		elseif counts[i] == best and best > 0 then
			tie = true
		end
	end
	return counts, total, (not tie) and lead or nil
end

function Survey.Version(key)
	local v = votes()[key]
	return v and v.u or 0
end

function Survey.Message(key)
	local v = votes()[key]
	if not v then
		return nil
	end
	local raw = encodeWith({ survey = Survey.CURRENT.id, voter = key, choice = v.choice, u = v.u }, YFIELDS, YNUM)
	return ("Y|%d|%s|%s"):format(SG.VERSION, raw, SG.sign("Y", raw))
end

-- Cast or change this account's ballot: the ticked options { [i] = true }, or one number.
function Survey.Vote(picks)
	if Survey.State() ~= "open" then
		return false, "The staff survey has closed."
	end
	if type(picks) ~= "table" then
		local i = math.floor(tonumber(picks) or 0)
		picks = Survey.CURRENT.options[i] and { [i] = true } or {}
	end
	local choice = choiceOf(picks)
	if not choice then
		return false, "Tick at least one option first."
	end
	if SG.demo then
		return true, "Demo mode: nothing was sent."
	end
	local voter = Survey.Voter()
	local old = votes()[voter]
	if old and old.choice == choice then
		return true, "That's already your vote."
	end
	local v = { choice = choice, u = math.max(SG.now(), (old and old.u or 0) + 1) }
	votes()[voter] = v
	SG.db.voters = SG.db.voters or {}
	SG.db.voters[Survey.CURRENT.id] = voter
	ns.Sync.MarkHeard("vote", voter, v.u)
	ns.Sync.Enqueue("vote", voter, true, true)
	ns.UI.RefreshSurvey()
	return true, ("Vote filed: %s."):format(namesOf(picks))
end

function Survey.Receive(raw, sig)
	local r = decodeWith("Y", raw, sig, YFIELDS, YNUM)
	local s = Survey.CURRENT
	if not r or not s or r.survey ~= s.id or r.voter == "" or not picksOf(r.choice) then
		return
	end
	if r.u > SG.now() + 600 or r.u > s.closes + 600 then
		return -- a vote from the future, or cast after the survey closed
	end
	ns.Sync.MarkHeard("vote", r.voter, r.u)
	local old = votes()[r.voter]
	if old and r.u <= old.u then
		return
	end
	votes()[r.voter] = { choice = r.choice, u = r.u }
	ns.UI.RefreshSurvey()
end

-- Every vote, while the survey or its results are up.
function Survey.RelayList()
	local out = {}
	if Survey.State() then
		for voter in pairs(votes()) do
			out[#out + 1] = { "vote", voter }
		end
	end
	return out
end

---------------------------------------------------------------------------
-- Company quota: one weekly goal for the whole company, set by the CEO with a bonus.
-- Every gnome anyone harvests counts (the CEO's too); when the company reaches it,
-- everyone gets a toast, and the bonus is shared evenly by everyone who chipped in
-- (a gnome or an assist that week; not the CEO, who pays it from his memo's pay list).
-- It repeats every week until the CEO changes it or turns it off: his copy carries it
-- into each new week.
--   O|version|week|target|bonus|by|paid|u|signature   one week's quota (bonus in gold)
---------------------------------------------------------------------------

do
local Quota = {}
ns.Quota = Quota

local OFIELDS = { "week", "target", "bonus", "by", "paid", "u" }
local ONUM = { week = true, target = true, bonus = true, paid = true, u = true }
local MAX_TARGET, MAX_BONUS = 1000, 10000
local KEEP_WEEKS = 6

local function quotas()
	SG.db.quotas = SG.db.quotas or {}
	return SG.db.quotas
end

-- Who chipped in each week, as this copy saw it (assists aren't kept past their week).
local function seenWho(week)
	SG.db.quotaWho = SG.db.quotaWho or {}
	SG.db.quotaWho[week] = SG.db.quotaWho[week] or {}
	return SG.db.quotaWho[week]
end

function Quota.Get(week)
	local q = quotas()[week]
	if q and byCEO(q.by) then
		return q
	end
	return nil
end

-- This week's quota, if one is set (target 0 means the CEO turned it off).
function Quota.Current()
	local q = Quota.Get(SG.weekId())
	return q and q.target > 0 and q or nil
end

local function sortedNames(set)
	local list = {}
	for name in pairs(set) do
		list[#list + 1] = name
	end
	table.sort(list)
	return list
end

-- This week: the company's gnomes and who chipped in (names, the CEO left out).
function Quota.Progress()
	local cur = SG.weekId()
	local count, who = 0, seenWho(cur)
	for name, p in pairs(SG.db.players) do
		local n, a = SG.weekCounts(p, cur)
		count = count + n
		if (n > 0 or a > 0) and not SG.isCEO(name) then
			who[name] = true
		end
	end
	return count, sortedNames(who)
end

-- Last week: its quota (or nil), the company's gnomes and who chipped in.
function Quota.LastWeek()
	local cur = SG.weekId()
	local lw = cur - 7
	local count, who = 0, {}
	for name in pairs(seenWho(lw)) do
		who[name] = true
	end
	for name, p in pairs(SG.db.players) do
		local n = SG.lastWeekCount(p, cur)
		count = count + n
		local a = p.weekId == lw and (p.wa or 0) or 0
		if (n > 0 or a > 0) and not SG.isCEO(name) then
			who[name] = true
		end
	end
	return Quota.Get(lw), count, sortedNames(who)
end

-- A share of the bonus, in copper (whole silver).
function Quota.Share(q, n)
	if not q or q.bonus <= 0 or n <= 0 then
		return 0
	end
	return math.floor(q.bonus * 10000 / n / 100) * 100
end

function Quota.Version(key)
	local q = quotas()[tonumber(key)]
	return q and q.u or 0
end

function Quota.Message(key)
	local q = quotas()[tonumber(key)]
	if not q then
		return nil
	end
	local raw = encodeWith(q, OFIELDS, ONUM)
	return ("O|%d|%s|%s"):format(SG.VERSION, raw, SG.sign("O", raw))
end

local function share(q)
	local old = quotas()[q.week]
	q.u = math.max(SG.now(), (old and old.u or 0) + 1)
	quotas()[q.week] = q
	ns.Sync.MarkHeard("quota", tostring(q.week), q.u)
	ns.Sync.Enqueue("quota", tostring(q.week), true, true)
	ns.UI.RefreshSoon()
end

function Quota.Receive(raw, sig)
	local q = decodeWith("O", raw, sig, OFIELDS, ONUM)
	if not q or q.by == "" or q.u > SG.now() + 600 or q.target > MAX_TARGET or q.bonus > MAX_BONUS then
		return
	end
	ns.Sync.MarkHeard("quota", tostring(q.week), q.u)
	if SG.guildMaster and not SG.isCEO(q.by) then
		return -- only the guild master sets the quota
	end
	local old = quotas()[q.week]
	if old and q.u <= old.u then
		return
	end
	quotas()[q.week] = q
	ns.UI.RefreshSoon()
end

-- The last few weeks' quotas.
function Quota.RelayList()
	local out, cur = {}, SG.weekId()
	for week in pairs(quotas()) do
		if week >= cur - 21 then
			out[#out + 1] = { "quota", tostring(week) }
		end
	end
	return out
end

local function ceoOnlyQ()
	if SG.isCEO(SG.myName) then
		return nil
	elseif not SG.guildMaster then
		return "The guild roster hasn't loaded yet. Try again in a moment."
	end
	return "Only the guild master (CEO) sets the company quota."
end

-- Set this week's quota (and every week after it until changed): target gnomes, bonus gold.
function Quota.Set(target, bonus)
	local err = ceoOnlyQ()
	if err then
		return false, err
	end
	target, bonus = math.floor(tonumber(target) or 0), math.floor(tonumber(bonus) or 0)
	if target < 1 or target > MAX_TARGET then
		return false, ("The quota is a number of gnomes, 1 to %d: /gnomes quota 50 50 (50 gnomes, 50g bonus)."):format(MAX_TARGET)
	elseif bonus < 0 or bonus > MAX_BONUS then
		return false, ("The bonus is in gold, 0 to %d."):format(MAX_BONUS)
	end
	local cur = SG.weekId()
	local old = quotas()[cur]
	share({ week = cur, target = target, bonus = bonus, by = SG.myName, paid = old and old.paid or 0 })
	return true, ("Company quota set: %d gnomes this week%s. It repeats every week until you change it (/gnomes quota off stops it)."):format(
		target, bonus > 0 and (", bonus %dg shared by everyone who chips in"):format(bonus) or ", no bonus")
end

function Quota.Off()
	local err = ceoOnlyQ()
	if err then
		return false, err
	end
	if not Quota.Current() then
		return false, "There's no company quota this week."
	end
	local cur = SG.weekId()
	share({ week = cur, target = 0, bonus = 0, by = SG.myName, paid = 0 })
	return true, "Company quota off, from this week on."
end

-- Last week's bonus, mailed: mark it paid.
function Quota.MarkPaid()
	local err = ceoOnlyQ()
	if err then
		return false, err
	end
	local q, count, who = Quota.LastWeek()
	if not q or q.target <= 0 or count < q.target or q.bonus <= 0 or #who == 0 then
		return false, "No quota bonus is waiting to be paid."
	elseif q.paid == 1 then
		return false, "Last week's quota bonus is already marked paid."
	end
	local n = copy(q)
	n.paid = 1
	share(n)
	return true, ("Marked last week's quota bonus paid (%s each to %d staff)."):format(SG.money(Quota.Share(q, #who)), #who)
end

-- "Company quota: 44 / 50 gnomes this week ..." for /gnomes quota.
function Quota.StatusLines(last)
	local lines = {}
	if last then
		local q, count, who = Quota.LastWeek()
		if not q or q.target <= 0 then
			return { "There was no company quota last week." }
		end
		lines[1] = ("Last week's quota: %d of %d gnomes, %s."):format(count, q.target, count >= q.target and "met" or "missed")
		if count >= q.target and q.bonus > 0 then
			lines[2] = ("Bonus %dg: %s each to %d staff%s."):format(q.bonus, SG.money(Quota.Share(q, #who)), #who,
				q.paid == 1 and ", paid" or "")
		end
		lines[#lines + 1] = #who > 0 and ("Chipped in: " .. table.concat(who, ", ")) or "Nobody chipped in."
		return lines
	end
	local q = Quota.Current()
	if not q then
		return { "No company quota this week." .. (SG.isCEO(SG.myName) and " /gnomes quota 50 50 sets one (50 gnomes, 50g bonus)." or "") }
	end
	local count, who = Quota.Progress()
	lines[1] = ("Company quota: %d / %d gnomes this week%s."):format(count, q.target,
		count >= q.target and ", met" or (", %d to go"):format(q.target - count))
	local hunts, from = 0, 0
	local weekStart = SG.now() + SG.secondsUntilReset() - 7 * 86400
	for _, r in ipairs(ns.Hunt.Led(weekStart, SG.now() + 1)) do
		hunts, from = hunts + r.hunts, from + r.gnomes
	end
	if hunts > 0 then
		lines[#lines + 1] = ("Hunts this week: %d, bringing in %d gnome%s."):format(hunts, from, from == 1 and "" or "s")
	end
	if q.bonus > 0 then
		lines[#lines + 1] = ("Bonus %dg, shared by everyone who chips in (a gnome or an assist)."):format(q.bonus)
	end
	lines[#lines + 1] = #who > 0 and ("Chipped in so far: " .. table.concat(who, ", ")) or "Nobody has chipped in yet."
	return lines
end

local metShown
local function checkMet()
	local q = Quota.Current()
	if not q or SG.demo then
		return
	end
	local s = SG.db.settings
	if s.quotaMet == q.week or metShown == q.week then
		return
	end
	local count, who = Quota.Progress()
	if count < q.target or InCombatLockdown() then
		return -- in combat it waits for the next check
	end
	s.quotaMet, metShown = q.week, q.week
	local line = q.bonus > 0 and ("Bonus %dg, shared by the %d who chipped in."):format(q.bonus, #who)
		or "The whole company hit it. Well harvested."
	ns.UI.ShowBanner(("QUOTA MET  ·  %d / %d gnomes"):format(count, q.target), line, function()
		ns.UI.ShowView("week", true)
	end, "gold", "OPEN")
end
Quota.CheckMet = checkMet

-- Every 30 seconds: the CEO's copy carries the quota into a new week; everyone notes who
-- chipped in and gets the toast once the company reaches it.
function Quota.Tick()
	if not SG.db or SG.demo then
		return
	end
	local cur = SG.weekId()
	if SG.isCEO(SG.myName) and not quotas()[cur] then
		local latest
		for week, q in pairs(quotas()) do
			if week < cur and byCEO(q.by) and (not latest or week > latest.week) then
				latest = q
			end
		end
		if latest and latest.target > 0 then
			share({ week = cur, target = latest.target, bonus = latest.bonus, by = SG.myName, paid = 0 })
		end
	end
	Quota.Progress() -- notes who chipped in
	for week in pairs(SG.db.quotaWho or {}) do
		if week < cur - 7 * KEEP_WEEKS then
			SG.db.quotaWho[week] = nil
		end
	end
	checkMet()
end
end

---------------------------------------------------------------------------
-- Hunts: an officer (or the CEO) calls a hunting party: where (their zone, or one of the
-- company's top hunting grounds), when (now or up to two hours ahead) and for how long
-- (one or two hours). One at a time, planned or running. Everyone with the addon gets a
-- callout and a toast with JOIN, which whispers the leader for an invite (not in a dungeon
-- or battleground, never in combat), and again when a planned hunt starts. The hunt
-- counts the company's gnomes harvested in that zone while it runs; at the end the
-- hunters get the result, and the CEO's memo lists the hunts each officer led.
--   U|version|id|by|zone|start|stop|u|signature   a hunt (ended early: stop = when;
--                                                  called off before it started: stop = start)
---------------------------------------------------------------------------

do
local Hunt = {}
ns.Hunt = Hunt

local UFIELDS = { "id", "by", "zone", "start", "stop", "u" }
local UNUM = { start = true, stop = true, u = true }
local SETTLE = 120      -- the result waits this long for late kill records
local KEEP_DAYS = 9
local SOON = 60         -- a hunt starting within a minute is called as starting now

-- The form's choices: when it starts, how long it runs.
Hunt.STARTS = { { 0, "Now" }, { 1800, "In 30 min" }, { 3600, "In 1 hour" }, { 7200, "In 2 hours" } }
Hunt.LENGTHS = { { 3600, "1 hour" }, { 7200, "2 hours" } }
local MAX_AHEAD, MAX_LENGTH = 7200, 7200

local function hunts()
	SG.db.hunts = SG.db.hunts or {}
	return SG.db.hunts
end

local function leads(name)
	return SG.demo or not SG.guildMaster or SG.isCEO(name) or SG.IsOfficer(name) == true
end

local function live(h, now)
	now = now or SG.now()
	return h.start <= now and now < h.stop
end

-- Planned or running (not over, not called off).
local function on(h, now)
	now = now or SG.now()
	return h.stop > h.start and now < h.stop
end

local function calledOff(h)
	return h.stop <= h.start
end

local function seen()
	local s = SG.db.settings
	s.huntsSeen = s.huntsSeen or {}
	return s.huntsSeen
end

local function started()
	local s = SG.db.settings
	s.huntsStarted = s.huntsStarted or {}
	return s.huntsStarted
end

-- The company's gnomes in the hunt's zone while it ran: count, hunters, and mine.
function Hunt.Tally(h)
	local n, who, mine = 0, {}, 0
	for _, k in pairs(SG.db.kills or {}) do
		if k.zone == h.zone and k.t >= h.start and k.t < h.stop then
			n = n + 1
			who[k.killer] = true
			if k.killer == SG.myName then
				mine = mine + 1
			end
		end
	end
	local staff = 0
	for _ in pairs(who) do
		staff = staff + 1
	end
	return n, staff, mine
end

-- Hunts running now, earliest first.
function Hunt.Live()
	local out, now = {}, SG.now()
	for _, h in pairs(hunts()) do
		if live(h, now) and leads(h.by) then
			out[#out + 1] = h
		end
	end
	table.sort(out, function(a, b) return a.start < b.start end)
	return out
end

-- The hunt that's on (running, or planned and coming up), or nil. One at a time.
function Hunt.Current()
	local best, now = nil, SG.now()
	for _, h in pairs(hunts()) do
		if on(h, now) and leads(h.by) and (not best or h.start < best.start) then
			best = h
		end
	end
	return best
end

function Hunt.IsLive(h)
	return h ~= nil and live(h)
end

-- Where a hunt can be called: here first (unless in a dungeon), then the company's top
-- hunting grounds (the Zones view's order). { zone, label } pairs.
function Hunt.Zones()
	local out, have = {}, {}
	local okI, inside = pcall(IsInInstance)
	local okZ, here = pcall(GetZoneText)
	here = okZ and SG.str(here) or nil
	if here and here ~= "" and not (okI and inside) then
		out[1] = { here, here .. "  (you're here)" }
		have[here] = true
	end
	for _, row in ipairs(ns.Ledger.Zones()) do
		if #out >= 6 then
			break
		end
		if not have[row.zone] then
			out[#out + 1] = { row.zone, ("%s  (%d gnome%s)"):format(row.zone, row.n, row.n == 1 and "" or "s") }
			have[row.zone] = true
		end
	end
	return out
end

-- Hunts started between two times, by leader: { name, hunts, gnomes }, most hunts first.
function Hunt.Led(from, to)
	local by = {}
	for _, h in pairs(hunts()) do
		if h.start >= from and h.start < to and leads(h.by) and not calledOff(h) then
			local r = by[h.by] or { name = h.by, hunts = 0, gnomes = 0 }
			r.hunts = r.hunts + 1
			r.gnomes = r.gnomes + (Hunt.Tally(h))
			by[h.by] = r
		end
	end
	local list = {}
	for _, r in pairs(by) do
		list[#list + 1] = r
	end
	table.sort(list, function(a, b)
		if a.hunts ~= b.hunts then
			return a.hunts > b.hunts
		end
		return a.name < b.name
	end)
	return list
end

-- Not now: in a dungeon or battleground. (Combat waits and tries again.)
local function away()
	local okI, inside = pcall(IsInInstance)
	return okI and inside
end

-- The call, once per hunt per account: the callout and the toast with JOIN. A planned hunt
-- says when; one that's starting says it's on.
local function call(h, tries)
	if SG.demo or seen()[h.id] or h.by == SG.myName or not on(h) or away() then
		return
	end
	if InCombatLockdown() then
		if (tries or 0) < 20 then
			C_Timer.After(15, function()
				call(h, (tries or 0) + 1)
			end)
		end
		return
	end
	local now = SG.now()
	seen()[h.id] = true
	local leader = SG.shortName(h.by)
	local function join()
		Hunt.Join(h)
	end
	if h.start > now + SOON then
		ns.UI.Notice(leader .. " called a hunt", "gold", ("%s  ·  %s to %s"):format(h.zone, clock(h.start), clock(h.stop)),
			"JOIN asks for an invite (top of the screen, or the Report page).")
		ns.UI.ShowBanner(("HUNT PLANNED  ·  %s at %s"):format(h.zone, clock(h.start)), leader .. " called a hunt.", join, nil, "JOIN")
	else
		started()[h.id] = true
		ns.UI.Notice(leader .. " initiated a hunt", "gold", ("%s  ·  until %s"):format(h.zone, clock(h.stop)),
			"JOIN asks for an invite (top of the screen, or the Report page).")
		ns.UI.ShowBanner("HUNTING PARTY  ·  " .. h.zone, leader .. " is leading a hunt.", join, nil, "JOIN")
	end
end

-- Ask the leader for an invite: a whisper, sent on the player's click.
function Hunt.Join(h)
	local leader = SG.shortName(h.by)
	local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage -- as Hall.lua
	local ok = send ~= nil and pcall(send, "Reporting for the hunt. Invite please!", "WHISPER", nil, h.by)
	SG.print(ok and ("Whispered %s for an invite."):format(leader) or ("Whisper %s for an invite."):format(leader))
end

function Hunt.Version(id)
	local h = hunts()[id]
	return h and h.u or 0
end

function Hunt.Message(id)
	local h = hunts()[id]
	if not h then
		return nil
	end
	local raw = encodeWith(h, UFIELDS, UNUM)
	return ("U|%d|%s|%s"):format(SG.VERSION, raw, SG.sign("U", raw))
end

local function share(h)
	local old = hunts()[h.id]
	h.u = math.max(SG.now(), (old and old.u or 0) + 1)
	hunts()[h.id] = h
	ns.Sync.MarkHeard("hunt", h.id, h.u)
	ns.Sync.Enqueue("hunt", h.id, true, true)
	ns.UI.RefreshSoon()
end

function Hunt.Receive(raw, sig)
	local h = decodeWith("U", raw, sig, UFIELDS, UNUM)
	if not h or h.id == "" or h.by == "" or h.zone == "" or h.u > SG.now() + 600 or h.stop < h.start
		or h.stop - h.start > MAX_LENGTH or h.start > h.u + MAX_AHEAD + 600 then
		return
	end
	ns.Sync.MarkHeard("hunt", h.id, h.u)
	if not leads(h.by) then
		return -- only officers and the CEO call hunts
	end
	local old = hunts()[h.id]
	if old and h.u <= old.u then
		return
	end
	hunts()[h.id] = h
	if calledOff(h) and old and not calledOff(old) and seen()[h.id] and h.by ~= SG.myName then
		ns.UI.ShowBanner("HUNT CALLED OFF  ·  " .. h.zone, SG.shortName(h.by) .. " called it off.")
	else
		call(h)
	end
	ns.UI.RefreshSoon()
end

function Hunt.RelayList()
	local out, now = {}, SG.now()
	for id, h in pairs(hunts()) do
		if h.stop > now - KEEP_DAYS * 86400 then
			out[#out + 1] = { "hunt", id }
		end
	end
	return out
end

-- Call a hunt. o: { zone (nil: where I am), startIn (seconds, 0 = now), length (seconds) }.
function Hunt.Start(o)
	o = o or {}
	if not (SG.isCEO(SG.myName) or SG.IsOfficer(SG.myName) == true) then
		return false, "Officers and the CEO call hunts. Ask one to lead one."
	end
	local zone = o.zone
	if not zone or zone == "" then
		if away() then
			return false, "Call a hunt here from the open world, or pick one of the hunting grounds."
		end
		local okZ, here = pcall(GetZoneText)
		zone = okZ and SG.str(here) or nil
		if not zone or zone == "" then
			return false, "Couldn't tell which zone you're in. Try again in a moment."
		end
	end
	zone = zone:gsub("|", "")
	local startIn = math.max(0, math.min(MAX_AHEAD, math.floor(tonumber(o.startIn) or 0)))
	local length = math.max(1800, math.min(MAX_LENGTH, math.floor(tonumber(o.length) or 3600)))
	local now = SG.now()
	for _, h in pairs(hunts()) do
		if on(h, now) and leads(h.by) then -- one at a time, for the whole company
			local when = live(h, now) and ("on until " .. clock(h.stop)) or ("planned for " .. clock(h.start))
			if h.by == SG.myName then
				return false, ("Your hunt in %s is %s. /gnomes hunt end ends it."):format(h.zone, when)
			end
			return false, ("%s's hunt in %s is %s: join that one."):format(SG.shortName(h.by), h.zone, when)
		end
	end
	local id = now .. "." .. SG.sign("id", SG.myName):sub(1, 6)
	local h = { id = id, by = SG.myName, zone = zone, start = now + startIn, stop = now + startIn + length }
	seen()[id] = true
	share(h)
	-- The leader sees it too: the callout and a toast that opens the Report page.
	local function open()
		ns.UI.ShowView("week", true)
	end
	if startIn > SOON then
		ns.UI.Notice("You called a hunt", "gold", ("%s  ·  %s to %s"):format(h.zone, clock(h.start), clock(h.stop)),
			"Everyone with the addon got the call. Invites come to you by whisper.")
		ns.UI.ShowBanner(("HUNT PLANNED  ·  %s at %s"):format(h.zone, clock(h.start)), "Everyone got the call. Invites come by whisper.",
			open, nil, "OPEN")
	else
		started()[id] = true
		ns.UI.Notice("You initiated a hunt", "gold", ("%s  ·  until %s"):format(h.zone, clock(h.stop)),
			"Everyone with the addon got the call. Invites come to you by whisper.")
		ns.UI.ShowBanner("HUNT CALLED  ·  " .. h.zone, "Everyone got the call. Invites come by whisper.", open, nil, "OPEN")
	end
	ns.UI.RefreshSoon()
	if startIn > SOON then
		return true, ("Hunt planned in %s, %s to %s. Everyone with the addon got the call."):format(h.zone, clock(h.start), clock(h.stop))
	end
	return true, ("Hunt called in %s until %s. Everyone with the addon got the call; invites come to you by whisper."):format(
		h.zone, clock(h.stop))
end

-- End my hunt early, or call it off before it starts.
function Hunt.End()
	local now = SG.now()
	for _, h in pairs(hunts()) do
		if h.by == SG.myName and on(h, now) then
			local n = copy(h)
			if live(h, now) then
				n.stop = now
				share(n)
				return true, ("Hunt in %s ended."):format(h.zone)
			end
			n.stop = n.start
			share(n)
			return true, ("Called off your hunt in %s."):format(h.zone)
		end
	end
	return false, "You aren't leading a hunt."
end

-- "Hunt on: Hillsbrad Foothills, led by Lih Zaddi, 3 gnomes so far, until 21:40."
function Hunt.StatusLines()
	local h = Hunt.Current()
	if not h then
		return { "No hunt on right now." .. ((SG.isCEO(SG.myName) or SG.IsOfficer(SG.myName) == true)
			and " CALL A HUNT on the Report page calls one." or " Officers call them.") }
	end
	if not live(h) then
		return { ("Hunt planned: %s, %s to %s, led by %s."):format(h.zone, clock(h.start), clock(h.stop), SG.shortName(h.by)) }
	end
	local n = Hunt.Tally(h)
	return { ("Hunt on: %s, led by %s, %d gnome%s so far, until %s."):format(h.zone, SG.shortName(h.by), n,
		n == 1 and "" or "s", clock(h.stop)) }
end

-- Every 30 seconds: calls that arrived while busy, a planned hunt starting (a toast for
-- whoever got its call, and its leader), and the result for the hunters once a hunt has
-- ended and its late kills are in.
function Hunt.Tick()
	if not SG.db or SG.demo then
		return
	end
	local now, s = SG.now(), SG.db.settings
	s.huntsDone = s.huntsDone or {}
	for id, h in pairs(hunts()) do
		if on(h, now) and leads(h.by) then
			if not seen()[id] then
				call(h) -- arrived while in a dungeon or before the roster was in
			elseif live(h, now) and not started()[id] and not InCombatLockdown() then
				started()[id] = true
				if h.by == SG.myName then
					ns.UI.ShowBanner("HUNT STARTING  ·  " .. h.zone, "Your hunt starts now. Invites come by whisper.", function()
						ns.UI.ShowView("week", true)
					end, nil, "OPEN")
				elseif not away() then
					ns.UI.ShowBanner("HUNTING PARTY  ·  " .. h.zone, SG.shortName(h.by) .. "'s hunt is starting.", function()
						Hunt.Join(h)
					end, nil, "JOIN")
				end
			end
		elseif not s.huntsDone[id] and not calledOff(h) and now >= h.stop + SETTLE and now - h.stop < 86400
			and leads(h.by) and not InCombatLockdown() then
			s.huntsDone[id] = true
			local n, staff, mine = Hunt.Tally(h)
			if h.by == SG.myName or mine > 0 then
				local mins = math.max(1, math.floor((h.stop - h.start) / 60 + 0.5))
				local q = ns.Quota.Current()
				local after = "All count for the company."
				if q then
					local count = ns.Quota.Progress()
					after = ("Quota: %d / %d."):format(count, q.target)
				end
				local line = n > 0 and ("%d gnome%s in %d minutes by %d staff. %s"):format(n, n == 1 and "" or "s", mins, staff, after)
					or "No gnomes this time. The lab thanks you for trying."
				ns.UI.ShowBanner("HUNT OVER  ·  " .. h.zone, line)
			end
		end
		if h.stop < now - KEEP_DAYS * 86400 then
			hunts()[id] = nil
			seen()[id], started()[id], s.huntsDone[id] = nil, nil, nil
		end
	end
end
end
