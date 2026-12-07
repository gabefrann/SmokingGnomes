-- Smoking Gnomes Inc.: Commendations (achievements).
--
-- Fifteen commendations in three rows: Output (gnome totals), Field work (how and where)
-- and Corporate (company life). Each has a fixed number (its bit); never renumber them.
--
-- What earned commendations a player has travels in their signed player record, as two
-- whole numbers: cm (one bit per commendation earned) and cf (one bit per commendation
-- they were first in the company to earn). Guildmates check that cf is part of cm and
-- that count-based ones match the signed counts (100 gnomes needs 100 gnomes).
--
-- Dates and zones of my own commendations are kept on this PC only, in
-- SmokingGnomesDB.awards[name]. The first time a character runs this version, it is
-- given every commendation its saved data already proves, quietly and without a date
-- ("before records began"), and none of those count as a first.

local _, ns = ...
local SG = ns.SG

local Awards = {}
ns.Awards = Awards

local MAX_LEVEL = 60
local BULK_COUNT, BULK_WINDOW = 3, 300   -- Bulk Order: 3 gnomes within 5 minutes
local RETENTION = 5                      -- Customer Retention: the same gnome 5 times
local FIELD_TRIP = 10                    -- Field Trip: gnomes in 10 zones
local NIGHT_FROM, NIGHT_TO = 0, 5        -- Night Shift: a gnome between midnight and 5 am
local POPUP_GAP = 4.6                    -- a kill popup lasts about 4.3 s; never cover it

-- Alliance capitals and starting zones (English zone names, as GetZoneText gives them).
local ALLIANCE_ZONES = {
	["Stormwind City"] = true, ["Ironforge"] = true, ["Darnassus"] = true, ["The Exodar"] = true,
	["Elwynn Forest"] = true, ["Dun Morogh"] = true, ["Teldrassil"] = true, ["Azuremyst Isle"] = true,
	["Gnomeregan"] = true,
}

local ROWS = { "OUTPUT", "FIELD WORK", "CORPORATE" }
Awards.ROWS = ROWS

-- id = bit number (1-15). row = 1 Output, 2 Field work, 3 Corporate.
-- check(ctx) returns done, current, goal (current/goal only where progress makes sense).
local LIST = {
	{ id = 1, row = 1, name = "First Day on the Job", desc = "Harvest your first gnome.",
		icon = "Interface\\Icons\\INV_Misc_Bag_08",
		check = function(c) return c.total >= 1, c.total, 1 end, counts = "total", need = 1 },
	{ id = 2, row = 1, name = "Quota Met", desc = "Harvest 10 gnomes.",
		icon = "Interface\\Icons\\INV_Misc_Coin_02",
		check = function(c) return c.total >= 10, c.total, 10 end, counts = "total", need = 10 },
	{ id = 3, row = 1, name = "Overtime", desc = "Harvest 50 gnomes.",
		icon = "Interface\\Icons\\INV_Misc_PocketWatch_01",
		check = function(c) return c.total >= 50, c.total, 50 end, counts = "total", need = 50 },
	{ id = 4, row = 1, name = "Productivity Bonus", desc = "Harvest 100 gnomes.",
		icon = "Interface\\Icons\\INV_Misc_Coin_01",
		check = function(c) return c.total >= 100, c.total, 100 end, counts = "total", need = 100 },
	{ id = 5, row = 1, name = "Shareholder Value", desc = "Harvest 250 gnomes.",
		icon = "Interface\\Icons\\INV_Misc_Gem_Variety_01",
		check = function(c) return c.total >= 250, c.total, 250 end, counts = "total", need = 250 },

	{ id = 6, row = 2, name = "Bulk Order", desc = "Harvest 3 gnomes within 5 minutes.",
		icon = "Interface\\Icons\\INV_Crate_01",
		check = function(c) return c.bulk end },
	{ id = 7, row = 2, name = "Senior Management", desc = "Harvest a level 60 gnome at level 60.",
		icon = "Interface\\Icons\\INV_Crown_01",
		check = function(c) return c.senior end },
	{ id = 8, row = 2, name = "Customer Retention", desc = "Harvest the same gnome 5 times.",
		icon = "Interface\\Icons\\Spell_Holy_Resurrection",
		check = function(c) return c.repeatMax >= RETENTION, c.repeatMax, RETENTION end },
	{ id = 9, row = 2, name = "Field Trip", desc = "Harvest gnomes in 10 different zones.",
		icon = "Interface\\Icons\\INV_Misc_Map_01",
		check = function(c) return c.zoneCount >= FIELD_TRIP, c.zoneCount, FIELD_TRIP end },
	{ id = 10, row = 2, name = "Hostile Takeover", desc = "Harvest a gnome in an Alliance capital or starting zone.",
		icon = "Interface\\Icons\\INV_BannerPVP_01",
		check = function(c) return c.takeover end },

	{ id = 11, row = 3, name = "Employee of the Week", desc = "Be the week's top scorer.",
		icon = "Interface\\Icons\\INV_Jewelry_Necklace_07",
		check = function(c) return c.eotw end },
	{ id = 12, row = 3, name = "Whistleblower", desc = "Collect a Corporate Spy bounty.",
		icon = "Interface\\Icons\\INV_Misc_Spyglass_02",
		check = function(c) return c.spies >= 1 end },
	{ id = 13, row = 3, name = "Diversified Portfolio", desc = "Kill 100 Alliance players in the open world.",
		icon = "Interface\\Icons\\Ability_DualWield",
		check = function(c) return c.alliance >= 100, c.alliance, 100 end, counts = "ak", need = 100 },
	{ id = 14, row = 3, name = "Night Shift", desc = "Harvest a gnome between midnight and 5 am.",
		icon = "Interface\\Icons\\Spell_Nature_Sleep", hidden = true,
		check = function(c) return c.night end },
	{ id = 15, row = 3, name = "Chief Medical Officer", desc = "Reach the top of the job ladder (250 honorable gnomes).",
		icon = "Interface\\Icons\\INV_Potion_51",
		check = function(c) return c.honor >= 250, c.honor, 250 end, counts = "hk", need = 250, title = true },
}
Awards.LIST = LIST
Awards.COUNT = #LIST
Awards.HIDDEN_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"

local BY_ID = {}
for _, a in ipairs(LIST) do
	BY_ID[a.id] = a
end

---------------------------------------------------------------------------
-- Bits (plain arithmetic: works without the bit library)
---------------------------------------------------------------------------

function Awards.Has(mask, id)
	return math.floor((tonumber(mask) or 0) / 2 ^ (id - 1)) % 2 == 1
end

local function with(mask, id)
	mask = tonumber(mask) or 0
	return Awards.Has(mask, id) and mask or mask + 2 ^ (id - 1)
end

-- Every bit of a is also set in b.
local function subset(a, b)
	for id = 1, #LIST do
		if Awards.Has(a, id) and not Awards.Has(b, id) then
			return false
		end
	end
	-- Bits beyond the known list are never valid.
	return (tonumber(a) or 0) < 2 ^ #LIST
end

function Awards.Count(mask)
	local n = 0
	for id = 1, #LIST do
		if Awards.Has(mask, id) then
			n = n + 1
		end
	end
	return n
end

-- The union of two masks.
function Awards.Union(a, b)
	local m = tonumber(a) or 0
	for id = 1, #LIST do
		if Awards.Has(b, id) then
			m = with(m, id)
		end
	end
	return m
end

---------------------------------------------------------------------------
-- Checking a guildmate's record
---------------------------------------------------------------------------

-- Is this decoded record's set of commendations believable? Firsts must be earned, and
-- count-based commendations need the counts.
function Awards.Plausible(e)
	local cm, cf = e.cm or 0, e.cf or 0
	if not subset(cm, 2 ^ #LIST - 1) or not subset(cf, cm) then
		return false
	end
	for _, a in ipairs(LIST) do
		if a.counts and Awards.Has(cm, a.id) then
			local have = a.counts == "hk" and SG.honorCount(e) or (e[a.counts] or 0)
			if have < a.need then
				return false
			end
		end
	end
	return true
end

-- Would accepting `new` lose commendations `old` already had? (Like counts, they never
-- go down: keep the copy that has more.)
function Awards.Lost(old, new)
	return old ~= nil and not subset(old.cm or 0, new.cm or 0)
end

---------------------------------------------------------------------------
-- My own commendations
---------------------------------------------------------------------------

local function store()
	SG.db.awards = SG.db.awards or {}
	local s = SG.db.awards[SG.myName]
	if not s then
		s = { at = {}, where = {}, zones = {} }
		SG.db.awards[SG.myName] = s
	end
	s.at, s.where, s.zones = s.at or {}, s.where or {}, s.zones or {}
	return s
end
Awards.Store = store

local function mine(killer)
	return killer == SG.myName or (SG.myFirstName() ~= nil and killer == SG.myFirstName())
end

local function nightTime(t)
	local ok, d = pcall(date, "*t", t)
	return ok and type(d) == "table" and d.hour >= NIGHT_FROM and d.hour < NIGHT_TO
end

-- Everything the checks need, from the signed numbers, recent kills, ledger, Hall of
-- Fame and spy claims. Zones seen are remembered, since the ledger keeps 30 days only.
local function context(s)
	local e = SG.me()
	local c = {
		total = e.total or 0, alliance = e.ak or 0, honor = SG.honorCount(e),
		bulk = false, senior = false, takeover = false, night = false, eotw = false,
		repeatMax = 0, zoneCount = 0, spies = 0,
	}

	-- My own gnome kills with times and zones: recent list (with levels) and ledger.
	local times = {}
	for _, k in ipairs(SG.db.recent[SG.myName] or {}) do
		if not k.test and not k.assist then
			times[#times + 1] = k.t
			if k.zone and k.zone ~= "" then
				s.zones[k.zone] = true
				if ALLIANCE_ZONES[k.zone] then
					c.takeover = true
				end
			end
			if (k.lvl or 0) >= MAX_LEVEL and (k.myLvl or 0) >= MAX_LEVEL then
				c.senior = true
			end
			if k.t and nightTime(k.t) then
				c.night = true
			end
		end
	end
	local seen = {}
	for _, t in ipairs(times) do
		seen[t] = true
	end
	for _, k in pairs(SG.db.kills or {}) do
		if mine(k.killer) then
			if not seen[k.t] then
				times[#times + 1] = k.t
				seen[k.t] = true
			end
			if k.zone and k.zone ~= "" then
				s.zones[k.zone] = true
				if ALLIANCE_ZONES[k.zone] then
					c.takeover = true
				end
			end
			if nightTime(k.t) then
				c.night = true
			end
		end
	end
	table.sort(times)
	for i = BULK_COUNT, #times do
		if times[i] - times[i - BULK_COUNT + 1] <= BULK_WINDOW then
			c.bulk = true
			break
		end
	end
	for _ in pairs(s.zones) do
		c.zoneCount = c.zoneCount + 1
	end

	-- The most times I've harvested one gnome (tallies are kept for good).
	local first = SG.myFirstName()
	for _, v in pairs(SG.db.victims or {}) do
		local n = (v.by and (v.by[SG.myName] or 0) or 0) + (first and v.by and v.by[first] or 0)
		if n > c.repeatMax then
			c.repeatMax = n
		end
	end

	for _, h in ipairs(ns.Hall and ns.Hall.List() or {}) do
		if h.winner == SG.myName then
			c.eotw = true
			break
		end
	end
	c.spies = ns.Bounty and ns.Bounty.CompletedBy(SG.myName) or 0
	return c, e
end

-- Did anyone else in the company earn this before me?
local function someoneElseHas(id)
	for name, e in pairs(SG.db.players) do
		if name ~= SG.myName and Awards.Has(e.cm, id) then
			return true
		end
	end
	return false
end

-- Popups wait their turn, so they never cover a kill popup or each other.
local queue, nextFree = {}, 0
local function showNext()
	local a = table.remove(queue, 1)
	if not a then
		return
	end
	nextFree = GetTime() + POPUP_GAP
	pcall(PlaySound, SOUNDKIT and SOUNDKIT.LOOT_WINDOW_COIN_SOUND or 120, "SFX")
	ns.UI.Notice("Commendation: " .. a.name, "gold", a.desc, a.first and "First in the company." or "Added to your Lab Log.")
	if #queue > 0 then
		C_Timer.After(POPUP_GAP, showNext)
	end
end

local function announce(a, first, afterKill)
	queue[#queue + 1] = { name = a.name, desc = a.desc, first = first }
	if #queue > 1 then
		return -- already scheduled
	end
	local wait = math.max(afterKill and POPUP_GAP or 0, nextFree - GetTime())
	if wait > 0 then
		C_Timer.After(wait, showNext)
	else
		showNext()
	end
end

-- Looks for newly earned commendations. info: the kill that just happened, if any
-- (gives the zone and delays the popup until the kill popup is gone).
function Awards.Check(info)
	if not SG.db or not SG.myName then
		return
	end
	local s = store()
	local c, e = context(s)
	local retro = not s.init
	local cm, cf = e.cm or 0, e.cf or 0
	local changed = false
	for _, a in ipairs(LIST) do
		if not Awards.Has(cm, a.id) and a.check(c) then
			cm = with(cm, a.id)
			changed = true
			if retro then
				s.at[a.id] = 0 -- before records began
			else
				s.at[a.id] = SG.now()
				s.where[a.id] = info and info.zone or nil
				local first = not someoneElseHas(a.id)
				if first then
					cf = with(cf, a.id)
				end
				announce(a, first, info ~= nil)
			end
		elseif Awards.Has(cm, a.id) and s.at[a.id] == nil then
			s.at[a.id] = 0 -- restored from the guild's copy: no date known
		end
	end
	s.init = true
	if changed then
		e.cm, e.cf = cm, cf
		e.u = math.max(SG.now(), e.u or 0)
		SG.seal(e)
		ns.Sync.Queue()
		ns.UI.RefreshSoon()
	end
end

-- /gnomes test commendation: the popup only; nothing is earned or saved.
function Awards.TestPopup()
	announce(BY_ID[6], true, false)
end

---------------------------------------------------------------------------
-- For the Lab Log and tooltips
---------------------------------------------------------------------------

-- One row per commendation for the Lab Log: earned, first, date, zone, progress.
function Awards.View()
	local s = store()
	local c, e = context(s)
	local out = {}
	for _, a in ipairs(LIST) do
		local done, cur, goal = a.check(c)
		local earned = Awards.Has(e.cm, a.id)
		out[#out + 1] = {
			a = a, earned = earned, first = Awards.Has(e.cf, a.id),
			at = s.at[a.id], where = s.where[a.id],
			cur = (not earned and goal) and math.min(cur or 0, goal) or nil, goal = goal,
			ready = done and not earned,
		}
	end
	return out, Awards.Count(e.cm), Awards.Count(e.cf)
end

-- The most recently earned (with a date), and the unearned one closest to done.
function Awards.Latest(view)
	local latest
	for _, r in ipairs(view) do
		-- Ties (earned by the same kill) go to the later one in the list.
		if r.earned and (r.at or 0) > 0 and (not latest or r.at >= latest.at) then
			latest = r
		end
	end
	local nextUp, best = nil, -1
	for _, r in ipairs(view) do
		if not r.earned and r.goal and not r.a.title then
			local share = (r.cur or 0) / r.goal
			if share > best then
				nextUp, best = r, share
			end
		end
	end
	return latest, nextUp
end

-- Guildmates (other than me) who have this commendation, and who was first.
function Awards.Holders(id)
	local names, first = {}, nil
	for name, e in pairs(SG.db.players) do
		if name ~= SG.myName and Awards.Has(e.cm, id) then
			names[#names + 1] = SG.shortName(name)
			if Awards.Has(e.cf, id) then
				first = SG.shortName(name)
			end
		end
	end
	table.sort(names)
	return names, first
end

function Awards.Get(id)
	return BY_ID[id]
end

-- One tooltip line for a guildmate: "Commendations: 7 of 15 · 2 firsts".
function Awards.TooltipLine(e)
	local n = Awards.Count(e and e.cm)
	if n == 0 then
		return nil
	end
	local f = Awards.Count(e.cf)
	return ("Commendations: %d of %d%s"):format(n, #LIST, f > 0 and ("  ·  %d first%s"):format(f, f == 1 and "" or "s") or "")
end
