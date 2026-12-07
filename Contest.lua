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

-- The choices on the CEO's form. Races: the game's own race tokens.
Contest.RACES = {
	{ "Gnome", "Gnome", "Gnomes" }, { "Human", "Human", "Humans" },
	{ "Dwarf", "Dwarf", "Dwarves" }, { "NightElf", "Night Elf", "Night Elves" },
}
Contest.CLASSES = {
	{ "WARRIOR", "Warrior" }, { "PALADIN", "Paladin" }, { "HUNTER", "Hunter" }, { "ROGUE", "Rogue" },
	{ "PRIEST", "Priest" }, { "MAGE", "Mage" }, { "WARLOCK", "Warlock" }, { "DRUID", "Druid" },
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

-- The PvP tab shows its Contest view while there's one to show, and always to the CEO
-- (who starts them there).
function Contest.Visible()
	return Contest.Current() ~= nil or SG.isCEO(SG.myName) or SG.demo == true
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
