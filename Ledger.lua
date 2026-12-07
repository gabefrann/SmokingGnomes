-- Smoking Gnomes Inc.: the company ledger of gnome kills.
--
-- Every gnome kill becomes a small signed record that is shared and relayed like the
-- other records. Each client keeps a running tally per victim, so hovering an Alliance
-- gnome shows how often the company has smoked them ("Smoked by the company: 3x").
--
-- Record: id | killer | t | victim | victimRealm | zone | map | x | y
-- map is the uiMapID the killer stood on, x and y their position on it (0-1, three
-- decimals); all three are empty when the game won't say (instances, or values hidden
-- in combat). Records from before 0.22 have only the first six fields and still load;
-- clients older than 0.22 drop the nine-field ones until they update.
-- Records are kept 30 days for relaying; the per-victim and per-zone tallies for good.

local _, ns = ...
local SG = ns.SG

local Ledger = {}
ns.Ledger = Ledger

local KEEP = 30 * 86400          -- how long individual kill records are stored
local RELAY_DEFAULT = 7 * 86400  -- how far back to relay to someone whose last login is unknown
local RELAY_SLACK = 3600         -- relay a little before their last login, to cover gaps
local FRESH = 120                -- a guildmate's kill this recent can show a popup
local MATE_GAP = 60              -- at most one guildmate popup this often; the rest are counted

local FIELDS = { "id", "killer", "t", "victim", "vrealm", "zone", "map", "x", "y" }
local OLD_FIELD_COUNT = 6 -- before 0.22: no map or position

-- Running-joke labels by how often the company has smoked the same gnome.
local REGULARS = {
	{ 25, "Lifetime subscriber" },
	{ 10, "Loyal patient" },
	{ 3, "Repeat customer" },
}

local function normRealm(r)
	return (tostring(r or ""):gsub("[%s%-']", ""):lower())
end

local function myRealm()
	local ok, r = pcall(GetNormalizedRealmName)
	return ok and SG.str(r) or ""
end

-- One key per victim: the lower-case full name ("legs dogman"), without any realm.
function Ledger.Key(name, realm)
	local full = SG.fullName(name)
	return full and full:lower() or nil
end

local function encode(k)
	local out = {}
	for i, f in ipairs(FIELDS) do
		out[i] = tostring(k[f] or ""):gsub("|", "")
	end
	return table.concat(out, "|")
end

local function decode(raw, sig)
	if type(raw) ~= "string" or sig ~= SG.sign("K", raw) then
		return nil
	end
	local p = { strsplit("|", raw) }
	if #p ~= #FIELDS and #p ~= OLD_FIELD_COUNT then
		return nil
	end
	local k = { raw = raw, sig = sig }
	for i, f in ipairs(FIELDS) do
		k[f] = p[i]
	end
	k.t = tonumber(k.t)
	k.map, k.x, k.y = tonumber(k.map), tonumber(k.x), tonumber(k.y)
	if not (k.map and k.x and k.y and k.x >= 0 and k.x <= 1 and k.y >= 0 and k.y <= 1) then
		k.map, k.x, k.y = nil, nil, nil
	end
	if not k.t or k.t > SG.now() + 600 or k.victim == "" or k.killer == "" then
		return nil
	end
	-- id = time.killerHash.sequence (sequence separates several kills in the same second)
	local prefix = k.t .. "." .. SG.sign("id", k.killer):sub(1, 6) .. "."
	if k.id:sub(1, #prefix) ~= prefix or not tonumber(k.id:sub(#prefix + 1)) then
		return nil
	end
	return k
end

-- Per zone: company gnome kills, kept for good (the PvP tab's hunting grounds).
local function tallyZone(k)
	if not k.zone or k.zone == "" then
		return
	end
	local z = SG.db.zones[k.zone]
	if not z then
		z = { n = 0 }
		SG.db.zones[k.zone] = z
	end
	z.n = z.n + 1
	if k.t > (z.last or 0) then
		z.last, z.lastBy = k.t, k.killer
	end
	z.map = k.map or z.map
end

local function tally(k)
	tallyZone(k)
	local key = Ledger.Key(k.victim, k.vrealm)
	local v = SG.db.victims[key]
	if not v then
		v = { name = k.victim, n = 0, by = {} }
		SG.db.victims[key] = v
	end
	v.n = v.n + 1
	v.by[k.killer] = (v.by[k.killer] or 0) + 1
	if k.t > (v.last or 0) then
		v.last, v.lastBy = k.t, k.killer
	end
	return v
end

-- Store a record once; returns true if it was new.
local function add(k)
	local kills = SG.db.kills
	if kills[k.id] or SG.db.counted[k.id] then
		return false
	end
	if SG.now() - k.t > KEEP then
		return false -- too old to tell whether it was already counted
	end
	kills[k.id] = k
	SG.db.counted[k.id] = k.t
	tally(k)
	return true
end

---------------------------------------------------------------------------
-- Public
---------------------------------------------------------------------------

-- Where I'm standing: uiMapID and x, y (0-1), or nil when the game won't say.
function Ledger.Position()
	if not (C_Map and C_Map.GetBestMapForUnit and C_Map.GetPlayerMapPosition) then
		return nil
	end
	local okM, map = pcall(C_Map.GetBestMapForUnit, "player")
	map = okM and SG.num(map) or nil
	if not map then
		return nil
	end
	local okP, pos = pcall(C_Map.GetPlayerMapPosition, map, "player")
	if not okP or not pos or SG.secret(pos) then
		return nil
	end
	local okXY, x, y = pcall(pos.GetXY, pos)
	x, y = okXY and SG.num(x) or nil, okXY and SG.num(y) or nil
	if not x or not y or (x == 0 and y == 0) then
		return nil
	end
	return map, x, y
end

-- Zones by company gnome kills: { zone, n, month, hx, hy, hn } sorted by this month's
-- kills, then all-time. "Month" = the 30 days of kill records every client keeps.
-- hx, hy: this month's hot spot in the zone (the average spot of kills that recorded
-- one, on the map most of them were on, 0-1); hn: how many kills it's based on.
function Ledger.Zones()
	local month, spots = {}, {}
	local now = SG.now()
	for _, k in pairs(SG.db.kills) do
		if k.zone and k.zone ~= "" and now - k.t <= KEEP then
			month[k.zone] = (month[k.zone] or 0) + 1
			local map, x, y = tonumber(k.map), tonumber(k.x), tonumber(k.y)
			if map and x and y then
				spots[k.zone] = spots[k.zone] or {}
				local s = spots[k.zone][map] or { sx = 0, sy = 0, n = 0 }
				s.sx, s.sy, s.n = s.sx + x, s.sy + y, s.n + 1
				spots[k.zone][map] = s
			end
		end
	end
	local list = {}
	for zone, z in pairs(SG.db.zones) do
		local row = { zone = zone, n = z.n, month = month[zone] or 0, last = z.last, lastBy = z.lastBy }
		local best
		for _, s in pairs(spots[zone] or {}) do
			if not best or s.n > best.n then
				best = s
			end
		end
		if best then
			row.hx, row.hy, row.hn = best.sx / best.n, best.sy / best.n, best.n
		end
		list[#list + 1] = row
	end
	table.sort(list, function(a, b)
		if a.month ~= b.month then
			return a.month > b.month
		elseif a.n ~= b.n then
			return a.n > b.n
		end
		return a.zone < b.zone
	end)
	return list
end

-- Called for each of my own gnome kills (not assists, not tests).
function Ledger.Record(victim, realm, zone)
	if not victim then
		return
	end
	local t = SG.now()
	local k = { killer = SG.myName, t = t, victim = victim, vrealm = realm or "", zone = zone or "" }
	local map, x, y = Ledger.Position()
	if map then
		k.map, k.x, k.y = map, ("%.3f"):format(x), ("%.3f"):format(y)
	end
	local prefix = t .. "." .. SG.sign("id", SG.myName):sub(1, 6) .. "."
	local seq = 1
	while SG.db.kills[prefix .. seq] do
		seq = seq + 1
	end
	k.id = prefix .. seq
	k.raw = encode(k)
	k.sig = SG.sign("K", k.raw)
	if add(k) then
		ns.Sync.Enqueue("kill", k.id, true, true) -- ahead of any relay: guildmates' popups are only useful now
	end
end

-- Guildmates' kills (an opt-in popup): one popup a minute at most, however big the guild.
-- Kills in between are held, and the next popup shows the latest one plus a count.
local mates = { cooling = false, held = nil, count = 0 }

local function matePopup(k, extra)
	if not SG.db.settings.guildHarvests then
		return
	end
	local notes = {}
	if k.zone and k.zone ~= "" then
		notes[#notes + 1] = "In " .. k.zone .. "."
	end
	notes[#notes + 1] = extra > 0 and ("Plus %d more by the company."):format(extra) or "Sample sent to the lab."
	ns.UI.Notice("Gnome harvested", "green", ("%s smoked %s"):format(SG.shortName(k.killer), k.victim), table.concat(notes, " "))
end

local function mateCooldown()
	C_Timer.After(MATE_GAP, function()
		if mates.count > 0 then
			matePopup(mates.held, mates.count - 1)
			mates.held, mates.count = nil, 0
			mateCooldown() -- that popup starts another quiet minute
		else
			mates.cooling = false
		end
	end)
end

local function mateKill(k)
	if mates.cooling then
		mates.held, mates.count = k, mates.count + 1
		return
	end
	mates.cooling = true
	matePopup(k, 0)
	mateCooldown()
end

function Ledger.Receive(raw, sig)
	local k = decode(raw, sig)
	if not k then
		return
	end
	ns.Sync.MarkHeard("kill", k.id, 1)
	if add(k) then
		local mine = k.killer == SG.myName or k.killer == SG.myFirstName()
		-- One of my own kills I didn't have (another PC, or saved under my first name).
		if mine and SG.recountOwn() then
			ns.Sync.Queue()
		end
		-- A guildmate's kill made just now (not old ones relayed at login): an optional popup.
		if not mine and SG.db.settings.guildHarvests and SG.now() - k.t < FRESH then
			mateKill(k)
		end
		ns.UI.RefreshSoon()
	end
end

function Ledger.Message(id)
	local k = SG.db.kills[id]
	return k and ("K|%d|%s|%s"):format(SG.VERSION, k.raw, k.sig)
end

-- Kill records made after `since` (a server time), oldest first.
function Ledger.RelayList(since)
	since = since and (since - RELAY_SLACK) or (SG.now() - RELAY_DEFAULT)
	local list = {}
	for id, k in pairs(SG.db.kills) do
		if k.t >= since then
			list[#list + 1] = k
		end
	end
	table.sort(list, function(a, b)
		return a.t < b.t
	end)
	local out = {}
	for i, k in ipairs(list) do
		out[i] = { "kill", k.id }
	end
	return out
end

-- The tally for a victim, or nil.
function Ledger.Victim(name, realm)
	local key = Ledger.Key(name, realm)
	return key and SG.db.victims[key]
end

function Ledger.Label(n)
	for _, r in ipairs(REGULARS) do
		if n >= r[1] then
			return r[2]
		end
	end
	return nil
end

-- The company member who has smoked this victim the most.
function Ledger.TopKiller(v)
	local best, bestN = nil, 0
	for name, n in pairs(v.by or {}) do
		if n > bestN or (n == bestN and best and name < best) then
			best, bestN = name, n
		end
	end
	return best, bestN
end

function Ledger.Load()
	SG.db.kills = SG.db.kills or {}
	SG.db.victims = SG.db.victims or {}
	SG.db.counted = SG.db.counted or {} -- id -> time, so a record is never counted twice
	SG.db.zones = SG.db.zones or {}      -- zone -> { n, last, lastBy, map }, kept for good
	-- Tallies saved before 0.14 are keyed by first name ("little"); re-key them by full name.
	local myFirst = SG.myFirstName()
	for key, v in pairs(SG.db.victims) do
		if myFirst and v.by and v.by[myFirst] then
			v.by[SG.myName] = (v.by[SG.myName] or 0) + v.by[myFirst]
			v.by[myFirst] = nil
		end
		if myFirst and v.lastBy == myFirst then
			v.lastBy = SG.myName
		end
	end
	local moves = {} -- collected first: adding keys while looping over a table is unsafe
	for key, v in pairs(SG.db.victims) do
		local want = v.name and Ledger.Key(v.name)
		if want and want ~= key then
			moves[#moves + 1] = { key, want }
		end
	end
	for _, m in ipairs(moves) do
		local v, existing = SG.db.victims[m[1]], SG.db.victims[m[2]]
		if existing then
			existing.n = existing.n + v.n
			for killer, n in pairs(v.by or {}) do
				existing.by[killer] = (existing.by[killer] or 0) + n
			end
			if (v.last or 0) > (existing.last or 0) then
				existing.last, existing.lastBy = v.last, v.lastBy
			end
		else
			SG.db.victims[m[2]] = v
		end
		SG.db.victims[m[1]] = nil
	end
	local now = SG.now()
	for id, stored in pairs(SG.db.kills) do
		local k = decode(stored.raw, stored.sig)
		if not k or k.id ~= id or now - k.t > KEEP then
			SG.db.kills[id] = nil
		else
			SG.db.kills[id] = k
		end
	end
	for id, t in pairs(SG.db.counted) do
		if now - t > KEEP + 86400 then
			SG.db.counted[id] = nil
		end
	end
	-- 0.22 started counting kills per zone: start from the records still kept.
	if not SG.db.zonesSince then
		for _, k in pairs(SG.db.kills) do
			tallyZone(k)
		end
		SG.db.zonesSince = now
	end
end
