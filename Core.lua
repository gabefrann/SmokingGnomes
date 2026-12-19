-- Smoking Gnomes: kill detection, counting and storage.

local ADDON, ns = ...

local SG = {}
ns.SG = SG

SG.VERSION = 1 -- sync protocol version (unchanged as long as old and new clients understand each other)

-- Release version from the .toc. The release packager writes the git tag in there;
-- an unpackaged copy reads "@project-version@" and counts as a dev build.
do
	local get = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
	local ok, v = pcall(get, ADDON, "Version")
	v = ok and type(v) == "string" and v:gsub("^v", "") or ""
	SG.RELEASE = v:match("^%d+%.%d+") and v or "dev"
end

-- Text from another player's addon with line breaks or other control characters is forged:
-- nothing the addon sends has any, and they could fake extra lines in the chat window.
function SG.forged(text)
	return text:find("[%z\1-\31\127]") ~= nil
end

-- A release as the addon writes it ("0.27.2" or "dev"), or nil for anything else.
function SG.releaseText(v)
	if type(v) == "string" and #v <= 16 and (v == "dev" or v:match("^%d+%.%d+[%d%.]*$")) then
		return v
	end
end

-- Compares "1.2.3" style versions: returns true when a is newer than b.
function SG.newer(a, b)
	if type(a) ~= "string" or type(b) ~= "string" or a == "dev" or b == "dev" then
		return false
	end
	local pa, pb = {}, {}
	for n in a:gmatch("%d+") do pa[#pa + 1] = tonumber(n) end
	for n in b:gmatch("%d+") do pb[#pb + 1] = tonumber(n) end
	for i = 1, math.max(#pa, #pb) do
		local x, y = pa[i] or 0, pb[i] or 0
		if x ~= y then
			return x > y
		end
	end
	return false
end

do
---------------------------------------------------------------------------
-- Company bulletin: once after each update, what changed and what to do. The CEO gets his
-- own to-do list (officers theirs) above everyone's. Every release adds an entry at the
-- top of NOTES: the release build refuses a version without one.
-- An entry: { version = "x.y.z", new = { changes }, all = { everyone's to-dos },
-- ceo = { ... }, officer = { ... } }. A line is text, or { text, till = time } to drop it
-- after then, with done = function to drop it once it's done.
---------------------------------------------------------------------------
local News = {}
ns.News = News
local GOLD = "|cffffd100" -- commands in gold
local SURVEY_END = 1797984000 -- the first staff survey closes (23 Dec 2026 00:00 UTC)
local function voted()
	return ns.Survey ~= nil and ns.Survey.MyChoice() ~= nil
end

News.NOTES = {
	{
		version = "0.27.3",
		new = {
			"Survey tab: hovering it works for multi-tick voters.",
			"Hunt and contest forms open in company gold.",
			"Column headings print in full: REWARD, not REWA.",
			"The medal no longer covers the rank number.",
			"Logging in doesn't reveal your alts' hours.",
			"Forged messages can't fake chat lines.",
			"Gank panel works after a mid-fight /reload.",
		},
	},
	{
		version = "0.27.2",
		new = {
			"Window width in Settings: more desk space.",
			"Long names stay full size: first name, initial.",
			"Hiring shows the whole next goal.",
		},
	},
	{
		version = "0.27.1",
		-- One line each: the toast says how many, the card lists them.
		new = {
			"Company quota: one weekly goal for everyone.",
			"Hunts: officers call a hunting party.",
			"Recruits count from level 20.",
			"Employee of the Month medal, from January.",
			{ "Survey: tick several. The quota's built, so it's off.", till = SURVEY_END },
			"Contests can target Shamans and the Skyborne.",
		},
		all = {
			{ "Vote by 22 Dec: " .. GOLD .. "/gnomes survey|r", till = SURVEY_END, done = voted },
			"Restart the game once, so the new medal loads.",
		},
		ceo = {
			"Set the quota: " .. GOLD .. "/gnomes quota 50 50|r (gnomes, gold).",
			{ "Remind the staff to update and vote.", till = SURVEY_END },
		},
		officer = {
			"Lead a hunt: CALL A HUNT on the Report page.",
			"Your invites count once they reach level 20.",
		},
	},
}

-- "ceo", "officer" or "staff"; nil until the guild roster has been read.
function News.Role()
	if not SG.guildMaster then
		return (IsInGuild and not IsInGuild()) and "staff" or nil
	end
	if SG.isCEO(SG.myName) then
		return "ceo"
	elseif SG.IsOfficer and SG.IsOfficer(SG.myName) then
		return "officer"
	end
	return "staff"
end

local function seen()
	local s = SG.db.settings
	s.news = s.news or {}
	return s.news
end

local function live(item, now)
	if type(item) ~= "table" then
		return item
	end
	if (item.till and now >= item.till) or (item.done and item.done()) then
		return nil
	end
	return item[1]
end

-- The bulletin for a role: entries newer than `since` (nil: the latest only), newest
-- first, never one newer than this copy. { version, from, new = {}, todo = {}, mine = n }
-- (mine: how many to-dos are the role's own), or nil if nothing's left to say.
function News.Build(role, since)
	local now = SG.now()
	local b = { new = {}, todo = {}, mine = 0 }
	local everyone = {}
	for _, e in ipairs(News.NOTES) do
		if not SG.newer(e.version, SG.RELEASE) then
			if (since and not SG.newer(e.version, since)) or (not since and b.version) then
				break -- newest first: the rest are older
			end
			b.version = b.version or e.version
			b.from = e.version
			for _, it in ipairs(e.new or {}) do
				b.new[#b.new + 1] = live(it, now)
			end
			for _, it in ipairs(role ~= "staff" and e[role] or {}) do
				local t = live(it, now)
				if t then
					b.todo[#b.todo + 1] = t
					b.mine = b.mine + 1
				end
			end
			for _, it in ipairs(e.all or {}) do
				everyone[#everyone + 1] = live(it, now)
			end
		end
	end
	for _, t in ipairs(everyone) do
		b.todo[#b.todo + 1] = t
	end
	if not b.version or (#b.new == 0 and #b.todo == 0) then
		return nil, b.version
	end
	return b
end

-- After an update: the bulletin this character hasn't seen yet, or nil. Each role keeps its
-- own mark, so an alt seeing the news first doesn't use up the CEO's to-do list. Someone
-- upgrading from before the bulletin existed gets the latest entry.
function News.Pending(role)
	if SG.RELEASE == "dev" then
		return nil
	end
	local since = seen()[role]
	if since and not SG.newer(SG.RELEASE, since) then
		return nil
	end
	local b, version = News.Build(role, since)
	if not b then
		News.MarkSeen(role, version or SG.RELEASE) -- nothing for this role: don't look again
	end
	return b
end

-- Marks a version seen for the role, and for everyone's part (shown to every role).
function News.MarkSeen(role, version)
	if version == "dev" then
		return
	end
	local s = seen()
	for _, r in ipairs({ role, "staff" }) do
		if not s[r] or SG.newer(version, s[r]) then
			s[r] = version
		end
	end
end

-- A fresh install: the welcome page explains everything, so no bulletin until the next update.
function News.MarkAll()
	if SG.RELEASE ~= "dev" then
		local s = seen()
		s.ceo, s.officer, s.staff = SG.RELEASE, SG.RELEASE, SG.RELEASE
	end
end
end

SG.PREFIX = "SmokingGnomes"
SG.ACCENT = "4cb56b"

local DEDUPE_SECONDS = 10    -- ignore a repeat PARTY_KILL for the same target
local PENDING_TTL = 120      -- how long a kill with an unreadable race waits for combat to end
local RECENT_MAX = 25        -- kills kept in "My kills"
local PRUNE_DAYS = 90        -- forget guildies with no kills not seen for this long
local WEEK = 7 * 86400

---------------------------------------------------------------------------
-- Secret-value guards. Never compare or do math on a value before these.
---------------------------------------------------------------------------

local issecret = _G.issecretvalue

function SG.secret(v)
	if v == nil or type(issecret) ~= "function" then
		return false
	end
	local ok, s = pcall(issecret, v)
	return (not ok) or s == true
end

function SG.str(v)
	if SG.secret(v) or type(v) ~= "string" or v == "" then
		return nil
	end
	return v
end

function SG.num(v)
	if SG.secret(v) or type(v) ~= "number" then
		return nil
	end
	return v
end

local str, num = SG.str, SG.num

local function call(fn, ...)
	if type(fn) ~= "function" then
		return false
	end
	return pcall(fn, ...)
end

---------------------------------------------------------------------------
-- Time, weeks, names
---------------------------------------------------------------------------

function SG.now()
	local ok, t = call(GetServerTime)
	return (ok and num(t)) or time()
end

local function secondsUntilReset()
	if C_DateAndTime then
		local ok, s = call(C_DateAndTime.GetSecondsUntilWeeklyReset)
		s = ok and num(s)
		if s and s > 0 and s <= WEEK then
			return s
		end
	end
	-- Fallback: EU reset, Wednesday 07:00 UTC. Epoch day 0 was a Thursday, so Wednesday is day % 7 == 6.
	local now = SG.now()
	local d = math.floor((now - 7 * 3600) / 86400)
	local k = (6 - d % 7) % 7
	if k == 0 then
		k = 7
	end
	return (d + k) * 86400 + 7 * 3600 - now
end
SG.secondsUntilReset = secondsUntilReset

-- A week is identified by the day number of its *next* reset, so every client agrees.
function SG.weekId()
	return math.floor((SG.now() + secondsUntilReset()) / 86400)
end

-- My realm as the game reports it. WoW Forever reports none, so this is often nil.
function SG.myRealm()
	local ok, realm = call(GetNormalizedRealmName)
	realm = ok and str(realm)
	if not realm then
		local ok2, r2 = call(GetRealmName)
		r2 = ok2 and str(r2)
		realm = r2 and str((r2:gsub("[%s%-]", "")))
	end
	return realm
end

-- One consistent key per player: the full character name. WoW Forever characters have
-- a first name and a surname ("Lih Zaddi"), and chat senders and GetPlayerInfoByGUID
-- give both. A "-Realm" suffix, if any, is dropped: a guild lives on one realm.
function SG.fullName(name)
	name = str(name)
	if not name then
		return nil
	end
	name = name:gsub("%-.*$", ""):gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")
	return name ~= "" and name or nil
end

-- A unit's full name ("Lih Zaddi"). GetPlayerInfoByGUID gives first name and surname
-- together (proven by the kill log); UnitName may give the first name only, with the
-- surname as its second value on some builds, so it's the fallback.
function SG.unitFullName(unit)
	local okG, guid = call(UnitGUID, unit)
	guid = okG and str(guid)
	if guid and guid:match("^Player%-") then
		local okI, _, _, _, _, _, name = call(GetPlayerInfoByGUID, guid)
		name = okI and SG.fullName(name)
		if name then
			return name
		end
	end
	local ok, first, surname = call(UnitName, unit)
	first = ok and str(first)
	if not first then
		return nil
	end
	surname = str(surname)
	if surname and not first:find(" ", 1, true) then
		first = first .. " " .. surname
	end
	return SG.fullName(first)
end

-- Do two names refer to the same character? "Legs" matches "Legs Dogman" when only a
-- first name was given (an officer typing a spy's name, older saved data).
function SG.sameName(a, b)
	a, b = SG.fullName(a), SG.fullName(b)
	if not a or not b then
		return false
	end
	a, b = a:lower(), b:lower()
	if a == b then
		return true
	end
	if not a:find(" ", 1, true) or not b:find(" ", 1, true) then
		return a:match("^%S+") == b:match("^%S+")
	end
	return false
end

-- The name as shown: first name and surname, without any realm.
function SG.shortName(full)
	if not full then
		return "?"
	end
	return SG.fullName(full) or full
end

function SG.ago(t)
	if not t or t <= 0 then
		return "never"
	end
	local d = SG.now() - t
	if d < 60 then
		return "just now"
	elseif d < 3600 then
		return math.floor(d / 60) .. "m ago"
	elseif d < 86400 then
		return math.floor(d / 3600) .. "h ago"
	end
	return math.floor(d / 86400) .. "d ago"
end

function SG.duration(s)
	s = math.max(0, math.floor(s or 0))
	local d, h, m = math.floor(s / 86400), math.floor(s % 86400 / 3600), math.floor(s % 3600 / 60)
	if d > 0 then
		return d .. "d " .. h .. "h"
	end
	return h .. "h " .. m .. "m"
end

function SG.print(msg)
	print("|cff" .. SG.ACCENT .. "Smoking Gnomes Inc.|r " .. msg)
end

---------------------------------------------------------------------------
-- Storage. One entry per character (Name-Realm) in the account-wide DB.
-- entry = { total, week, weekId, assists, wa, prevWeek, prevWeekId, lastKill, class, seen, test }
---------------------------------------------------------------------------

local function initDB()
	SG.fresh = SmokingGnomesDB == nil -- first time on this account (no bulletin then)
	SmokingGnomesDB = SmokingGnomesDB or {}
	local db = SmokingGnomesDB
	if db.schema ~= 2 then
		-- 0.4.x stored unsigned numbers; only test data existed, so start clean.
		db.players, db.schema = {}, 2
	end
	db.players = db.players or {}
	db.recent = db.recent or {}
	db.settings = db.settings or {}
	if db.settings.toast == nil then
		db.settings.toast = true
	end
	SG.db = db
end

function SG.rollWeek(e)
	local cur = SG.weekId()
	if e.weekId ~= cur then
		if e.weekId == cur - 7 then
			e.prevWeek, e.prevWeekId, e.pp, e.ph = e.week or 0, e.weekId, e.wp or 0, e.hw or 0
		else
			e.ph = 0
		end
		e.week, e.wa, e.wp, e.aw, e.hw, e.weekId = 0, 0, 0, 0, 0, cur
	end
end

-- Weekly numbers for any entry, without mutating someone else's data.
-- Returns gnomes, assists and points (points in quarters: 5 = 1.25).
function SG.weekCounts(e, cur)
	if e.weekId == cur then
		return e.week or 0, e.wa or 0, e.wp or 0
	end
	return 0, 0, 0
end

function SG.lastWeekCount(e, cur)
	local lw = cur - 7
	if e.weekId == lw then
		return e.week or 0
	elseif e.prevWeekId == lw then
		return e.prevWeek or 0
	end
	return 0
end

-- Alliance players killed: this week and lifetime.
function SG.pvpCounts(e, cur)
	return e.weekId == cur and (e.aw or 0) or 0, e.ak or 0
end

-- Last week's points, in quarters.
function SG.lastWeekPoints(e, cur)
	local lw = cur - 7
	if e.weekId == lw then
		return e.wp or 0
	elseif e.prevWeekId == lw then
		return e.pp or 0
	end
	return 0
end

---------------------------------------------------------------------------
-- Points. A gnome kill scores by the gnome's level against yours, so a fair fight is
-- worth the same at level 20 as at 60, and camping low levels is worth little.
-- Stored in quarters so the signed numbers stay whole: 5 = 1.25 points.
---------------------------------------------------------------------------

SG.POINTS_START = 1795631000 -- 25 Nov 2026, when points arrived: earlier kills count 1 point each

SG.POINTS = {
	{ 0, 5, "your level or higher" }, -- gnome is at most 0 levels below you: 1.25
	{ 5, 4, "1-5 levels below" },     -- 1
	{ 10, 2, "6-10 levels below" },   -- 0.5
	{ math.huge, 1, "11+ levels below" }, -- 0.25
}

-- Points (quarters) for killing a gnome of `theirs` level at `mine`. Unknown level: 1 point.
-- Level -1 means "??": far above you.
function SG.killPoints(mine, theirs)
	if not mine or not theirs or mine <= 0 then
		return 4
	end
	if theirs < 0 then
		return 5
	end
	local below = mine - theirs
	for _, p in ipairs(SG.POINTS) do
		if below <= p[1] then
			return p[2]
		end
	end
	return 1
end

-- 5 -> "1.25", 4 -> "1", 2 -> "0.5"
function SG.points(q)
	q = q or 0
	if q % 4 == 0 then
		return tostring(q / 4)
	end
	return (("%.2f"):format(q / 4):gsub("0$", ""))
end

---------------------------------------------------------------------------
-- Signed entries.
-- Each player's numbers live in one canonical string (`raw`) plus a signature over
-- name + raw. The numbers shown are always parsed from `raw`, so editing them in the
-- SavedVariables file does nothing, and editing `raw` breaks the signature. The same
-- raw + sig travels over sync, so relayed numbers can't be altered on the way.
-- This stops casual tampering (file edits, pasted /run scripts). It can't stop someone
-- who reads this code; peers' plausibility checks in Sync.lua limit what they can do.
---------------------------------------------------------------------------

local SALT = "SmokingGnomes|v2|gnomes-first|lok'tar"
-- wp / pp: this week's and last week's points, in quarters (added in 0.16; entries from
-- older versions have 11 fields and count each gnome as 1 point).
-- ak / aw: Alliance players killed, lifetime and this week, gnomes included (added in
-- 0.17; older entries have 11 or 13 fields and count only their gnomes).
-- hk / hw / ph: honorable gnomes (not grey to the killer), lifetime, this week and last
-- week. They decide job titles and salaries (added in 0.20; older entries have up to
-- 15 fields and count all their gnomes as honorable, since their levels aren't known).
-- cm / cf: commendations earned, and those earned first in the company, one bit each
-- (added in 0.22; older entries have none). See Awards.lua.
local FIELDS = { "total", "week", "weekId", "assists", "wa", "prevWeek", "prevWeekId", "lastKill", "u", "class", "lastVictim", "wp", "pp", "ak", "aw", "hk", "hw", "ph", "cm", "cf" }
local TEXT_FIELDS = { class = true, lastVictim = true } -- everything else is a whole number
local OLD_FIELD_COUNT = 11
local PVP_FIELD_COUNT = 15
local HONOR_FIELD_COUNT = 18
SG.FIELD_COUNT = #FIELDS
SG.FIELD_COUNTS = { [11] = true, [13] = true, [15] = true, [18] = true, [#FIELDS] = true } -- formats still accepted

local function hash(s)
	local h1, h2 = 5381, 52711
	for i = 1, #s do
		local c = s:byte(i)
		h1 = (h1 * 33 + c) % 4294967296
		h2 = (h2 * 31 + c * 7 + i) % 4294967296
	end
	return tostring(h1) .. "x" .. tostring(h2)
end

function SG.sign(name, raw)
	return hash(SALT .. "|" .. name .. "|" .. raw)
end

function SG.encode(e)
	local out = {}
	for i, k in ipairs(FIELDS) do
		if TEXT_FIELDS[k] then
			out[i] = tostring(e[k] or ""):gsub("|", "")
		else
			out[i] = tostring(math.max(0, math.floor(tonumber(e[k]) or 0)))
		end
	end
	return table.concat(out, "|")
end

-- Returns a fresh entry table when the signature and every field check out, else nil.
function SG.decode(name, raw, sig)
	if type(name) ~= "string" or type(raw) ~= "string" or sig ~= SG.sign(name, raw) then
		return nil
	end
	local parts = { strsplit("|", raw) }
	if not SG.FIELD_COUNTS[#parts] then
		return nil
	end
	local e = { raw = raw, sig = sig }
	for i = 1, #parts do
		local k = FIELDS[i]
		if TEXT_FIELDS[k] then
			e[k] = parts[i] ~= "" and parts[i] or nil
		else
			local n = tonumber(parts[i])
			if not n or n < 0 or n ~= math.floor(n) then
				return nil
			end
			e[k] = n
		end
	end
	if #parts == OLD_FIELD_COUNT then
		-- From a version before points: each gnome counts as 1 point.
		e.wp, e.pp = e.week * 4, e.prevWeek * 4
	end
	if #parts < PVP_FIELD_COUNT then
		-- From a version before Alliance kills: its gnomes are the only ones known.
		e.ak, e.aw = e.total, e.week
	end
	if #parts < HONOR_FIELD_COUNT then
		-- From a version before honorable kills: every gnome counts as honorable.
		e.hk, e.hw, e.ph = e.total, e.week, e.prevWeek or 0
	end
	-- From a version before commendations: none earned.
	e.cm, e.cf = e.cm or 0, e.cf or 0
	return e
end

-- Re-sign my own entry after any change.
function SG.seal(e)
	-- Gnomes counted before honorable kills existed are all honorable.
	e.hk = e.hk or e.total or 0
	e.hw = e.hw or e.week or 0
	e.ph = e.ph or e.prevWeek or 0
	local raw = SG.encode(e)
	if raw ~= e.raw then
		e.raw, e.sig = raw, SG.sign(SG.myName, raw)
	end
end

local function blankEntry()
	return { total = 0, week = 0, wa = 0, assists = 0, weekId = SG.weekId(), u = 0 }
end

-- Rebuild every stored entry from its signed string; drop anything that fails.
local function verifyStore()
	local players = SG.db.players
	for name, stored in pairs(players) do
		local e = SG.decode(name, stored.raw, stored.sig)
		if e then
			e.seen, e.bad = stored.seen, stored.bad
			players[name] = e
		elseif name == SG.myName then
			players[name] = blankEntry()
			SG.recovering = true
		else
			players[name] = nil
		end
	end
end

function SG.me()
	local players = SG.db.players
	local e = players[SG.myName]
	if not e then
		e = blankEntry()
		players[SG.myName] = e
	end
	SG.rollWeek(e)
	e.class = SG.myClass or e.class
	e.seen = SG.now()
	SG.seal(e)
	return e
end

-- The guild holds a copy of my numbers. Used after a reinstall, a new PC or a broken
-- file (SG.freshStart: my entry started blank this session and hasn't been sent yet),
-- or when playing the same character from two PCs.
function SG.adoptOwn(remote)
	local e = SG.db.players[SG.myName]
	SG.rollWeek(remote)
	if SG.freshStart and e then
		-- Keep any kills made since login on top of the guild's copy.
		remote.total = remote.total + (e.total or 0)
		remote.assists = remote.assists + (e.assists or 0)
		if remote.weekId == e.weekId then
			remote.week = remote.week + (e.week or 0)
			remote.wa = remote.wa + (e.wa or 0)
			remote.wp = (remote.wp or 0) + (e.wp or 0)
			remote.aw = (remote.aw or 0) + (e.aw or 0)
			remote.hw = (remote.hw or 0) + (e.hw or 0)
		end
		remote.ak = (remote.ak or 0) + (e.ak or 0)
		remote.hk = (remote.hk or 0) + (e.hk or 0)
		if (e.lastKill or 0) > (remote.lastKill or 0) then
			remote.lastKill, remote.lastVictim = e.lastKill, e.lastVictim
		end
		remote.u = math.max(remote.u or 0, e.u or 0)
		SG.freshStart = false
	elseif e and (remote.u or 0) <= (e.u or 0) then
		return false
	end
	if e then
		-- Commendations never go away: keep every one either copy has.
		remote.cm = ns.Awards.Union(remote.cm, e.cm)
		remote.cf = ns.Awards.Union(remote.cf, e.cf)
	end
	remote.seen = SG.now()
	SG.db.players[SG.myName] = remote
	SG.me()
	if SG.recovering then
		SG.print("Restored your numbers from the guild.")
		SG.recovering = false
	end
	return true
end

-- My first name when my full name has a surname ("Lih" for "Lih Zaddi"), else nil.
function SG.myFirstName()
	local first = SG.myName and SG.myName:match("^%S+")
	return first ~= SG.myName and first or nil
end

-- Merge numbers kept under my first name (before 0.14) into my full-name entry. Each
-- field takes the higher value, so merging the same copy again changes nothing.
-- Returns true if my numbers went up.
function SG.mergeLegacy(old)
	local e = SG.me()
	SG.rollWeek(old)
	local changed = false
	local function up(k, v)
		if (v or 0) > (e[k] or 0) then
			e[k] = v
			changed = true
		end
	end
	up("total", old.total)
	up("assists", old.assists)
	up("ak", old.ak)
	up("hk", old.hk)
	if old.weekId == e.weekId then
		up("week", old.week)
		up("wa", old.wa)
		up("wp", old.wp)
		up("aw", old.aw)
		up("hw", old.hw)
	end
	if old.prevWeekId and old.prevWeekId == e.weekId - 7 then
		if e.prevWeekId ~= old.prevWeekId then
			e.prevWeek, e.prevWeekId, e.pp = 0, old.prevWeekId, 0
		end
		up("prevWeek", old.prevWeek)
		up("pp", old.pp)
		up("ph", old.ph)
	end
	if (old.lastKill or 0) > (e.lastKill or 0) then
		e.lastKill, e.lastVictim = old.lastKill, old.lastVictim
	end
	if changed then
		e.u = math.max(SG.now(), e.u or 0)
		SG.freshStart = false -- my own copy is complete; don't add the guild's on top
		SG.seal(e)
	end
	return changed
end

-- My own numbers are never lower than my signed kill records in the company ledger.
function SG.recountOwn()
	local first = SG.myFirstName()
	local weekStart = SG.now() + secondsUntilReset() - 7 * 86400
	local c = { total = 0, week = 0, assists = 0, wa = 0, wp = 0, weekId = SG.weekId(), lastKill = 0 }
	for _, k in pairs(SG.db.kills or {}) do
		if k.killer == SG.myName or (first and k.killer == first) then
			c.total = c.total + 1
			if k.t >= weekStart then
				c.week = c.week + 1
				-- The ledger has no levels: count the least a kill can score (0.25), or a
				-- full point for kills made before points existed.
				c.wp = c.wp + (k.t < SG.POINTS_START and 4 or 1)
			end
			if k.t > c.lastKill then
				c.lastKill, c.lastVictim = k.t, k.victim
			end
		end
	end
	if c.total > 0 then
		c.ak, c.aw = c.total, c.week -- the ledger only holds gnomes: a lower bound
		c.hk, c.hw = c.total, c.week -- and no levels: counted as honorable
		return SG.mergeLegacy(c)
	end
	return false
end

-- Test kills never touch your numbers; their rows vanish on the next reload.
local function clearTestKills()
	local list = SG.db.recent[SG.myName]
	if list then
		for i = #list, 1, -1 do
			if list[i].test then
				table.remove(list, i)
			end
		end
	end
end

local function prune()
	local cutoff = SG.now() - PRUNE_DAYS * 86400
	for name, e in pairs(SG.db.players) do
		if name ~= SG.myName and (e.seen or 0) < cutoff and (e.total or 0) == 0 then
			SG.db.players[name] = nil
		end
	end
end

function SG.recordKill(info)
	local e = SG.me()
	local t = SG.now()
	if info.test then
		-- shown in the popup and My kills only
	elseif info.assist then
		e.assists = (e.assists or 0) + 1
		e.wa = (e.wa or 0) + 1
		e.u = t
	else
		info.honorable = SG.honorable(info.myLevel, info.level)
		if info.honorable then
			local before = SG.jobTitle(SG.myName, SG.honorCount(e))
			local after = SG.jobTitle(SG.myName, SG.honorCount(e) + 1)
			if after ~= before then
				info.promoted = after
			end
			e.hk = SG.honorCount(e) + 1
			e.hw = (e.hw or 0) + 1
		end
		e.total = (e.total or 0) + 1
		e.week = (e.week or 0) + 1
		info.points = info.points or 4
		e.wp = (e.wp or 0) + info.points
		e.ak = (e.ak or 0) + 1 -- a gnome is an Alliance kill too
		e.aw = (e.aw or 0) + 1
		e.lastKill = t
		e.lastVictim = info.victim
		e.u = t
	end
	SG.seal(e)

	local list = SG.db.recent[SG.myName] or {}
	SG.db.recent[SG.myName] = list
	table.insert(list, 1, { name = info.victim, realm = info.realm, zone = info.zone, t = t, assist = info.assist or nil, test = info.test or nil,
		pts = not info.assist and info.points or nil, lvl = info.level, myLvl = info.myLevel })
	while #list > RECENT_MAX do
		table.remove(list)
	end

	if not info.test and not info.assist then
		ns.Ledger.Record(info.victim, info.realm, info.zone)
	end
	ns.UI.Toast(e, info)
	if not info.test and not info.assist then
		ns.Awards.Check(info) -- after the kill popup
	end
	ns.UI.RefreshSoon()
	if not info.test then
		ns.Sync.Queue()
	end
end

-- Any other Alliance player killed by me or my pet: counted for the PvP tab only, quietly.
function SG.recordPvpKill()
	local e = SG.me()
	e.ak = (e.ak or 0) + 1
	e.aw = (e.aw or 0) + 1
	e.u = SG.now()
	SG.seal(e)
	ns.Awards.Check()
	ns.UI.RefreshSoon()
	ns.Sync.Queue()
end

-- Races that are only ever Horde. Any other race killed in the open world is counted as
-- an Alliance kill (the guild is Horde, so enemy players are Alliance).
local HORDE_RACES = { Orc = true, Scourge = true, Undead = true, Tauren = true, Troll = true,
	BloodElf = true, Goblin = true, Nightborne = true, HighmountainTauren = true,
	MagharOrc = true, ZandalariTroll = true, Vulpera = true }

---------------------------------------------------------------------------
-- Kill detection: PARTY_KILL(attackerGUID, targetGUID)
---------------------------------------------------------------------------

local GROUP_UNITS = {}
for i = 1, 4 do
	GROUP_UNITS[#GROUP_UNITS + 1] = "party" .. i
	GROUP_UNITS[#GROUP_UNITS + 1] = "partypet" .. i
end
for i = 1, 40 do
	GROUP_UNITS[#GROUP_UNITS + 1] = "raid" .. i
	GROUP_UNITS[#GROUP_UNITS + 1] = "raidpet" .. i
end

local recentTargets = {}
local pending = {}

-- What this session has seen, for /gnomes status and /gnomes killlog.
SG.diag = { events = 0, mine = 0, msgs = 0, peers = {}, killlog = {} }

-- Kill recorder: the last 20 kill-related signals, so we can see what the game sends.
local function logKill(fmt, ...)
	local ok, line = pcall(string.format, fmt, ...)
	local log = SG.diag.killlog
	log[#log + 1] = date("%H:%M:%S") .. "  " .. (ok and line or fmt)
	while #log > 20 do
		table.remove(log, 1)
	end
end

local function guidOf(unit)
	local ok, g = call(UnitGUID, unit)
	return ok and str(g) or nil
end

-- Enemy player levels seen recently (guid -> { level, t }), so a kill can be scored even
-- when the dead player is no longer on a nameplate or targeted.
local levels = {}
local LEVEL_MEMORY = 600

local function noteLevel(unit)
	local guid = guidOf(unit)
	if not guid or not guid:match("^Player%-") then
		return
	end
	local okE, enemy = call(UnitIsEnemy, "player", unit)
	if not okE or SG.secret(enemy) or enemy ~= true then
		return
	end
	local okL, level = call(UnitLevel, unit)
	level = okL and num(level)
	if level and level ~= 0 then
		local now = SG.now()
		if not levels[guid] then
			levels.n = (levels.n or 0) + 1
			if levels.n > 300 then -- forget players not seen for a while
				levels.n = 0
				for g, v in pairs(levels) do
					if g ~= "n" and now - v.t > LEVEL_MEMORY then
						levels[g] = nil
					end
				end
			end
		end
		local seen = levels[guid]
		if seen then
			seen.level, seen.t = level, now
		else
			levels[guid] = { level = level, t = now }
		end
	end
end
SG.noteLevel = noteLevel

-- The level of a player by GUID: from a unit showing them right now, else from memory.
local function levelOf(guid)
	local units = { "target", "mouseover", "focus" }
	local okT, token = call(UnitTokenFromGUID, guid)
	token = okT and str(token)
	if token then
		table.insert(units, 1, token)
	end
	for _, unit in ipairs(units) do
		if guidOf(unit) == guid then
			local okL, level = call(UnitLevel, unit)
			level = okL and num(level)
			if level and level ~= 0 then
				return level
			end
		end
	end
	local seen = levels[guid]
	if seen and SG.now() - seen.t < LEVEL_MEMORY then
		return seen.level
	end
	return nil
end

local function myLevel()
	local ok, level = call(UnitLevel, "player")
	return ok and num(level) or nil
end

local function attackerKind(attacker)
	SG.myGUID = SG.myGUID or guidOf("player")
	if attacker == SG.myGUID then
		return "me"
	end
	if attacker == guidOf("pet") then
		return "pet"
	end
	local ok, grouped = call(IsInGroup)
	if not (ok and grouped == true) then
		return nil
	end
	for _, unit in ipairs(GROUP_UNITS) do
		if guidOf(unit) == attacker then
			return "group"
		end
	end
	return nil
end

-- World PvP only: skip battlegrounds and arenas.
local function inWorld()
	local ok, _, kind = call(IsInInstance)
	kind = ok and str(kind)
	return not (kind == "pvp" or kind == "arena")
end

local function zoneName()
	local ok, z = call(GetZoneText)
	return ok and str(z) or nil
end

-- Returns true when resolved (gnome or not), false when the race is still unreadable.
local function resolve(p)
	local ok, _, class, _, race, _, name, realm = call(GetPlayerInfoByGUID, p.target)
	race = ok and str(race)
	if not race then
		return false
	end
	name, class = str(name), str(class)
	logKill("party kill by %s: %s (%s)", p.kind, tostring(name), race)
	if p.kind ~= "group" then
		SG.diag.last = { t = SG.now(), name = name or "?", race = race, counted = race == "Gnome" }
	end
	-- A contest running for this race or class? My killing blows (or my pet's) score in it.
	local contest, ckill
	if p.kind ~= "group" and not HORDE_RACES[race] then
		contest, ckill = ns.Contest.OnKill({ victim = name, race = race, class = class or "", level = p.level, myLevel = p.myLevel })
		if contest then
			logKill("contest kill: %s (%s %s)", tostring(name), race, tostring(class))
		end
	end
	if race == "Gnome" then
		local info = { victim = name, realm = str(realm), zone = p.zone, assist = p.kind == "group" }
		if not info.assist then
			info.level, info.myLevel = p.level, p.myLevel
			info.points = SG.killPoints(p.myLevel, p.level)
			logKill("points: %s (level %s vs your %s)", SG.points(info.points), tostring(p.level or "?"), tostring(p.myLevel or "?"))
		end
		info.contest = contest and ns.Contest.StandingLine(contest) -- under the kill popup
		SG.recordKill(info)
	elseif p.kind ~= "group" and not HORDE_RACES[race] then
		logKill("alliance kill counted: %s (%s)", tostring(name), race)
		SG.recordPvpKill()
		if contest then
			ns.Contest.KillNotice(contest, ckill)
		end
	end
	-- Recall Notices can name any player, gnome or not.
	ns.Bounty.OnKill(p.target, name, str(realm), p.zone, p.kind)
	return true
end

local function resolvePending()
	if #pending == 0 then
		return
	end
	local t = SG.now()
	for i = #pending, 1, -1 do
		local p = pending[i]
		if resolve(p) or t - p.t > PENDING_TTL then
			table.remove(pending, i)
		end
	end
end

local function onPartyKill(attacker, target)
	SG.diag.events = SG.diag.events + 1
	if SG.secret(attacker) or SG.secret(target) then
		SG.diag.secret = (SG.diag.secret or 0) + 1
		logKill("party kill: unreadable (combat restriction)")
		return
	end
	attacker, target = str(attacker), str(target)
	if not attacker or not target or not target:match("^Player%-") then
		return
	end
	local t = SG.now()
	if recentTargets[target] and t - recentTargets[target] < DEDUPE_SECONDS then
		return
	end
	local kind = attackerKind(attacker)
	if not kind or not inWorld() then
		return
	end
	if kind ~= "group" then
		SG.diag.mine = SG.diag.mine + 1
	end
	recentTargets[target] = t
	local p = { target = target, kind = kind, zone = zoneName(), t = t, level = levelOf(target), myLevel = myLevel() }
	if not resolve(p) then
		pending[#pending + 1] = p
	end
end

---------------------------------------------------------------------------
-- Helped kills. The game only reports kills by you, your pet or your group. A gnome
-- that dies near you while you're awarded honor for it counts as an assist, whoever
-- landed the blow: honor is the game's own proof that you took part.
---------------------------------------------------------------------------

local HELP_WINDOW = 6  -- seconds allowed between the death and your honor
local SETTLE = 1.5     -- wait so a party kill (killing blow, group assist) is credited first
local DEATH_KEEP = 15  -- deaths older than this can't be matched to honor any more
local TARGET_MEMORY = 30
local deaths = {}      -- recent player deaths near you
local lastHonor = 0
local lastGnomeTarget  -- { name, guid, t }: fallback when the death is unreadable
local helped = {}      -- guid or name -> time credited

-- Already credited as a killing blow or group assist?
local function claimed(guid)
	return guid ~= nil and recentTargets[guid] ~= nil and SG.now() - recentTargets[guid] < 60
end

local function matchHelped()
	if not inWorld() then
		return
	end
	local now = SG.now()
	if now - lastHonor > HELP_WINDOW + SETTLE then
		return
	end
	for i = #deaths, 1, -1 do
		local d = deaths[i]
		if now - d.t > DEATH_KEEP then
			table.remove(deaths, i)
		elseif not d.done and math.abs(lastHonor - d.t) <= HELP_WINDOW then
			local name, guid, race = d.name, d.guid, d.race
			if d.secret then
				-- Unreadable death: credit the gnome you're targeting, but only if it's dead.
				local g = lastGnomeTarget
				local okD, dead = call(UnitIsDeadOrGhost, "target")
				if g and now - g.t < TARGET_MEMORY and guidOf("target") == g.guid
					and okD and not SG.secret(dead) and dead == true then
					name, guid, race = g.name, g.guid, "Gnome"
				end
			end
			if race == "Gnome" and name then
				d.done = true
				local key = guid or name
				if claimed(guid) then
					logKill("helped: %s already credited", name)
				elseif not (helped[key] and now - helped[key] < 60) then
					helped[key] = now
					if guid then
						recentTargets[guid] = now
					end
					logKill("helped: assist credited for %s%s", name, d.secret and " (from your target)" or "")
					SG.recordKill({ victim = name, zone = zoneName(), assist = true })
				end
			end
		end
	end
end

local function onUnitDied(guid)
	local now = SG.now()
	for i = #deaths, 1, -1 do
		if now - deaths[i].t > DEATH_KEEP then
			table.remove(deaths, i)
		end
	end
	if SG.secret(guid) then
		deaths[#deaths + 1] = { t = now, secret = true }
		logKill("death: unreadable unit (combat restriction)")
	else
		guid = str(guid)
		if not guid or not guid:match("^Player%-") then
			return
		end
		local ok, _, _, _, race, _, name = call(GetPlayerInfoByGUID, guid)
		race, name = ok and str(race) or nil, ok and str(name) or nil
		deaths[#deaths + 1] = { t = now, guid = guid, race = race, name = name }
		logKill("death: %s (%s)", tostring(name), tostring(race))
	end
	-- Honor that came first is matched here; honor that comes later matches on arrival.
	-- (Saves a timer for every mob that dies in a dungeon.)
	if now - lastHonor <= HELP_WINDOW then
		C_Timer.After(SETTLE, matchHelped)
	end
end

local function onHonor(event, text)
	text = str(text)
	-- System and currency messages are only honor if they say so.
	if (event == "CHAT_MSG_SYSTEM" or event == "CHAT_MSG_CURRENCY") and not (text and text:lower():find("honor", 1, true)) then
		return
	end
	lastHonor = SG.now()
	logKill("honor (%s): %s", event, text and text:sub(1, 70) or "")
	C_Timer.After(SETTLE, matchHelped)
end

-- Remember the last enemy gnome you targeted, for deaths the game won't name.
local function onTargetChanged()
	local okP, isPlayer = call(UnitIsPlayer, "target")
	if not okP or SG.secret(isPlayer) or isPlayer ~= true then
		return
	end
	local okE, enemy = call(UnitIsEnemy, "player", "target")
	if not okE or SG.secret(enemy) or enemy ~= true then
		return
	end
	local okR, _, race = call(UnitRace, "target")
	if not okR or str(race) ~= "Gnome" then
		return
	end
	local name = SG.unitFullName("target")
	if name then
		lastGnomeTarget = { name = name, guid = guidOf("target"), t = SG.now() }
	end
end

---------------------------------------------------------------------------
-- Slash command
---------------------------------------------------------------------------

-- Weekly: by points, then gnomes, then assists. Lifetime: by gnomes, then assists.
function SG.ranked(mode)
	local cur = SG.weekId()
	local rows = {}
	for name, e in pairs(SG.db.players) do
		local kills, assists, points
		if mode == "week" then
			kills, assists, points = SG.weekCounts(e, cur)
		elseif mode == "pvp" then
			-- PvP tab: Alliance kills this week ("kills"), then lifetime ("assists" column).
			kills, assists = SG.pvpCounts(e, cur)
			points = 0
		else
			kills, assists, points = e.total or 0, e.assists or 0, 0
		end
		if kills > 0 or assists > 0 or name == SG.myName then
			rows[#rows + 1] = { name = name, kills = kills, assists = assists, points = points, e = e }
		end
	end
	table.sort(rows, function(a, b)
		if a.points ~= b.points then
			return a.points > b.points
		end
		if a.kills ~= b.kills then
			return a.kills > b.kills
		end
		if a.assists ~= b.assists then
			return a.assists > b.assists
		end
		return a.name < b.name
	end)
	return rows
end

-- Most points last week (gnomes break a tie). Returns the name, their points as text,
-- their points in quarters and their gnome count.
-- The guild master (CEO): runs the company and pays it, so is never paid or Employee of the Week.
function SG.isCEO(name)
	return name ~= nil and SG.guildMaster ~= nil and SG.sameName(name, SG.guildMaster)
end

-- Last week's top scorer among the employees (the CEO doesn't count).
function SG.lastWeekWinner()
	local cur, best, bestP, bestN = SG.weekId(), nil, 0, 0
	for name, e in pairs(SG.db.players) do
		local p, n = SG.lastWeekPoints(e, cur), SG.lastWeekCount(e, cur)
		if SG.isCEO(name) then
			p = 0
		end
		if p > bestP or (p == bestP and p > 0 and (n > bestN or (n == bestN and best and name < best))) then
			best, bestP, bestN = name, p, n
		end
	end
	return best, SG.points(bestP), bestP, bestN
end

-- The same winner's name, remembered for a few seconds: unit tooltips ask on every hover.
local winnerCache = {}
function SG.recentWinner()
	local now = GetTime()
	if not winnerCache.at or now - winnerCache.at > 5 then
		winnerCache.at, winnerCache.name = now, SG.lastWeekWinner()
	end
	return winnerCache.name
end

---------------------------------------------------------------------------
-- Job titles and salaries, by lifetime honorable gnomes. CEO belongs to the guild
-- master and can't be earned. Salary is in copper per week worked (see Payroll.lua).
---------------------------------------------------------------------------

SG.TITLES = {
	{ 0, "Unpaid Intern", 0 },
	{ 1, "Lab Assistant", 0 },
	{ 5, "Test Subject Handler", 1000 },  -- 10s
	{ 10, "Field Harvester", 2500 },      -- 25s
	{ 25, "Pharmacist", 5000 },           -- 50s
	{ 50, "Senior Chemist", 7500 },       -- 75s
	{ 75, "Lab Supervisor", 10000 },      -- 1g
	{ 100, "Head of R&D", 15000 },        -- 1.5g
	{ 150, "Regional Director", 20000 },  -- 2g
	{ 250, "Chief Medical Officer", 30000 }, -- 3g
}

-- A gnome is honorable unless it was grey to you (the game's own rule). An unknown
-- level counts as honorable: a missed level is the addon's fault, not yours.
-- Level -1 means "??": far above you.
function SG.grayLevel(lvl)
	if lvl <= 5 then
		return 0
	elseif lvl <= 39 then
		return lvl - 5 - math.floor(lvl / 10)
	elseif lvl <= 60 then
		return lvl - 1 - math.floor(lvl / 5)
	end
	return lvl - 9
end

function SG.honorable(mine, theirs)
	if not mine or not theirs or mine <= 0 or theirs < 0 then
		return true
	end
	return theirs > SG.grayLevel(mine)
end

-- Lifetime honorable gnomes (entries without the count: every gnome).
function SG.honorCount(e)
	return e and (e.hk or e.total) or 0
end

-- Honorable gnomes in the week before `cur`.
function SG.lastWeekHonor(e, cur)
	local lw = cur - 7
	if e.weekId == lw then
		return e.hw or e.week or 0
	elseif e.prevWeekId == lw then
		return e.ph or e.prevWeek or 0
	end
	return 0
end

-- Returns title, next title (or nil), honorable gnomes still needed for it, weekly
-- salary in copper, and the next title's salary.
function SG.jobTitle(name, honor)
	if name and SG.guildMaster and SG.sameName(name, SG.guildMaster) then
		return "CEO", nil, nil, 0, nil
	end
	honor = honor or 0
	local title, nextTitle, need, pay, nextPay = SG.TITLES[1][2], nil, nil, 0, nil
	for i, t in ipairs(SG.TITLES) do
		if honor >= t[1] then
			title, pay = t[2], t[3]
			local n = SG.TITLES[i + 1]
			nextTitle, need, nextPay = n and n[2], n and (n[1] - honor), n and n[3]
		end
	end
	return title, nextTitle, need, SG.salary(pay), SG.salary(nextPay)
end

-- Whether this company pays salaries at all (a rule its guild master sets; see Payroll.lua).
function SG.paysSalaries()
	return not ns.Company or ns.Company.Get().payroll == 1
end

-- A title's salary as this company pays it: nothing without a payroll, otherwise the
-- ladder's amount scaled by the company's pay scale, in whole silver.
function SG.salary(base)
	if not base then
		return nil
	elseif not SG.paysSalaries() then
		return 0
	end
	local scale = ns.Company and ns.Company.Get().scale or 100
	return math.floor(base * scale / 100 / 100) * 100
end

-- The ladder as text lines: { left, right, isMine } per title, mine marked. Without a
-- payroll, the right column is empty.
function SG.ladderLines()
	local honor = SG.honorCount(SG.db.players[SG.myName])
	local mine = SG.jobTitle(SG.myName, honor)
	local pays = SG.paysSalaries()
	local out = {}
	for _, t in ipairs(SG.TITLES) do
		local pay = SG.salary(t[3])
		out[#out + 1] = { ("%d  %s"):format(t[1], t[2]), pays and (pay > 0 and (SG.money(pay) .. " a week") or "unpaid") or "", t[2] == mine }
	end
	return out, honor, mine
end

-- "1g 50s", "25s", "-"
function SG.money(copper)
	copper = math.floor(copper or 0)
	if copper <= 0 then
		return "-"
	end
	local g, s, c = math.floor(copper / 10000), math.floor(copper % 10000 / 100), copper % 100
	local out = {}
	if g > 0 then out[#out + 1] = g .. "g" end
	if s > 0 then out[#out + 1] = s .. "s" end
	if c > 0 and g == 0 then out[#out + 1] = c .. "c" end
	return table.concat(out, " ")
end

-- An amount of money typed as text, in copper: "50", "50g", "50 gold", "1g 50s", "75s",
-- "2,500g". A bare number is gold. nil when the text isn't an amount ("a hug").
function SG.parseMoney(s)
	s = tostring(s or ""):lower():gsub(",", ""):gsub("^%s+", ""):gsub("%s+$", "")
	if s == "" then
		return nil
	end
	local n = tonumber(s)
	if n then
		return n >= 0 and math.floor(n * 10000 + 0.5) or nil
	end
	local UNITS = { g = 10000, gold = 10000, s = 100, silver = 100, c = 1, copper = 1 }
	local total, found = 0, false
	for amount, unit in s:gmatch("(%d+%.?%d*)%s*(%a+)") do
		if not UNITS[unit] then
			return nil
		end
		total, found = total + math.floor(tonumber(amount) * UNITS[unit] + 0.5), true
	end
	if not found or s:gsub("%d+%.?%d*%s*%a+", ""):match("%S") then
		return nil -- something other than amounts and units
	end
	return total
end

-- A spy reward for display: the game's coin icons for an amount ("5" and a gold coin),
-- the text itself for anything else (old free-text rewards, "Bragging rights"). Drawn
-- here rather than with GetCoinTextureString, which WoW Forever doesn't have.
local COINS = {
	{ 10000, "Interface\\MoneyFrame\\UI-GoldIcon" },
	{ 100, "Interface\\MoneyFrame\\UI-SilverIcon" },
	{ 1, "Interface\\MoneyFrame\\UI-CopperIcon" },
}
function SG.rewardText(s, size)
	local copper = SG.parseMoney(s)
	if not copper or copper <= 0 then
		return s or ""
	end
	return SG.coinText(copper, size)
end

-- An amount in copper with the game's coin icons: "5" and a gold coin, "25" and a silver one.
function SG.coinText(copper, size)
	copper = math.max(0, math.floor(copper or 0))
	size = size or 12
	local out = {}
	for _, coin in ipairs(COINS) do
		local n = math.floor(copper / coin[1])
		copper = copper % coin[1]
		if n > 0 then
			out[#out + 1] = ("%d|T%s:%d:%d:2:0|t"):format(n, coin[2], size, size)
		end
	end
	return table.concat(out, " ")
end

-- Last week's winner is this week's Employee of the Week.
function SG.isEmployeeOfWeek(name)
	local winner = SG.lastWeekWinner()
	return winner ~= nil and winner == name
end

-- A guild member's rank index under any spelling of their name that SG.sameName
-- accepts (exact, other case, first name only), or nil. Lookups, not a roster loop:
-- unit tooltips ask this for every player hovered.
function SG.rosterRank(name)
	local roster, idx = SG.roster, SG.rosterIndex
	if not roster or name == nil then
		return nil
	end
	local r = roster[name]
	if r ~= nil then
		return r
	end
	local full = idx and SG.fullName(name)
	if not full then
		return nil
	end
	local low = full:lower()
	r = idx.lower[low]
	if r ~= nil then
		return r
	end
	if low:find(" ", 1, true) then
		return idx.bare[low:match("^%S+")] -- the roster has only their first name
	end
	return idx.first[low] -- only a first name was given
end

local rosterAt, rosterBooked = 0, false
local ROSTER_GAP = 10 -- seconds between roster reads

-- Guild roster: rank index per member (0 = guild master). Used for CEO and officer checks.
local function scanRoster()
	local ok, n = call(GetNumGuildMembers)
	n = ok and num(n)
	if not n or n == 0 then
		return
	end
	rosterAt = GetTime()
	local roster, online, active, alts, levels = {}, {}, {}, {}, {}
	local index = { lower = {}, first = {}, bare = {} }
	-- An alt by its guild rank ("Alt", "Alts") or public note ("Zazzin's alt"); not "Alterac".
	local function looksAlt(s)
		s = SG.str(s)
		return s ~= nil and (" " .. s:lower() .. " "):find("[^%a]alts?[^%a]") ~= nil
	end
	local lastOnline = GetGuildRosterLastOnline
	for i = 1, n do
		local ok2, name, rankName, rankIndex, level, _, _, note, _, isOnline = call(GetGuildRosterInfo, i)
		local full = ok2 and SG.fullName(name)
		rankIndex = ok2 and num(rankIndex)
		if full and rankIndex then
			roster[full] = rankIndex
			levels[full] = num(level) -- the recruiting race counts recruits from a level on
			local low = full:lower()
			index.lower[low] = rankIndex
			local first = low:match("^%S+")
			if index.first[first] == nil then
				index.first[first] = rankIndex
			end
			if first == low then
				index.bare[low] = rankIndex
			end
			online[full] = isOnline and true or nil
			if rankIndex == 0 then
				SG.guildMaster = full
			end
			-- Played in the last 7 days (online now counts).
			if isOnline then
				active[full] = true
			elseif lastOnline then
				local ok3, years, months, days = call(lastOnline, i)
				if ok3 and (num(years) or 0) == 0 and (num(months) or 0) == 0 and (num(days) or 99) < 7 then
					active[full] = true
				end
			end
			if looksAlt(rankName) or looksAlt(note) then
				alts[full] = true
			end
		end
	end
	SG.roster = roster
	SG.rosterIndex = index
	SG.rosterOnline = online
	SG.rosterActive = lastOnline and active or nil -- nil: this client can't tell who played lately
	SG.rosterAlts = alts
	SG.rosterLevel = levels
	ns.Bounty.OnRoster()
	if ns.Hiring then
		ns.Hiring.OnRoster() -- new names: who invited them (the recruiting race)
	end
end

-- GUILD_ROSTER_UPDATE can come every few seconds (the guild window and other addons ask
-- for the roster, and every logon and logoff sends one). Read it at most every 10 seconds.
local function rosterChanged()
	if rosterBooked then
		return
	end
	rosterBooked = true
	C_Timer.After(math.max(0, rosterAt + ROSTER_GAP - GetTime()), function()
		rosterBooked = false
		scanRoster()
	end)
end

-- Shown once at login, after guildmates' numbers have had time to sync:
-- this week's top 3, your own place if you're outside it, and the Employee of the Week.
function SG.loginStandings()
	if SG.db.settings.loginStandings == false then
		return
	end
	local rows = SG.ranked("week")
	local top, myRank, mine = {}, nil, nil
	for i, r in ipairs(rows) do
		if r.kills > 0 and #top < 3 then
			top[#top + 1] = ("%d. %s %s"):format(i, SG.shortName(r.name), SG.points(r.points))
		end
		if r.name == SG.myName then
			myRank, mine = i, r
		end
	end
	local gold = "|cffffd14d"
	if #top == 0 then
		SG.print("No gnomes harvested yet this week. First one sets the pace.")
	else
		SG.print("This week's top harvesters (points): " .. gold .. table.concat(top, "  ·  ") .. "|r")
		if myRank and myRank > 3 and mine.kills > 0 then
			print(("  You: #%d with %s points."):format(myRank, SG.points(mine.points)))
		end
	end
	local champ, pts = SG.lastWeekWinner()
	if champ then
		print(("  Employee of the Week: %s%s|r (%s points last week)"):format(gold, SG.shortName(champ), pts))
	end
end

local function printBoard()
	local rows = SG.ranked("week")
	SG.print("This week (points · gnomes):")
	local shown = 0
	for i, r in ipairs(rows) do
		if i > 10 or r.kills == 0 then
			break
		end
		print(("  %d. %s  %s · %d"):format(i, SG.shortName(r.name), SG.points(r.points), r.kills))
		shown = shown + 1
	end
	if shown == 0 then
		print("  No gnomes yet this week.")
	end
end

local HELP = {
	"/gnomes  open the Production Report",
	"/gnomes stats  your job title and numbers",
	"/gnomes status  is it working? kills seen, guildmates heard, version",
	"/gnomes board  this week's top 10 in chat",
	"/gnomes standings  the login message: top 3 and Employee of the Week",
	"/gnomes prize <gold>  officers: the weekly Employee of the Week bonus (0 for none)",
	"/gnomes paid  CEO: mark the latest bonus as paid (thanks them in guild chat)",
	"/gnomes ranks  every job title, the gnomes it takes and its weekly salary",
	"/gnomes commendations  your commendations and how close you are to the next ones",
	"/gnomes welcome  the short how-it-works page again",
	"/gnomes payroll  last week's salaries: who earned what (open to everyone)",
	"/gnomes payroll paid  CEO: mark last week's payroll as paid (employees get a popup)",
	"/gnomes payroll cap <gold>  CEO: the most payroll may cost in a week (0 for no cap)",
	"/gnomes company  the company rules; the CEO changes them: officers 3, payroll on/off, scale 50, cap 25, announce on/off",
	"/gnomes hiring  the officers' recruiting race (Report tab, Hiring)",
	"/gnomes hiring goal <recruits> <gold>  CEO: add a goal, like 10 100 (first to 10 recruits wins 100g); the first one starts the race",
	"/gnomes hiring remove <recruits>  CEO: remove a goal nobody has won",
	"/gnomes hiring start <days>  CEO: count officers' invites from that many days back (0-14), until a goal is won",
	"/gnomes hiring approve | strike <name>  CEO: count a recruit after their 7 days, or strike one (an alt, not a real recruit)",
	"/gnomes hiring paid  CEO: mark the latest recruiting prize as paid",
	"/gnomes hiring level <level>  CEO: recruits count once they reach this level (20 unless set; 1 for any level)",
	"/gnomes contest  the contest that's on (its standings); the CEO: the form to start one",
	"/gnomes contest new  CEO: the form to start one (targets, time, prize)",
	"/gnomes contest end  CEO: end the running contest now (or call off one that hasn't started)",
	"/gnomes contest paid  CEO: mark the latest contest prize as paid",
	"/gnomes quota  the company quota: where it stands this week, and who chipped in (last: last week's)",
	"/gnomes quota <gnomes> <gold>  CEO: set the weekly quota and its bonus, like 50 50; it repeats every week (off stops it, paid marks last week's bonus paid)",
	"/gnomes hunt  officers and the CEO: the form to call a hunt (where, when, how long; end: end or call off yours); everyone: the Report page, where JOIN asks for an invite",
	"/gnomes survey  the staff survey: vote on what R&D builds next",
	"/gnomes news  the company bulletin: what the last update changed and what to do",
	"/gnomes spies  list suspected corporate spies",
	"/gnomes spy <full name> [gold]  officers: report a corporate spy, e.g. Legs Dogman 50g (or target the player)",
	"/gnomes spy cancel <name>  officers: withdraw your report",
	"/gnomes spy paid <name>  CEO: mark an eliminated spy's reward as paid",
	"/gnomes who  officers: who in the guild has the addon (and which version), and who doesn't yet",
	"/gnomes toast  turn the kill popup on or off",
	"/gnomes minimap  hide or show the minimap button",
	"/gnomes gank  gank mode: call out gnomes you see and list them; click a name to target it",
	"/gnomes settings  window size, background opacity and switches",
	"/gnomes help  this list, and the Commands view in the window",
	"/gnomes crest  show the guild crest large, with its colours (for screenshots)",
	"/gnomes crest on | off  try the live guild crest instead of the logo file, or switch back",
	"/gnomes tipdebug  print what the tooltip hook sees for the next 5 players you hover",
	"/gnomes killlog  the last 20 kill signals (deaths near you, honor, party kills)",
	"/gnomes version  your version, and whether a newer one is out",
	"/gnomes sync  ask the guild for fresh numbers",
	"/gnomes test  show a fake kill (doesn't change your numbers)",
	"/gnomes test promo  show a fake promotion",
	"/gnomes test gank  show a fake spotted gnome",
	"/gnomes test commendation  show a fake commendation popup",
	"/gnomes test eotw  show the weekly Employee of the Week guild chat line (not posted)",
	"/gnomes test hiring  what the recruiting race reads from the guild log, and a New hire popup (nothing is sent)",
	"/gnomes test contest  show a fake contest kill popup",
	"/gnomes test news  show the update toast for the latest bulletin (nothing is marked seen)",
	"/gnomes check  self-test the anti-tamper signing",
}

SLASH_SMOKINGGNOMES1 = "/gnomes"
SLASH_SMOKINGGNOMES2 = "/sg"
SlashCmdList.SMOKINGGNOMES = function(msg)
	local cmd = (msg or ""):lower():match("^%s*(%S*)")
	if cmd == "" then
		ns.UI.Toggle()
	elseif cmd == "stats" then
		local e = SG.me()
		local title, nextTitle, need, pay, nextPay = SG.jobTitle(SG.myName, SG.honorCount(e))
		SG.print(("%s. %d this week (%s points), %d lifetime (%d honorable), %d assists. Last harvest %s."):format(title, e.week, SG.points(e.wp), e.total, SG.honorCount(e), e.assists or 0, SG.ago(e.lastKill)))
		if pay > 0 then
			SG.print(("Salary: %s for every week you harvest an honorable gnome."):format(SG.money(pay)))
		end
		if nextTitle then
			SG.print(("%d more honorable gnome%s to %s%s."):format(need, need == 1 and "" or "s", nextTitle,
				SG.paysSalaries() and (" (" .. SG.money(nextPay) .. " a week)") or ""))
		end
	elseif cmd == "board" then
		printBoard()
	elseif cmd == "standings" then
		local was = SG.db.settings.loginStandings
		SG.db.settings.loginStandings = true
		SG.loginStandings()
		SG.db.settings.loginStandings = was
	elseif cmd == "toast" then
		SG.db.settings.toast = not SG.db.settings.toast
		SG.print("Kill popup " .. (SG.db.settings.toast and "on." or "off."))
	elseif cmd == "crest" then
		local arg = (msg or ""):lower():match("^%s*%S+%s+(%S+)")
		if arg == "off" or arg == "on" then
			SG.db.settings.crest = arg == "on"
			ns.UI.RefreshCrests()
			SG.print(arg == "off" and "Using the logo file instead of the live guild crest."
				or "Using the live guild crest (falls back to the logo file if the game doesn't provide it).")
		else
			ns.UI.ShowCrestSheet()
		end
	elseif cmd == "status" then
		local d = SG.diag
		SG.print(("Version %s. You are %s."):format(SG.RELEASE, tostring(SG.myName)))
		-- Where the name comes from, in case a surname goes missing.
		local okN, n1, n2 = call(UnitName, "player")
		local okI, _, _, _, _, _, gName = call(GetPlayerInfoByGUID, SG.myGUID or "")
		print(("  Name sources: UnitName = %s / %s, by GUID = %s"):format(
			tostring(okN and str(n1)), tostring(okN and str(n2)), tostring(okI and str(gName))))
		-- Guildmates running the addon, heard from this session.
		local peers = {}
		for name in pairs(d.peers) do
			peers[#peers + 1] = SG.shortName(name)
		end
		table.sort(peers)
		if #peers > 0 then
			print(("  Guildmates with the addon heard this session: %d (%s)"):format(#peers, table.concat(peers, ", ")))
		else
			print("  No guildmates with the addon heard from this session. Only members who install it appear on the board.")
		end
		local known = 0
		for name, e in pairs(SG.db.players) do
			if name ~= SG.myName and ((e.total or 0) > 0 or (e.assists or 0) > 0) then
				known = known + 1
			end
		end
		print(("  Guildmates on the board: %d"):format(known))
		-- Kill detection.
		print(("  Player kills seen this session: %d by you or your pet, %d kill events in total."):format(d.mine, d.events))
		if d.last then
			print(("  Last: %s (%s), %s, %s."):format(d.last.name, d.last.race, SG.ago(d.last.t),
				d.last.counted and "counted" or "not a gnome, not counted"))
		elseif d.events == 0 then
			print("  No kill events yet. Kill any enemy player in the open world and run this again: the count should go up.")
		end
		if (d.secret or 0) > 0 then
			print(("  %d kill event(s) were unreadable (combat restriction)."):format(d.secret))
		end
	elseif cmd == "killlog" then
		local log = SG.diag.killlog
		if #log == 0 then
			SG.print("Kill log is empty. It records deaths near you, honor awards and party kills from this session.")
		else
			SG.print(("Last %d kill signals this session:"):format(#log))
			for _, line in ipairs(log) do
				print("  " .. line)
			end
		end
	elseif cmd == "tipdebug" then
		ns.UI.TipDebug()
	elseif cmd == "version" then
		SG.print(("You have %s.%s"):format(SG.RELEASE,
			SG.latestRelease and SG.newer(SG.latestRelease, SG.RELEASE) and (" " .. SG.latestRelease .. " is out.") or ""))
	elseif cmd == "prize" or cmd == "bonus" then
		local ok, text = ns.Hall.SetPrize((msg or ""):match("^%s*%S+%s+(%S+)"))
		SG.print(text)
	elseif cmd == "company" or cmd == "rules" then
		-- /gnomes company: the guild master's rules. The CEO changes one at a time:
		-- officers 1-10 | payroll on/off | scale 10-500 | cap <gold> | announce on/off
		local key, val = (msg or ""):lower():match("^%s*%S+%s+(%S+)%s*(%S*)")
		local function show()
			local lines = ns.Company.Describe()
			SG.print(lines[1])
			for i = 2, #lines do
				print(lines[i])
			end
		end
		if not key then
			show()
			if SG.isCEO(SG.myName) then
				print("  Change one: /gnomes company officers 3, payroll on, scale 50, cap 25 or announce off")
			end
			return
		end
		local value
		if key == "payroll" or key == "announce" then
			value = (val == "on" and 1) or (val == "off" and 0) or nil
		elseif key == "officers" or key == "scale" or key == "cap" then
			value = tonumber((val:gsub("[%%g]$", "")))
			value = value and math.floor(value)
			local lo, hi = 1, 10
			if key == "scale" then
				lo, hi = 10, 500
			elseif key == "cap" then
				lo, hi = 0, 100000
			end
			if value and (value < lo or value > hi) then
				value = nil
			end
		end
		if value == nil then
			SG.print("Usage: /gnomes company officers 1-10 | payroll on/off | scale 10-500 (percent of the salaries) | cap <gold a week, 0 = none> | announce on/off")
			return
		end
		local ok, err = ns.Company.Set(key, value)
		if not ok then
			SG.print(err)
			return
		end
		show()
	elseif cmd == "payroll" or cmd == "salary" or cmd == "salaries" then
		local arg, val = (msg or ""):lower():match("^%s*%S+%s+(%S+)%s*(%S*)")
		if arg == "paid" then
			local _, text = ns.Payroll.MarkPaid()
			SG.print(text)
		elseif arg == "cap" then
			local _, text = ns.Payroll.SetCap(val)
			SG.print(text)
		else
			ns.UI.ShowView("payroll", true)
		end
	elseif cmd == "paid" then
		local ok, text = ns.Hall.MarkPaid()
		SG.print(text)
	elseif cmd == "hiring" or cmd == "hire" or cmd == "hr" or cmd == "recruiting" then
		-- The officers' recruiting race. Everyone: the board. The CEO: goals, start, verdicts, prizes.
		local rest = (msg or ""):match("^%s*%S+%s*(.-)%s*$") or ""
		local sub, arg = rest:match("^(%S*)%s*(.*)$")
		sub = (sub or ""):lower()
		local H, ok, text = ns.Hiring, nil, nil
		if sub == "goal" then
			local n, gold = arg:match("^(%d+)%s+(%d+)")
			ok, text = H.SetGoal(n, gold)
		elseif sub == "remove" then
			ok, text = H.RemoveGoal(arg:match("^(%d+)"))
		elseif sub == "start" then
			ok, text = H.SetStart(arg:match("^(%d+)") or (arg == "" and 0) or -1)
		elseif sub == "approve" or sub == "strike" then
			if arg == "" then
				ok, text = false, ("Usage: /gnomes hiring %s <name>"):format(sub)
			elseif sub == "approve" then
				ok, text = H.Approve(arg)
			else
				ok, text = H.Strike(arg)
			end
		elseif sub == "paid" then
			ok, text = H.MarkPaid()
		elseif sub == "level" then
			ok, text = H.SetLevel(arg:match("^(%d+)"))
		else
			ns.UI.ShowView("hiring", true)
			return
		end
		SG.print(text)
	elseif cmd == "survey" or cmd == "vote" or cmd == "poll" then
		ns.UI.ShowSurvey()
	elseif cmd == "news" or cmd == "bulletin" or cmd == "whatsnew" or cmd == "changes" then
		-- The latest bulletin again, with this character's to-do list.
		local role = ns.News.Role() or "staff"
		ns.UI.ShowNews((ns.News.Build(role, nil)), role)
	elseif cmd == "contest" or cmd == "contests" then
		-- The guild master's contests. Everyone: the board. The CEO: end one early, mark a prize paid.
		local sub = ((msg or ""):match("^%s*%S+%s+(%S+)") or ""):lower()
		local ok, text
		if sub == "new" then
			ns.UI.ContestForm()
			return
		elseif sub == "end" or sub == "stop" or sub == "cancel" then
			ok, text = ns.Contest.End()
		elseif sub == "paid" then
			ok, text = ns.Contest.MarkPaid()
		else
			ns.UI.ShowView("contest", true) -- the one that's on, or "No contest on" (the CEO: NEW CONTEST)
			return
		end
		SG.print(text)
	elseif cmd == "quota" then
		-- The company quota. Everyone: where it stands. The CEO: set it, turn it off, mark paid.
		local args = ((msg or ""):match("^%s*%S+%s*(.*)$") or ""):lower()
		local a, b = args:match("^(%d+)%s*g?%s*(%d*)")
		local ok, text
		if a then
			ok, text = ns.Quota.Set(tonumber(a), tonumber(b) or 0)
		elseif args == "off" or args == "stop" then
			ok, text = ns.Quota.Off()
		elseif args == "paid" then
			ok, text = ns.Quota.MarkPaid()
		else
			for _, line in ipairs(ns.Quota.StatusLines(args == "last")) do
				SG.print(line)
			end
			return
		end
		SG.print(text)
	elseif cmd == "hunt" or cmd == "hunts" then
		-- Hunts, on the Report page's band. Officers and the CEO: call one where you are (or end
		-- yours). Everyone: the page, where JOIN asks for an invite.
		local sub = ((msg or ""):match("^%s*%S+%s+(%S+)") or ""):lower()
		if sub == "end" or sub == "stop" then
			local _, text = ns.Hunt.End()
			SG.print(text)
		elseif sub == "" and cmd == "hunt" and (SG.isCEO(SG.myName) or SG.IsOfficer(SG.myName) == true)
			and not ns.Hunt.Current() then
			ns.UI.ShowView("huntform", true) -- where, when, how long
			return
		elseif not ns.Hunt.Current() then
			for _, line in ipairs(ns.Hunt.StatusLines()) do
				SG.print(line)
			end
		end
		ns.UI.ShowView("week", true)
	elseif cmd == "who" then
		-- Guild master, officers and dev builds: who has the addon, and who doesn't yet.
		local officer = SG.IsOfficer(SG.myName)
		if SG.RELEASE == "dev" or officer then
			ns.Sync.Who()
		elseif officer == nil then
			SG.print("The guild roster hasn't loaded yet. Try again in a moment.")
		else
			SG.print("Only the guild master and officers can use /gnomes who.")
		end
	elseif cmd == "sync" then
		ns.Sync.Hello()
		SG.print("Asked the guild for numbers.")
	elseif cmd == "recall" or cmd == "spy" then
		-- /gnomes recall <name> [reward]   /gnomes recall cancel <name>   (name defaults to your target)
		local rest = (msg or ""):match("^%s*%S+%s*(.*)$") or ""
		local cancel = rest:lower():match("^cancel%s") ~= nil or rest:lower() == "cancel"
		local paid = rest:lower():match("^paid%s") ~= nil or rest:lower() == "paid" -- /gnomes spy paid <name>
		if cancel or paid then
			rest = rest:gsub("^%S+%s*", "")
		end
		-- Name: one word, or two if the second is capitalised like a surname ("Legs Dogman").
		-- The reward is the rest, so it should start with a number or a lower-case word.
		local name, reward = rest:match("^(%S+)%s*(.*)$")
		if name and reward then
			local surname, after = reward:match("^(%u[%l']+)%s*(.*)$")
			if surname then
				name, reward = name .. " " .. surname, after
			end
		end
		local fromTarget = false
		if not name then
			local okT, isPlayer = call(UnitIsPlayer, "target")
			if okT and not SG.secret(isPlayer) and isPlayer == true then
				name, fromTarget = SG.unitFullName("target"), true
			end
		end
		if not name then
			SG.print("Usage: /gnomes spy <full name> [gold], like /gnomes spy Legs Dogman 50g, or target the player first.")
			return
		end
		local ok, err
		if cancel then
			ok, err = ns.Bounty.Cancel(name)
		elseif paid then
			ok, err = ns.Bounty.MarkPaidFor(name)
		else
			ok, err = ns.Bounty.Post(name, reward, fromTarget)
		end
		if not ok or paid then
			SG.print(err)
		elseif cancel then
			SG.print("Spy report withdrawn.")
		end
	elseif cmd == "recalls" or cmd == "spies" then
		local list = ns.Bounty.List()
		local shown = 0
		for _, row in ipairs(list) do
			if row.state == "open" then
				print(("  %s  ·  %s  ·  posted by %s"):format(row.b.target, SG.rewardText(row.b.reward), SG.shortName(row.b.poster)))
				shown = shown + 1
			end
		end
		SG.print(shown == 0 and "No corporate spies at large." or (shown .. " corporate spy report(s) open."))
	elseif cmd == "check" then
		-- Self-test of the signing: a round trip must pass, any edit must fail.
		local sample = { total = 12, week = 3, weekId = SG.weekId(), assists = 4, wa = 1, lastKill = SG.now(), u = SG.now(), class = "PRIEST", lastVictim = "Fizzwick" }
		local raw = SG.encode(sample)
		local sig = SG.sign(SG.myName, raw)
		local roundTrip = SG.decode(SG.myName, raw, sig)
		local edited = SG.decode(SG.myName, raw:gsub("^12|", "99|"), sig)
		local otherName = SG.decode("Someone-Else", raw, sig)
		local own = SG.db.players[SG.myName]
		local ownOk = own and SG.decode(SG.myName, own.raw, own.sig) ~= nil
		local recallsOk = ns.Bounty.SelfTest()
		local pass = roundTrip and roundTrip.total == 12 and roundTrip.lastVictim == "Fizzwick" and not edited and not otherName and ownOk and recallsOk
		SG.print(pass and "Check passed: signing works and your saved numbers are intact."
			or ("Check FAILED (roundtrip=%s edited=%s othername=%s own=%s recalls=%s)"):format(tostring(roundTrip ~= nil), tostring(edited ~= nil), tostring(otherName ~= nil), tostring(ownOk), tostring(recallsOk)))
		local officer = SG.IsOfficer(SG.myName)
		SG.print("Corporate spies: you " .. (officer and "can" or officer == false and "can't" or "may (roster still loading)") .. " report them.")
	elseif cmd == "commendations" or cmd == "awards" then
		ns.UI.ShowView("awards", true)
	elseif cmd == "test" and SG.RELEASE == "dev" and (msg or ""):lower():find("franchise", 1, true) then
		-- Dev builds only, this session only: act as if this character were in another
		-- guild, to check what a new franchise sees before its guild master sets any rules.
		SG.pretendFranchise = not SG.pretendFranchise
		SG.print(SG.pretendFranchise and "Test: acting as another guild's member (default rules). /gnomes test franchise again to stop."
			or "Test over: back to your own guild's rules.")
		ns.UI.RefreshSoon()
	elseif cmd == "test" and SG.RELEASE == "dev" and (msg or ""):lower():find("staff", 1, true) then
		-- Dev builds only: the CEO memo's Staff numbers, printed for anyone to check.
		local weekEnd = SG.now() + SG.secondsUntilReset() - 7 * 86400
		local s = ns.Sync.Staff(weekEnd - 7 * 86400, weekEnd)
		if not s then
			SG.print("The guild roster hasn't loaded yet. Try again in a moment.")
			return
		end
		SG.print(("Staff, as the CEO's memo shows it: %d of %d run the addon."):format(s.have, s.total))
		print("  New last week: " .. (#s.new > 0 and table.concat(s.new, ", ")
			or (s.since and ("counted from " .. (date("%d %b", s.since):gsub("^0", "")) .. " on") or "none")))
		print(("  %s (%d): %s"):format(s.recent and "Played this week, not on it yet" or "Not on it yet",
			#s.missing, #s.missing > 0 and table.concat(s.missing, ", ") or "nobody"))
	elseif cmd == "test" and (msg or ""):lower():find("contest", 1, true) then
		ns.Contest.Test()
	elseif cmd == "test" and (msg or ""):lower():find("news", 1, true) then
		-- The update toast for the latest bulletin, as after an update. Nothing is marked seen.
		local role = ns.News.Role() or "staff"
		local b = ns.News.Build(role, nil)
		if b then
			ns.UI.ShowNewsToast(b, role)
		else
			SG.print("Nothing new from R&D in this version.")
		end
	elseif cmd == "test" and (msg or ""):lower():find("hiring", 1, true) then
		-- What the recruiting race reads from the guild log, and a "New hire" popup. Nothing is sent.
		ns.Hiring.Debug()
	elseif cmd == "test" and (msg or ""):lower():find("eotw", 1, true) then
		-- Shows the weekly guild chat line in your own chat frame only.
		local h = ns.Hall.Week(SG.weekId() - 7) or { winner = SG.myName, n = 7, prize = 0 }
		SG.print("This goes in guild chat (not posted now): " .. ns.Hall.AnnounceText(h))
	elseif cmd == "test" and (msg or ""):lower():find("commend", 1, true) then
		ns.Awards.TestPopup()
	elseif cmd == "test" and (msg or ""):lower():find("gank", 1, true) then
		if not SG.db.settings.gank then
			SG.print("Turn gank mode on first (/gnomes gank) to see the panel.")
		end
		ns.Gank.Spot("Testgnome", "MAGE", 51, nil, nil, { test = true })
	elseif cmd == "test" and (msg or ""):lower():find("spot", 1, true) then
		-- What a guildmate's spot looks like on the panel (nothing is sent).
		if not SG.db.settings.gank then
			SG.print("Turn gank mode on first (/gnomes gank) to see the panel.")
		end
		local ok, map = pcall(C_Map.GetBestMapForUnit, "player")
		ns.Gank.Remote("Molly", "Testgnome Spotted", "ROGUE", 44, ok and map or 0)
	elseif cmd == "test" then
		local info = { victim = "Test Gnome", zone = zoneName(), test = true }
		if (msg or ""):lower():find("promo", 1, true) then
			local _, nextTitle = SG.jobTitle(SG.myName, SG.honorCount(SG.me()))
			info.promoted = nextTitle or "Chief Medical Officer"
		end
		SG.recordKill(info)
	elseif cmd == "fonts" then
		ns.UI.FontPreview()
	elseif cmd == "welcome" then
		ns.UI.ShowView("welcome", true)
	elseif cmd == "memo" then
		ns.UI.ShowMemo()
	elseif cmd == "demo" then
		ns.UI.Demo()
	elseif cmd == "ranks" or cmd == "titles" or cmd == "ladder" then
		local lines, honor, mine = SG.ladderLines()
		SG.print(("Job titles by lifetime honorable gnomes (you: %d, %s):"):format(honor, mine))
		for _, l in ipairs(lines) do
			print(("  %s%s%s%s"):format(l[3] and "|cffffd14d" or "", l[1], l[2] ~= "" and ("  ·  " .. l[2]) or "", l[3] and "  < you|r" or ""))
		end
		print(SG.paysSalaries() and "  Salary is paid for each week with at least one honorable gnome. The guild master is CEO."
			or "  This company doesn't pay salaries: titles are for bragging rights. The guild master is CEO.")
	elseif cmd == "points" then
		SG.print("Weekly points: each gnome you kill scores by its level against yours.")
		for _, p in ipairs(SG.POINTS) do
			print(("  Gnome %s: %s"):format(p[3], SG.points(p[2])))
		end
		print("  Assists score no points; they break ties. Lifetime and job titles count gnomes.")
	elseif cmd == "minimap" then
		ns.UI.ToggleMinimap()
	elseif cmd == "gank" then
		ns.Gank.Toggle()
	elseif cmd == "settings" or cmd == "options" or cmd == "config" then
		ns.UI.ShowView("settings", true)
	else
		-- help, ?, or anything unknown: the full list in chat, plus the Commands view.
		if cmd ~= "help" and cmd ~= "?" then
			SG.print(("Unknown command \"%s\". Here's the list:"):format(cmd))
		end
		for _, line in ipairs(HELP) do
			print(line)
		end
		ns.UI.ShowHelp(true)
	end
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------

local f = CreateFrame("Frame")
f:RegisterEvent("ADDON_LOADED")
f:RegisterEvent("PLAYER_LOGIN")
f:RegisterEvent("PARTY_KILL")
f:RegisterEvent("PLAYER_REGEN_ENABLED")
f:RegisterEvent("CHAT_MSG_ADDON")
f:RegisterEvent("GUILD_ROSTER_UPDATE")
f:RegisterEvent("PLAYER_TARGET_CHANGED")
f:RegisterEvent("PLAYER_ENTERING_WORLD")
-- Helped kills: any death near you plus the honor you get for it. Some of these may
-- not exist on every client, so they're registered safely.
for _, e in ipairs({ "ADDON_RESTRICTION_STATE_CHANGED", "UNIT_DIED", "CHAT_MSG_COMBAT_HONOR_GAIN",
	"CHAT_MSG_CURRENCY", "CHAT_MSG_SYSTEM", "PLAYER_PVP_KILLS_CHANGED" }) do
	pcall(f.RegisterEvent, f, e)
end
local HONOR_EVENTS = { CHAT_MSG_COMBAT_HONOR_GAIN = true, CHAT_MSG_CURRENCY = true,
	CHAT_MSG_SYSTEM = true, PLAYER_PVP_KILLS_CHANGED = true }

f:SetScript("OnEvent", function(_, event, ...)
	if event == "ADDON_LOADED" then
		if ... == ADDON then
			initDB()
		end
	elseif event == "PLAYER_LOGIN" then
		SG.myName = SG.unitFullName("player")
		SG.myGUID = guidOf("player")
		local _, classFile = UnitClass("player")
		SG.myClass = str(classFile)
		-- Before 0.14 players were keyed by first name only. My numbers saved under the
		-- first name are merged into the full-name entry and re-signed under it.
		local first = SG.myFirstName()
		local old = first and SG.db.players[first]
		local legacy = old and SG.decode(first, old.raw, old.sig)
		if first then
			SG.db.recent[SG.myName] = SG.db.recent[SG.myName] or SG.db.recent[first]
			SG.db.recent[first] = nil
			SG.db.players[first] = nil
		end
		verifyStore()
		local own = SG.db.players[SG.myName]
		SG.freshStart = not own or (own.u or 0) == 0
		clearTestKills()
		prune()
		SG.me()
		-- When this character was last on: tells guildmates which kills I missed. Kept per
		-- character, so logging in doesn't tell the guild when I played my others.
		SG.db.lastOn = SG.db.lastOn or {}
		SG.db.lastOnline = nil -- until 0.27.2: one time for the whole account
		SG.prevOnline = SG.db.lastOn[SG.myName]
		SG.db.lastOn[SG.myName] = SG.now()
		ns.Ledger.Load()
		if legacy then
			SG.mergeLegacy(legacy)
		end
		SG.recountOwn()
		ns.Bounty.Load()
		scanRoster()
		call(C_GuildInfo and C_GuildInfo.GuildRoster) -- ask for a roster update (CEO and officers)
		ns.UI.Init()
		ns.Gank.Init()
		ns.Sync.Start()
		ns.Hall.Start()
		ns.Hiring.Start()
		ns.Contest.Init()
		-- Commendations: the first pass awards what saved data already proves, quietly.
		-- After that, the ticker picks up ones that arrive by sync (Employee of the Week,
		-- spy bounties, numbers restored from the guild).
		C_Timer.After(8, ns.Awards.Check)
		C_Timer.NewTicker(30, function()
			SG.db.lastOn[SG.myName] = SG.now()
			resolvePending()
			ns.Awards.Check()
			ns.Payroll.Remind() -- the CEO's pay to-do, once per session per week
			ns.Hiring.Remind() -- the CEO's recruiting to-do: hires to approve, a prize to pay
			ns.Contest.Tick() -- contest start popups; the CEO's copy names winners
			ns.UI.RefreshSoon()
		end)
	elseif event == "PARTY_KILL" then
		if SG.db and SG.myName then
			onPartyKill(...)
		end
	elseif event == "UNIT_DIED" then
		if SG.db and SG.myName then
			onUnitDied(...)
		end
	elseif HONOR_EVENTS[event] then
		if SG.db and SG.myName then
			onHonor(event, event ~= "PLAYER_PVP_KILLS_CHANGED" and (...) or nil)
		end
	elseif event == "PLAYER_ENTERING_WORLD" then
		-- Standings only on a real login, not on /reload or zoning.
		local isInitialLogin = ...
		if isInitialLogin == true and SG.db and SG.myName then
			C_Timer.After(35, SG.loginStandings)
		end
	elseif event == "PLAYER_TARGET_CHANGED" then
		if SG.db and SG.myName then
			onTargetChanged()
		end
	elseif event == "PLAYER_REGEN_ENABLED" or event == "ADDON_RESTRICTION_STATE_CHANGED" then
		if SG.db and SG.myName then
			resolvePending()
		end
	elseif event == "GUILD_ROSTER_UPDATE" then
		if SG.db and SG.myName then
			rosterChanged()
		end
	elseif event == "CHAT_MSG_ADDON" then
		if SG.db and SG.myName then
			ns.Sync.OnMessage(...)
		end
	end
end)
