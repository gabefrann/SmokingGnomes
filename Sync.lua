-- Smoking Gnomes Inc.: guild sync with relay.
--
-- Messages (GUILD addon channel; every record is signed, see SG.sign in Core.lua):
--   H|version|lastOnline|release                "I just logged in"
--   Q|version                                   "who has the addon?" (/gnomes who)
--   V|version|release                           my release (answer to H from older, or to Q)
--   R|version|Name-Realm|<11 fields>|signature  one player's numbers
--   B|version|<8 fields>|signature              a Recall Notice (bounty), see Bounty.lua
--   C|version|<6 fields>|signature              a claim on a Recall Notice
--   D|version|id|by|t|signature                 a claimed reward marked paid (from 0.23.1)
--   G|version|<8 fields>|signature              the guild master's company rules, see Payroll.lua
--   W|version|<9 fields>|signature              a Hall of Fame week, see Hall.lua
--   P|version|<6 fields>|signature              a week's payroll marked paid, see Payroll.lua
--   N|version|<10 fields>|signature             a recruit in the officers' recruiting race, and
--   J|version|<4 fields>|signature              the race's start and goals, see Hall.lua (Hiring)
--   T|version|<12 fields>|signature             a contest set by the guild master, and
--   X|version|<8 fields>|signature              a kill scored in one, see Contest.lua
--   Y|version|<4 fields>|signature              a vote in the staff survey, see Contest.lua
--   S|version|name|class|level|map              a gnome spotted in gank mode (not signed:
--                                               display only, shown to members on that map)
--   E|version|name|class|race|sex|zone|seenAt|seenBy
--                                               a reported spy's look and last sighting, for
--                                               portraits and "last seen" (not signed: display
--                                               only), see Bounty.lua
-- The owner of a record sends it when it changes. Anyone may relay any record, so news
-- made while you were offline still reaches you through whoever is online. A record is
-- only replaced by a newer, valid one.

local _, ns = ...
local SG = ns.SG

local Sync = {}
ns.Sync = Sync

local OWN_THROTTLE = 10      -- my own numbers: at most one send every 10 s
local PACE = 1.2             -- gap between queued messages (the client allows ~1/s sustained)
local RETRY = 5              -- wait while chat messaging is locked down or throttled
local MAX_TRIES = 24         -- then drop the message; the next event queues it again
local HEARD_WINDOW = 120     -- skip relaying a version someone else sent this recently
local RELAY_DELAY = { 3, 10 } -- random wait before relaying, so one player usually goes first
local RELAY_MAX_AGE = 60 * 86400
local RELAY_SLACK = 3600     -- treat a returning player as away a little longer, to cover gaps
local RECENT_WEEKS = 8       -- bonus and payroll records relayed to everyone for this many weeks
local FRESH_HOLD = 45        -- after a blank start, wait this long for the guild's copy of me
local BURST = 3              -- kills allowed in one update regardless of time passed...
local KILL_SECONDS = 30      -- ...plus one per 30 s since the previous update
local MAX_STEP = 100         -- and never more than this in one update

if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
	C_ChatInfo.RegisterAddonMessagePrefix(SG.PREFIX)
end

---------------------------------------------------------------------------
-- Records the outbox can send. kind = "entry" | "bounty" | "claim"
---------------------------------------------------------------------------

local function entryMessage(name)
	local e = SG.db.players[name]
	if not e or not e.raw or not e.sig then
		return nil
	end
	return ("R|%d|%s|%s|%s"):format(SG.VERSION, name, e.raw, e.sig)
end

local function messageFor(item)
	if item.kind == "hello" then
		return "H|" .. SG.VERSION .. "|" .. (SG.prevOnline or 0) .. "|" .. SG.RELEASE
	elseif item.kind == "query" then
		return "Q|" .. SG.VERSION
	elseif item.kind == "version" then
		return "V|" .. SG.VERSION .. "|" .. SG.RELEASE
	elseif item.kind == "entry" then
		return entryMessage(item.key)
	elseif item.kind == "bounty" then
		return ns.Bounty.Message(item.key)
	elseif item.kind == "claim" then
		return ns.Bounty.ClaimMessage(item.key)
	elseif item.kind == "paid" then
		return ns.Bounty.PaidMessage(item.key)
	elseif item.kind == "company" then
		return ns.Company.Message()
	elseif item.kind == "kill" then
		return ns.Ledger.Message(item.key)
	elseif item.kind == "spot" then
		return ns.Gank.SpotMessage(item.key)
	elseif item.kind == "face" then
		return ns.Bounty.FaceMessage(item.key)
	elseif item.kind == "fame" then
		return ns.Hall.Message(item.key)
	elseif item.kind == "payroll" then
		return ns.Payroll.Message(item.key)
	elseif item.kind == "hire" then
		return ns.Hiring.Message(item.key)
	elseif item.kind == "jobs" then
		return ns.Hiring.PlanMessage()
	elseif item.kind == "contest" then
		return ns.Contest.Message(item.key)
	elseif item.kind == "ckill" then
		return ns.Contest.KillMessage(item.key)
	elseif item.kind == "vote" then
		return ns.Survey.Message(item.key)
	elseif item.kind == "quota" then
		return ns.Quota.Message(item.key)
	elseif item.kind == "hunt" then
		return ns.Hunt.Message(item.key)
	end
end

-- The version number of a record: newer versions replace older ones everywhere.
local function versionOf(kind, key)
	if kind == "entry" then
		local e = SG.db.players[key]
		return e and e.u or 0
	elseif kind == "kill" then
		return SG.db.kills[key] and 1 or 0 -- kill records never change
	elseif kind == "face" then
		return ns.Bounty.FaceVersion(key) -- the latest sighting wins
	elseif kind == "spot" then
		return 1 -- a guildmate who just shared the same one makes mine unnecessary
	elseif kind == "fame" then
		return ns.Hall.Version(key)
	elseif kind == "payroll" then
		return ns.Payroll.Version(key)
	elseif kind == "company" then
		return ns.Company.Version()
	elseif kind == "hire" then
		return ns.Hiring.Version(key)
	elseif kind == "jobs" then
		return ns.Hiring.PlanVersion()
	elseif kind == "contest" then
		return ns.Contest.Version(key)
	elseif kind == "ckill" then
		return ns.Contest.KillVersion(key)
	elseif kind == "vote" then
		return ns.Survey.Version(key)
	elseif kind == "quota" then
		return ns.Quota.Version(key)
	elseif kind == "hunt" then
		return ns.Hunt.Version(key)
	end
	return ns.Bounty.Version(kind, key)
end

---------------------------------------------------------------------------
-- Sending: one paced outbox for everything.
---------------------------------------------------------------------------

local outbox, queuedKeys = {}, {}
local pumping = false
local heard = {}             -- "kind:key" -> { v = version, t = GetTime() } last version seen on the wire
local ownScheduled, lastOwn = false, -OWN_THROTTLE
local relayScheduled = false

local function lockedDown()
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

-- true = sent, false = try again later
local function send(msg)
	if lockedDown() then
		return false
	end
	local ok, result = pcall(C_ChatInfo.SendAddonMessage, SG.PREFIX, msg, "GUILD")
	if not ok or result == false then
		return false
	end
	return SG.secret(result) or type(result) ~= "number" or result == 0
end

function Sync.MarkHeard(kind, key, version)
	local id = kind .. ":" .. key
	local h = heard[id]
	if not h or version >= h.v then
		heard[id] = { v = version, t = GetTime() }
	end
end

local function recentlyHeard(kind, key)
	local h = heard[kind .. ":" .. key]
	return h and h.v >= versionOf(kind, key) and GetTime() - h.t < HEARD_WINDOW
end

local function pump()
	if pumping then
		return
	end
	local item = outbox[1]
	if not item then
		return
	end
	-- Demo mode (screenshots): hold everything until it ends, then send from the real data.
	if SG.demo then
		pumping = true
		C_Timer.After(RETRY, function()
			pumping = false
			pump()
		end)
		return
	end
	local msg
	if item.force or item.kind == "hello" or not recentlyHeard(item.kind, item.key) then
		msg = messageFor(item)
	end
	if not msg or not inGuild() then
		table.remove(outbox, 1)
		queuedKeys[item.id] = nil
		return pump()
	end

	pumping = true
	local sent = send(msg)
	if sent or item.tries >= MAX_TRIES then
		table.remove(outbox, 1)
		queuedKeys[item.id] = nil
		if sent and item.key then
			Sync.MarkHeard(item.kind, item.key, versionOf(item.kind, item.key))
		end
		if sent and item.own then
			lastOwn = GetTime()
		end
	else
		item.tries = item.tries + 1
	end
	C_Timer.After(sent and PACE or RETRY, function()
		pumping = false
		pump()
	end)
end

-- force: send even if someone else just sent the same version (used for my own records)
function Sync.Enqueue(kind, key, front, force)
	local id = kind .. ":" .. (key or "")
	if queuedKeys[id] then
		return
	end
	queuedKeys[id] = true
	local item = { id = id, kind = kind, key = key, force = force, own = kind == "entry" and key == SG.myName, tries = 0 }
	if front then
		table.insert(outbox, 1, item)
	else
		outbox[#outbox + 1] = item
	end
	pump()
end

---------------------------------------------------------------------------
-- What gets sent and when
---------------------------------------------------------------------------

local function ownReady()
	local e = SG.db.players[SG.myName]
	-- Nothing to report yet, or still waiting for the guild's copy of me.
	return e and (e.u or 0) > 0 and not SG.freshStart
end

-- Send my own numbers soon (after a kill, a login, or someone saying hello).
function Sync.Queue(delay)
	if ownScheduled then
		return
	end
	ownScheduled = true
	local wait = math.max(delay or 0, lastOwn + OWN_THROTTLE - GetTime(), 0.1)
	C_Timer.After(wait, function()
		ownScheduled = false
		if ownReady() then
			Sync.Enqueue("entry", SG.myName, true, true)
		end
	end)
end

-- Players' numbers that changed while someone was away (last online at `since`), or nil
-- for "send them all": their last login is unknown, or it was before this week's reset
-- (one full refresh a week mends anything a dropped message left out).
local function changedSince(since)
	local weekStart = SG.now() + SG.secondsUntilReset() - 7 * 86400
	if not since or since < weekStart then
		return nil
	end
	return since - RELAY_SLACK
end

-- Relay what the player who just logged in may lack: their own numbers first, then Recall
-- Notices and claims, recent bonus and payroll records, everyone else's numbers that changed
-- while they were away (most recent first), then the company's gnome kills since `since`.
-- Versions someone else just sent are skipped.
local function relayAll(first, since)
	if first and SG.db.players[first] then
		Sync.Enqueue("entry", first)
	end
	if SG.db.company then
		Sync.Enqueue("company", "1") -- the guild master's rules: one small record
	end
	for _, rec in ipairs(ns.Bounty.RelayList()) do
		Sync.Enqueue(rec[1], rec[2])
	end
	-- Older weeks are settled; a player with no known last login gets them all.
	local fromWeek = since and (SG.weekId() - RECENT_WEEKS * 7) or nil
	for _, rec in ipairs(ns.Hall.RelayList(fromWeek)) do
		Sync.Enqueue(rec[1], rec[2])
	end
	for _, rec in ipairs(ns.Payroll.RelayList(fromWeek)) do
		Sync.Enqueue(rec[1], rec[2])
	end
	-- The recruiting race and its recruits (a handful of small records).
	for _, rec in ipairs(ns.Hiring.RelayList()) do
		Sync.Enqueue(rec[1], rec[2])
	end
	-- Contests of the last two weeks, and their kills since this player was last online.
	for _, rec in ipairs(ns.Contest.RelayList(since)) do
		Sync.Enqueue(rec[1], rec[2])
	end
	-- The staff survey's votes (one small record per account).
	for _, rec in ipairs(ns.Survey.RelayList()) do
		Sync.Enqueue(rec[1], rec[2])
	end
	-- The company quota of the last few weeks, and the hunts of the last nine days.
	for _, rec in ipairs(ns.Quota.RelayList()) do
		Sync.Enqueue(rec[1], rec[2])
	end
	for _, rec in ipairs(ns.Hunt.RelayList()) do
		Sync.Enqueue(rec[1], rec[2])
	end
	local kills = ns.Ledger.RelayList(since)
	local list = {}
	local cutoff = SG.now() - RELAY_MAX_AGE
	local changed = changedSince(since) or 0
	for name, e in pairs(SG.db.players) do
		if name ~= SG.myName and name ~= first and ((e.total or 0) > 0 or (e.assists or 0) > 0) and (e.u or 0) > cutoff
			and (e.u or 0) >= changed then
			list[#list + 1] = name
		end
	end
	table.sort(list, function(a, b)
		return (SG.db.players[a].u or 0) > (SG.db.players[b].u or 0)
	end)
	for _, name in ipairs(list) do
		Sync.Enqueue("entry", name)
	end
	for _, rec in ipairs(kills) do
		Sync.Enqueue(rec[1], rec[2])
	end
end

-- Several logins close together merge into one relay pass covering the oldest `since`.
local pendingFirst, pendingSince
local function scheduleRelay(first, since)
	pendingFirst = pendingFirst or first
	if not since then
		pendingSince = 0 -- unknown last login: use the default window
	elseif pendingSince ~= 0 then
		pendingSince = math.min(pendingSince or since, since)
	end
	if relayScheduled then
		return
	end
	relayScheduled = true
	C_Timer.After(math.random(RELAY_DELAY[1], RELAY_DELAY[2]), function()
		relayScheduled = false
		local f, s = pendingFirst, pendingSince
		pendingFirst, pendingSince = nil, nil
		relayAll(f, s ~= 0 and s or nil)
	end)
end

-- H|version|lastOnline: lets others send only the kills I missed.
function Sync.Hello()
	Sync.Enqueue("hello", nil, false, true)
end

function Sync.Start()
	Sync.FirstSeen() -- the first time on this version: everyone known so far is "before records began"
	C_Timer.After(8, function()
		Sync.Hello()
		Sync.Queue(10)
		scheduleRelay(nil, SG.now() - 86400) -- share the last day's kills I carry
	end)
	if SG.freshStart then
		C_Timer.After(8 + FRESH_HOLD, function()
			if SG.freshStart then
				SG.freshStart = false
				Sync.Queue()
			end
		end)
	end
end

---------------------------------------------------------------------------
-- Receiving player numbers
---------------------------------------------------------------------------

local function flag(name)
	local e = SG.db.players[name]
	if e then
		e.bad = (e.bad or 0) + 1
	end
end

-- Is `new` a believable successor to `old`?
local function plausible(old, new)
	if new.week > new.total or new.wa > new.assists then
		return false
	end
	-- At most 1.25 points (5 quarters) per gnome.
	if (new.wp or 0) > 5 * new.week or (new.pp or 0) > 5 * (new.prevWeek or 0) then
		return false
	end
	-- Alliance kills include the gnomes; this week's can't exceed the lifetime count.
	if (new.ak or 0) < new.total or (new.aw or 0) < new.week or (new.aw or 0) > (new.ak or 0) then
		return false
	end
	-- Honorable gnomes are a share of all gnomes.
	if (new.hk or 0) > new.total or (new.hw or 0) > new.week or (new.hw or 0) > (new.hk or 0)
		or (new.ph or 0) > (new.prevWeek or 0) then
		return false
	end
	if new.weekId > SG.weekId() + 7 or new.u > SG.now() + 600 then
		return false
	end
	-- Commendations: firsts must be earned, and 100 gnomes needs 100 gnomes.
	if not ns.Awards.Plausible(new) then
		return false
	end
	if old then
		local elapsed = math.max(0, new.u - (old.u or 0))
		local allowed = math.min(MAX_STEP, BURST + math.floor(elapsed / KILL_SECONDS))
		if new.total - (old.total or 0) > allowed or new.assists - (old.assists or 0) > allowed
			or (new.ak or 0) - (old.ak or 0) > allowed then
			return false
		end
	end
	return true
end

local function ingest(name, raw, sig, firsthand)
	local new = SG.decode(name, raw, sig)
	if not new then
		flag(name)
		return
	end
	Sync.MarkHeard("entry", name, new.u)

	if name == SG.myName then
		if SG.adoptOwn(new) then
			Sync.Queue()
			ns.UI.RefreshSoon()
		end
		return
	end

	-- My own numbers from before 0.14, kept under my first name by a guildmate.
	if name == SG.myFirstName() then
		new.raw, new.sig = nil, nil
		if SG.mergeLegacy(new) then
			Sync.Queue()
			ns.UI.RefreshSoon()
		end
		return
	end

	local players = SG.db.players
	-- Before 0.14 entries used the first name only ("Lih"). Ignore such an entry when
	-- this player is already known under the full name ("Lih Zaddi").
	if not name:find(" ", 1, true) then
		for key in pairs(players) do
			if key:sub(1, #name + 1) == name .. " " then
				return
			end
		end
	end
	local old = players[name]
	if firsthand and old then
		old.seen = SG.now()
	end
	if old and new.u <= (old.u or 0) then
		return -- same or older news
	end
	if old and (new.total < (old.total or 0) or new.assists < (old.assists or 0) or ns.Awards.Lost(old, new)) then
		return -- numbers and commendations never go down; keep the higher copy
	end
	if not plausible(old, new) then
		flag(name)
		return
	end
	new.seen = firsthand and SG.now() or (old and old.seen)
	new.bad = old and old.bad
	players[name] = new
	if not old then
		Sync.NoteFirstSeen(name) -- their numbers reached me for the first time
	end
	-- The full-name entry replaces the same player's old first-name entry.
	local first = name:match("^%S+")
	if first and first ~= name and players[first] and first ~= SG.myName then
		players[first] = nil
	end
	ns.UI.RefreshSoon()
end

-- Newest release seen in the guild; told to the player once per session.
local told = false
local function noteVersion(v)
	if type(v) ~= "string" or not v:match("^%d+%.%d+") then
		return
	end
	if SG.newer(v, SG.latestRelease or SG.RELEASE) then
		SG.latestRelease = v
	end
	if not told and SG.newer(SG.latestRelease or "", SG.RELEASE) then
		told = true
		SG.print(("Version %s is out (you have %s). Update in WowUp or CurseForge, then /reload."):format(SG.latestRelease, SG.RELEASE))
		ns.UI.RefreshSoon()
	end
end

---------------------------------------------------------------------------
-- Who has the addon. Every guildmate whose addon sends anything is noted, with the
-- release they run when the message says it (H and V do). Every copy keeps this small
-- list, so an officer who is promoted later already has it. /gnomes who (guild master,
-- officers and dev builds) asks everyone online to answer, then lists who has the addon
-- and which guildmates don't yet. Releases before 0.18 don't answer, but still appear
-- when they log in.
---------------------------------------------------------------------------

-- When each guildmate was first seen with the addon, for the CEO's memo ("new last
-- week"): their first message to me, or their numbers first reaching me through the
-- guild. Everyone already known when this started being kept gets 0, "before records
-- began", so they never count as new. Seeded at login, before any message arrives.
function Sync.FirstSeen()
	local fs = SG.db.firstSeen
	if not fs then
		fs = {}
		for name in pairs(SG.db.installs or {}) do
			fs[name] = 0
		end
		for name in pairs(SG.db.players or {}) do
			fs[name] = 0
		end
		SG.db.firstSeen = fs
		SG.db.firstSeenSince = SG.now()
	end
	return fs
end

function Sync.NoteFirstSeen(name)
	local fs = Sync.FirstSeen()
	if name and name ~= "" and not fs[name] then
		fs[name] = SG.now()
	end
end

-- The CEO's memo, Staff: guildmates running the addon (anyone I've heard from, or whose
-- numbers reached me), who started in [from, to), and who played lately without it.
-- Alts are left out of "without it" when their rank or public note says so. nil until
-- the guild roster has loaded.
function Sync.Staff(from, to)
	local roster = SG.roster
	if not roster then
		return nil
	end
	local installs, players, fs = SG.db.installs or {}, SG.db.players or {}, Sync.FirstSeen()
	local active, alts = SG.rosterActive, SG.rosterAlts or {}
	local s = { have = 0, total = 0, new = {}, missing = {}, recent = active ~= nil,
		since = (SG.db.firstSeenSince or 0) > from and SG.db.firstSeenSince or nil }
	for name in pairs(roster) do
		s.total = s.total + 1
		if name == SG.myName or installs[name] or players[name] then
			s.have = s.have + 1
			local t = fs[name]
			if name ~= SG.myName and t and t >= from and t < to then
				s.new[#s.new + 1] = name
			end
		elseif not alts[name] and (not active or active[name]) then
			s.missing[#s.missing + 1] = name
		end
	end
	table.sort(s.new)
	table.sort(s.missing)
	return s
end

local function noteInstall(name, release)
	Sync.NoteFirstSeen(name)
	SG.db.installs = SG.db.installs or {}
	local rec = SG.db.installs[name] or {}
	rec.t = SG.now()
	if type(release) == "string" and release ~= "" then
		rec.r = release
	end
	SG.db.installs[name] = rec
end

local WHO_WAIT = 6
local WHO_COOLDOWN = 30 -- seconds between asks, so the guild channel isn't flooded
local whoPending, whoLast = false, 0

function Sync.Who()
	if whoPending then
		return
	end
	if SG.now() - whoLast < WHO_COOLDOWN then
		SG.print(("You just asked. Try again in %d seconds."):format(WHO_COOLDOWN - (SG.now() - whoLast)))
		return
	end
	whoPending, whoLast = true, SG.now()
	local asked = SG.now()
	Sync.Enqueue("query", nil, true, true)
	SG.print("Asking the guild who has the addon...")
	C_Timer.After(WHO_WAIT, function()
		whoPending = false
		local online, earlier = {}, {}
		for name, rec in pairs(SG.db.installs or {}) do
			if name ~= SG.myName then
				local row = { name = name, r = rec.r or "?", t = rec.t or 0 }
				if row.t >= asked then
					online[#online + 1] = row
				else
					earlier[#earlier + 1] = row
				end
			end
		end
		table.sort(online, function(a, b) return a.name < b.name end)
		table.sort(earlier, function(a, b) return a.t > b.t end)
		SG.print(("%d guildmate%s with the addon (plus you, %s):"):format(#online + #earlier,
			#online + #earlier == 1 and "" or "s", SG.RELEASE))
		print(("  Online now: %d"):format(#online))
		for _, row in ipairs(online) do
			print(("    %s  %s"):format(SG.shortName(row.name), row.r))
		end
		if #earlier > 0 then
			print(("  Seen before: %d"):format(#earlier))
			for _, row in ipairs(earlier) do
				print(("    %s  %s, %s"):format(SG.shortName(row.name), row.r, SG.ago(row.t)))
			end
		end

		-- Guildmates from the roster we've never heard from: online ones by name (they
		-- can install it now), offline ones as a count.
		if SG.roster then
			local quiet, offline = {}, 0
			for name in pairs(SG.roster) do
				local heard = name == SG.myName or (SG.db.installs or {})[name]
				if not heard then
					for known in pairs(SG.db.installs or {}) do
						if SG.sameName(known, name) then
							heard = true
							break
						end
					end
				end
				if not heard then
					if SG.rosterOnline and SG.rosterOnline[name] then
						quiet[#quiet + 1] = SG.shortName(name)
					else
						offline = offline + 1
					end
				end
			end
			table.sort(quiet)
			print(("  Online, no addon: %d"):format(#quiet))
			for _, name in ipairs(quiet) do
				print("    " .. name)
			end
			print(("  Offline, never heard from: %d"):format(offline))
		end
	end)
end

-- Demo mode (screenshots): the window shows a made-up company, so real news from the guild
-- waits here and lands in the real data once the demo ends (none of it shows in a shot or
-- gets lost with the demo's throwaway copy).
local held = {}
function Sync.ReplayHeld()
	local list = held
	held = {}
	for _, m in ipairs(list) do
		Sync.OnMessage(m[1], m[2], m[3], m[4])
	end
end

function Sync.OnMessage(prefix, text, channel, sender)
	if SG.secret(prefix) or SG.secret(text) or SG.secret(channel) or SG.secret(sender) then
		return
	end
	if prefix ~= SG.PREFIX or channel ~= "GUILD" or type(text) ~= "string" or SG.forged(text) then
		return
	end
	if SG.demo then
		if #held < 3000 then
			held[#held + 1] = { prefix, text, channel, sender }
		end
		return
	end
	sender = SG.fullName(sender)
	if not sender or sender == SG.myName then
		return
	end
	SG.diag.msgs = SG.diag.msgs + 1
	SG.diag.peers[sender] = SG.now()

	local p = { strsplit("|", text) }
	local kind = p[1]
	local release = SG.releaseText(kind == "H" and p[4] or kind == "V" and p[3] or nil)
	noteInstall(sender, release)
	if kind == "Q" then
		-- Someone ran /gnomes who: answer with my release after a short random wait.
		C_Timer.After(math.random() * 3, function()
			Sync.Enqueue("version", nil, false, true)
		end)
		return
	end
	if kind == "H" or kind == "V" then
		local theirs = release
		noteVersion(theirs)
		-- Tell someone on an older release (or one too old to say) that a newer one exists.
		if kind == "H" and (not theirs or SG.newer(SG.RELEASE, theirs)) then
			Sync.Enqueue("version", nil, false, true)
		end
	end
	if kind == "H" then
		local e = SG.db.players[sender]
		if e then
			e.seen = SG.now()
		end
		local since = tonumber(p[3])
		since = (since and since > 0) and since or nil
		-- My own numbers, unless they haven't changed since this guildmate was last online.
		local mine, changed = SG.db.players[SG.myName], changedSince(since)
		if not changed or (mine and (mine.u or 0) >= changed) then
			Sync.Queue(math.random(1, 4))
		end
		scheduleRelay(sender, since)
	elseif kind == "R" and SG.FIELD_COUNTS[#p - 4] then
		-- Names may come without a realm: WoW Forever doesn't report one.
		local name = p[3]
		if not name or name == "" then
			return
		end
		local raw = table.concat(p, "|", 4, #p - 1)
		ingest(name, raw, p[#p], name == sender)
	elseif kind == "W" then
		ns.Hall.Receive(table.concat(p, "|", 3, #p - 1), p[#p])
	elseif kind == "P" then
		ns.Payroll.Receive(table.concat(p, "|", 3, #p - 1), p[#p])
	elseif kind == "K" then
		ns.Ledger.Receive(table.concat(p, "|", 3, #p - 1), p[#p])
	elseif kind == "N" then
		ns.Hiring.Receive(table.concat(p, "|", 3, #p - 1), p[#p])
	elseif kind == "J" then
		ns.Hiring.ReceivePlan(table.concat(p, "|", 3, #p - 1), p[#p])
	elseif kind == "T" then
		ns.Contest.Receive(table.concat(p, "|", 3, #p - 1), p[#p])
	elseif kind == "X" then
		ns.Contest.ReceiveKill(table.concat(p, "|", 3, #p - 1), p[#p])
	elseif kind == "Y" then
		ns.Survey.Receive(table.concat(p, "|", 3, #p - 1), p[#p])
	elseif kind == "O" then
		ns.Quota.Receive(table.concat(p, "|", 3, #p - 1), p[#p])
	elseif kind == "U" then
		ns.Hunt.Receive(table.concat(p, "|", 3, #p - 1), p[#p])
	elseif kind == "S" and #p == 6 then
		-- S|version|name|class|level|map: a gnome a guildmate just spotted (gank mode)
		Sync.MarkHeard("spot", p[3], 1)
		ns.Gank.Remote(sender, p[3], p[4], p[5], p[6])
	elseif kind == "E" and (#p == 6 or #p == 9) then
		-- E|version|name|class|race|sex|zone|seenAt|seenBy: a reported spy's look and last sighting
		Sync.MarkHeard("face", p[3], tonumber(p[8]) or 1)
		ns.Bounty.ReceiveFace(p[3], p[4], p[5], p[6], p[7], p[8], p[9])
	elseif kind == "G" then
		ns.Company.Receive(table.concat(p, "|", 3, #p - 1), p[#p])
	elseif kind == "B" or kind == "C" or kind == "D" then
		-- fields sit between the version and the signature
		local raw = table.concat(p, "|", 3, #p - 1)
		if kind == "B" then
			ns.Bounty.Receive(raw, p[#p], sender)
		elseif kind == "C" then
			ns.Bounty.ReceiveClaim(raw, p[#p], sender)
		else
			ns.Bounty.ReceivePaid(raw, p[#p])
		end
	end
end
