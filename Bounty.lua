-- Smoking Gnomes Inc.: Recall Notices (bounties).
--
-- An officer posts a Recall Notice on a named player. Whoever lands the killing blow
-- (you or your pet, open world) while the notice is open claims it automatically.
-- The earliest claim wins. The CEO (guild master) pays rewards by hand, then marks them paid.
--
-- Records (both signed, both relayed like player numbers):
--   bounty: id | poster | target | reward | created | expires | status | u
--   claim:  id | claimer | t | victimGUID | victim | zone

local _, ns = ...
local SG = ns.SG

local Bounty = {}
ns.Bounty = Bounty

local DURATION = 7 * 86400      -- notices stay open for a week
-- Closed reports on the Spies tab: see Bounty.List (withdrawn: hidden; expired: a day;
-- eliminated: until the weekly reset).
local KEEP = 30 * 86400         -- then they are deleted
local RELAY_CLOSED = 14 * 86400 -- closed notices are relayed this long after closing
local NEWS_WINDOW = 30 * 60     -- only notices/claims this fresh get a popup
local MAX_MSG = 250
local CLAIM_BASE = 4000000000   -- claim version = CLAIM_BASE - time, so earlier claims win

---------------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------------

local function trim(s)
	return (tostring(s or ""):gsub("|", ""):gsub("^%s+", ""):gsub("%s+$", ""))
end

local function normRealm(r)
	return (tostring(r or ""):gsub("[%s%-']", ""):lower())
end

local function makeId(created, poster)
	return created .. "." .. SG.sign("id", poster):sub(1, 6)
end

function SG.IsOfficer(name)
	-- The roster may list names differently (first name only, or with a realm).
	local rank = SG.rosterRank(name)
	if rank == nil then
		return nil -- unknown (roster not loaded, or not in the guild)
	end
	-- Officers: the top ranks, as many as the guild master's company rules say (2 by default).
	return rank <= (ns.Company and ns.Company.Get().officers or 2) - 1
end

local BFIELDS = { "id", "poster", "target", "reward", "created", "expires", "status", "u" }
local BNUM = { created = true, expires = true, u = true }
local CFIELDS = { "id", "claimer", "t", "guid", "victim", "zone" }
local CNUM = { t = true }
-- A reward marked paid (from 0.23.1; older versions ignore it): D|version|id|by|t|signature
local PFIELDS = { "id", "by", "t" }
local PNUM = { t = true }

local function encode(rec, fields)
	local out = {}
	for i, k in ipairs(fields) do
		out[i] = tostring(rec[k] or ""):gsub("|", "")
	end
	return table.concat(out, "|")
end

local function decode(raw, sig, fields, nums, kind)
	if type(raw) ~= "string" or sig ~= SG.sign(kind, raw) then
		return nil
	end
	local parts = { strsplit("|", raw) }
	if #parts ~= #fields then
		return nil
	end
	local rec = { raw = raw, sig = sig }
	for i, k in ipairs(fields) do
		if nums[k] then
			local n = tonumber(parts[i])
			if not n or n < 0 or n ~= math.floor(n) then
				return nil
			end
			rec[k] = n
		else
			rec[k] = parts[i]
		end
	end
	return rec
end

local function decodeBounty(raw, sig)
	local b = decode(raw, sig, BFIELDS, BNUM, "B")
	if not b or b.target == "" or b.poster == "" then
		return nil
	end
	if b.id ~= makeId(b.created, b.poster) or (b.status ~= "open" and b.status ~= "cancelled") then
		return nil
	end
	if b.expires <= b.created or b.u < b.created or b.created > SG.now() + 600 then
		return nil
	end
	return b
end

local function decodeClaim(raw, sig)
	local c = decode(raw, sig, CFIELDS, CNUM, "C")
	if not c or c.claimer == "" or c.t > SG.now() + 600 then
		return nil
	end
	return c
end

local function seal(rec, fields, kind)
	rec.raw = encode(rec, fields)
	rec.sig = SG.sign(kind, rec.raw)
end

local function bountyMessage(b)
	return ("B|%d|%s|%s"):format(SG.VERSION, b.raw, b.sig)
end

local function claimMessage(c)
	return ("C|%d|%s|%s"):format(SG.VERSION, c.raw, c.sig)
end

---------------------------------------------------------------------------
-- State
---------------------------------------------------------------------------

local function db()
	return SG.db.bounties, SG.db.claims
end

local function paidDb()
	SG.db.bountyPaid = SG.db.bountyPaid or {}
	return SG.db.bountyPaid
end

-- A reward worth paying: an amount, or older free text. "Bragging rights" is nothing to pay,
-- and neither is a spy the CEO took out himself (he'd be paying himself).
function Bounty.Owes(b, c)
	return b ~= nil and b.reward ~= "" and b.reward ~= "Bragging rights" and not (c and SG.isCEO(c.claimer))
end

-- The CEO (guild master) pays every spy reward, like salaries and bonuses, so nobody gets
-- paid twice; only he marks them paid.
function Bounty.MayPay(b, name)
	return b ~= nil and SG.isCEO(name)
end

-- Who pays rewards, for messages: the guild master's name, or "the CEO" before the roster loads.
local function payer()
	return SG.guildMaster and SG.shortName(SG.guildMaster) or "the CEO"
end

-- The paid record for an eliminated spy's reward, or nil while it's still owed.
function Bounty.Paid(id)
	local p = paidDb()[id]
	local b = db()[id]
	if p and (not b or Bounty.MayPay(b, p.by)) then
		return p
	end
end

-- A claim counts if it was made while the notice was open.
local function claimValid(b, c)
	if not b or not c then
		return false
	end
	if c.t < b.created or c.t > b.expires then
		return false
	end
	if b.status == "cancelled" and c.t > b.u then
		return false
	end
	return true
end

function Bounty.State(b)
	local _, claims = db()
	local c = claims[b.id]
	if claimValid(b, c) then
		return "claimed", c
	end
	if b.status == "cancelled" then
		return "cancelled"
	end
	if SG.now() > b.expires then
		return "expired"
	end
	return "open"
end

-- When the notice stopped being open, for sorting and expiry of the list.
local function closedAt(b, state, c)
	if state == "claimed" then
		return c.t
	elseif state == "cancelled" then
		return b.u
	elseif state == "expired" then
		return b.expires
	end
	return nil
end

function Bounty.Version(kind, key)
	local bounties, claims = db()
	if kind == "bounty" then
		local b = bounties[key]
		return b and b.u or 0
	elseif kind == "paid" then
		return paidDb()[key] and 1 or 0 -- paid records never change
	end
	local c = claims[key]
	return c and (CLAIM_BASE - c.t) or 0
end

function Bounty.Message(id)
	local b = db()[id]
	return b and bountyMessage(b)
end

function Bounty.ClaimMessage(id)
	local _, claims = db()
	local c = claims[id]
	return c and claimMessage(c)
end

function Bounty.PaidMessage(id)
	local p = paidDb()[id]
	return p and ("D|%d|%s|%s"):format(SG.VERSION, p.raw, p.sig)
end

-- Records worth relaying: open notices first, then recently closed ones and their claims.
function Bounty.RelayList()
	local bounties, claims = db()
	local now, out, closed = SG.now(), {}, {}
	for id, b in pairs(bounties) do
		local state, c = Bounty.State(b)
		local at = closedAt(b, state, c)
		if not at then
			out[#out + 1] = { "bounty", id }
			if b.target and Bounty.Face(b.target) then
				out[#out + 1] = { "face", b.target } -- the spy's portrait, for whoever just logged in
			end
		elseif now - at < RELAY_CLOSED then
			closed[#closed + 1] = { "bounty", id }
		end
		if claims[id] and (not at or now - at < RELAY_CLOSED) then
			closed[#closed + 1] = { "claim", id }
			if paidDb()[id] then
				closed[#closed + 1] = { "paid", id }
			end
		end
	end
	for _, rec in ipairs(closed) do
		out[#out + 1] = rec
	end
	return out
end

-- Reports for the Spies tab: open ones (ending soonest first), then eliminated spies.
-- Withdrawn reports leave the list straight away, expired ones after a day, and
-- eliminated spies stay up as trophies until the weekly reset (longer while the reward
-- is still unpaid, so it isn't forgotten).
function Bounty.List()
	local bounties = db()
	local now, open, closed = SG.now(), {}, {}
	local weekStart = now + SG.secondsUntilReset() - 7 * 86400
	for _, b in pairs(bounties) do
		local state, c = Bounty.State(b)
		local at = closedAt(b, state, c)
		local show, paid
		if not at then
			open[#open + 1] = { b = b, state = state }
		elseif state == "claimed" then
			paid = Bounty.Paid(b.id)
			show = at >= weekStart or (Bounty.Owes(b, c) and not paid)
		elseif state == "expired" then
			show = now - at < 86400
		end -- withdrawn: not shown
		if show then
			closed[#closed + 1] = { b = b, state = state, claim = c, at = at, paid = paid }
		end
	end
	table.sort(open, function(x, y)
		return x.b.expires < y.b.expires
	end)
	table.sort(closed, function(x, y)
		return x.at > y.at
	end)
	for _, row in ipairs(closed) do
		open[#open + 1] = row
	end
	return open
end

function Bounty.OpenCount()
	local n = 0
	for _, b in pairs(db()) do
		if Bounty.State(b) == "open" then
			n = n + 1
		end
	end
	return n
end


-- Recalls completed by a player, from the notices this client knows about.
function Bounty.CompletedBy(name)
	local bounties, claims = db()
	local n = 0
	for id, c in pairs(claims) do
		if c.claimer == name and claimValid(bounties[id], c) then
			n = n + 1
		end
	end
	return n
end

---------------------------------------------------------------------------
-- Officers: post and cancel
---------------------------------------------------------------------------

local function findOpen(target, poster)
	for _, b in pairs(db()) do
		if SG.sameName(b.target, target) and Bounty.State(b) == "open" and (not poster or b.poster == poster) then
			return b
		end
	end
	return nil
end

-- Returns true on success, or false and a message for the officer. fromTarget: the name
-- came from the officer's target, so it's exactly as the game spells it.
function Bounty.Post(target, reward, fromTarget)
	local officer = SG.IsOfficer(SG.myName)
	if officer == nil then
		return false, "The guild roster hasn't loaded yet. Try again in a moment."
	elseif not officer then
		return false, "Only officers can report corporate spies."
	end
	-- Names have a surname ("Legs Dogman"); capitalise each part.
	target = SG.fullName(trim(target)) or ""
	if #target < 2 or #target > 40 then
		return false, "Enter the player's full name, like Legs Dogman, or target them first."
	end
	if target:find("%d") then
		return false, "\"" .. target .. "\" looks like a reward, not a name. Use /gnomes spy Full Name 50g, or target the player first."
	end
	-- A first name alone would match anyone with that first name, so typed names need both.
	if not fromTarget and not target:find("%s") then
		return false, ("Use %s's full name, first and last (like Legs Dogman), or target them and leave the name empty."):format(target)
	end
	target = target:gsub("(%S)(%S*)", function(a, b) return a:upper() .. b end)
	if findOpen(target) then
		return false, "There's already a spy report on " .. target .. "."
	end
	-- The reward is an amount of gold, so nobody misreads it: copper from the money boxes,
	-- or text like "50g" from /gnomes spy. Stored as "50g" or "50g 25s" (older versions show
	-- it as it is); nothing at all is "Bragging rights".
	local copper
	if type(reward) == "number" then
		copper = math.max(0, math.floor(reward))
	else
		reward = trim(reward)
		if reward ~= "" then
			copper = SG.parseMoney(reward)
			if not copper then
				return false, "Rewards are gold: type an amount like 50g or 50g 25s."
			end
		end
	end
	reward = (copper and copper > 0) and SG.money(copper) or "Bragging rights"

	local now = SG.now()
	local b = {
		id = makeId(now, SG.myName), poster = SG.myName, target = target, reward = reward,
		created = now, expires = now + DURATION, status = "open", u = now,
	}
	seal(b, BFIELDS, "B")
	while #bountyMessage(b) > MAX_MSG and #b.reward > 1 do
		b.reward = b.reward:sub(1, -2)
		seal(b, BFIELDS, "B")
	end
	if #bountyMessage(b) > MAX_MSG then
		return false, "That name is too long."
	end
	SG.db.bounties[b.id] = b
	ns.Sync.Enqueue("bounty", b.id, true, true)
	local tn = SG.unitFullName("target")
	if tn and SG.sameName(tn, target) then
		Bounty.NoteUnit("target") -- the spy's class and race go out with the report
	elseif Bounty.Face(target) then
		Bounty.ShareFace(target) -- seen before: share what we know
	end
	ns.UI.Notice("Corporate spy: " .. target, "red", "Reward: " .. SG.rewardText(reward), "Reported to the guild. Zero tolerance: it's on sight.")
	ns.UI.RefreshSoon()
	return true
end

function Bounty.Cancel(target)
	local b = findOpen(SG.fullName(trim(target)) or "", SG.myName)
	if not b then
		return false, "You haven't reported that player as a spy."
	end
	b.status, b.u = "cancelled", SG.now()
	seal(b, BFIELDS, "B")
	ns.Sync.Enqueue("bounty", b.id, true, true)
	ns.UI.RefreshSoon()
	return true
end

---------------------------------------------------------------------------
-- Claiming: called for every resolved world PvP kill
---------------------------------------------------------------------------

-- Full name match ("Legs Dogman"); a report with just a first name matches any surname.
local function matches(b, name, realm)
	return SG.sameName(b.target, name)
end

local function better(new, old)
	if not old then
		return true
	end
	if new.t ~= old.t then
		return new.t < old.t
	end
	return new.claimer < old.claimer
end

function Bounty.OnKill(guid, name, realm, zone, kind)
	if not name or (kind ~= "me" and kind ~= "pet") then
		return
	end
	local bounties, claims = db()
	for id, b in pairs(bounties) do
		if Bounty.State(b) == "open" and matches(b, name, realm) then
			local c = { id = id, claimer = SG.myName, t = SG.now(), guid = guid, victim = name, zone = zone or "" }
			seal(c, CFIELDS, "C")
			if better(c, claims[id]) then
				claims[id] = c
				ns.Sync.Enqueue("claim", id, true, true)
				local pays = Bounty.Owes(b, c) and ((" %s pays it out."):format(payer())) or ""
				ns.UI.Notice("Spy eliminated!", "gold", name .. "  ·  Reward: " .. SG.rewardText(b.reward), (pays:gsub("^ ", "")))
				SG.print(("You eliminated corporate spy %s. Reward: %s.%s"):format(name, SG.rewardText(b.reward), pays))
			end
		end
	end
	ns.UI.RefreshSoon()
end

---------------------------------------------------------------------------
-- Receiving
---------------------------------------------------------------------------

function Bounty.Receive(raw, sig, sender)
	local b = decodeBounty(raw, sig)
	if not b then
		return
	end
	ns.Sync.MarkHeard("bounty", b.id, b.u)
	if SG.IsOfficer(b.poster) == false then
		return -- the poster is in the guild but not an officer
	end
	local bounties = db()
	local old = bounties[b.id]
	if old and b.u <= old.u then
		return
	end
	bounties[b.id] = b

	local fresh = SG.now() - b.u < NEWS_WINDOW
	if b.status == "open" and not old and SG.now() < b.expires then
		if fresh then
			ns.UI.Notice("Corporate spy: " .. b.target, "red", "Reward: " .. SG.rewardText(b.reward),
				"Reported by " .. SG.shortName(b.poster) .. ". It's on sight.")
			SG.print(("Corporate spy reported: %s. Reward: %s. Reported by %s. It's on sight."):format(b.target, SG.rewardText(b.reward), SG.shortName(b.poster)))
		end
		if Bounty.Face(b.target) then
			Bounty.ShareFace(b.target) -- I've seen this one before: the guild gets their portrait
		end
	elseif b.status == "cancelled" and old and old.status == "open" and fresh then
		SG.print(("The spy report on %s was withdrawn."):format(b.target))
	end
	ns.UI.RefreshSoon()
end

function Bounty.ReceiveClaim(raw, sig, sender)
	local c = decodeClaim(raw, sig)
	if not c then
		return
	end
	ns.Sync.MarkHeard("claim", c.id, CLAIM_BASE - c.t)
	local bounties, claims = db()
	local b = bounties[c.id]
	if b then
		if not claimValid(b, c) then
			return
		end
		-- If this client knows the victim GUID, it must be the named target.
		local ok, _, _, _, _, _, name, realm = pcall(GetPlayerInfoByGUID, c.guid)
		name = ok and SG.str(name)
		if name and not matches(b, name, SG.str(realm)) then
			return
		end
	end
	if not better(c, claims[c.id]) then
		return
	end
	local hadClaim = claims[c.id] ~= nil
	claims[c.id] = c

	if b and not hadClaim and c.claimer ~= SG.myName and SG.now() - c.t < NEWS_WINDOW then
		if SG.isCEO(SG.myName) and Bounty.Owes(b, c) then
			-- The CEO pays it: say so plainly.
			ns.UI.Notice("Spy reward to pay", "gold", ("Pay %s %s"):format(SG.shortName(c.claimer), SG.rewardText(b.reward)),
				("For %s. Mail it, then click the case on the Spies tab."):format(b.target))
			SG.print(("%s eliminated corporate spy %s. Pay them %s by mail, then click the case on the Spies tab."):format(
				SG.shortName(c.claimer), b.target, SG.rewardText(b.reward)))
		else
			ns.UI.Notice("Spy eliminated", "gold", SG.shortName(c.claimer) .. " took out " .. b.target,
				"Reward: " .. SG.rewardText(b.reward) .. ".")
			SG.print(("%s eliminated corporate spy %s (%s)."):format(SG.shortName(c.claimer), b.target, SG.rewardText(b.reward)))
		end
	end
	ns.UI.RefreshSoon()
end

---------------------------------------------------------------------------
-- Paying out: the CEO mails the reward, then marks it paid. His Spies tab shows TO PAY
-- until then; everyone sees PAID afterwards, and the winner gets a popup.
---------------------------------------------------------------------------

-- Rewards the CEO still has to pay, oldest first: { b, c, copper } (copper 0 for older
-- free-text rewards).
function Bounty.Unpaid()
	local bounties, claims = db()
	local out = {}
	for id, c in pairs(claims) do
		local b = bounties[id]
		if claimValid(b, c) and Bounty.Owes(b, c) and not Bounty.Paid(id) then
			out[#out + 1] = { b = b, c = c, copper = SG.parseMoney(b.reward) or 0 }
		end
	end
	table.sort(out, function(x, y)
		return x.c.t < y.c.t
	end)
	return out
end

function Bounty.MarkPaid(id)
	local b = db()[id]
	local state, c
	if b then
		state, c = Bounty.State(b)
	end
	if state ~= "claimed" then
		return false, "That spy hasn't been eliminated."
	elseif not Bounty.Owes(b, c) then
		return false, "That report had no reward to pay."
	elseif not Bounty.MayPay(b, SG.myName) then
		return false, "The CEO pays spy rewards, so nobody gets paid twice."
	elseif Bounty.Paid(id) then
		return false, "That reward is already marked paid."
	end
	local p = { id = id, by = SG.myName, t = SG.now() }
	seal(p, PFIELDS, "D")
	paidDb()[id] = p
	ns.Sync.MarkHeard("paid", id, 1)
	ns.Sync.Enqueue("paid", id, true, true)
	ns.UI.RefreshSoon()
	return true, ("Marked the %s reward for %s as paid to %s."):format(SG.rewardText(b.reward), b.target, SG.shortName(c.claimer))
end

-- /gnomes spy paid <name>: the newest unpaid reward for that spy.
function Bounty.MarkPaidFor(target)
	local best
	for id, b in pairs(db()) do
		local state, c = Bounty.State(b)
		if SG.sameName(b.target, target) and state == "claimed" and Bounty.Owes(b, c) and not Bounty.Paid(id)
			and (not best or b.created > best.created) then
			best = b
		end
	end
	if not best then
		return false, ("No unpaid spy reward for %s."):format(target)
	end
	return Bounty.MarkPaid(best.id)
end

-- A guildmate's D message.
function Bounty.ReceivePaid(raw, sig)
	local p = decode(raw, sig, PFIELDS, PNUM, "D")
	if not p or p.by == "" or p.t > SG.now() + 600 then
		return
	end
	ns.Sync.MarkHeard("paid", p.id, 1)
	local store = paidDb()
	if store[p.id] then
		return
	end
	local bounties, claims = db()
	local b, c = bounties[p.id], claims[p.id]
	if b and not Bounty.MayPay(b, p.by) then
		return
	end
	store[p.id] = p
	if b and c and c.claimer == SG.myName and SG.now() - p.t < NEWS_WINDOW then
		ns.UI.Notice("Reward paid", "gold", ("%s for %s"):format(SG.rewardText(b.reward), b.target),
			("From %s. Check your mail."):format(SG.shortName(p.by)))
	end
	ns.UI.RefreshSoon()
end

---------------------------------------------------------------------------
-- Load: verify stored records, drop old ones, tell the player what's open.
---------------------------------------------------------------------------

---------------------------------------------------------------------------
-- Faces: the class and race of enemy players, for spy portraits.
--
-- The game only describes a player while they're near you (target, mouseover,
-- nameplate), and a spy report holds just the name. So every enemy player the addon
-- sees is remembered (kept 30 days), and anyone who sees a reported spy shares their
-- look, and where and when they saw them, with the guild (every 5 minutes at most):
--   E|version|name|class|race|sex|zone|seenAt|seenBy   (not signed: it's only a portrait
--   and a "last seen" line)
-- Older versions ignore E messages.
---------------------------------------------------------------------------

local FACE_KEEP = 30 * 86400
local FACE_MAX = 600 -- looks kept, newest first (reported spies are always kept)
local SEEN_SHARE_EVERY = 300 -- a spy's whereabouts go to the guild at most this often
local faceShared = {} -- name -> true once shared (or heard) this session
local seenShared = {} -- name -> GetTime() of the last sighting shared or heard

local function faces()
	SG.db.faces = SG.db.faces or {}
	return SG.db.faces
end

local function plainValue(v)
	if v == nil or SG.secret(v) then
		return nil
	end
	return v
end

-- The stored record for a name (the game may spell it differently), and its key.
local function findFace(name)
	if not name or name == "" then
		return nil
	end
	local all = faces()
	if all[name] then
		return all[name], name
	end
	for key, v in pairs(all) do
		if SG.sameName(key, name) then
			return v, key
		end
	end
end

-- Class file ("ROGUE"), race file ("Gnome", "NightElf") and sex (2 male, 3 female), or nil.
function Bounty.Face(name)
	local f = findFace(name)
	if f then
		return f.class, f.race, f.sex
	end
end

-- Where a spy was last seen: zone, time and the guildmate who saw them; or nil.
function Bounty.LastSeen(name)
	local f = findFace(name)
	if f and f.st then
		return f.sz, f.st, f.sb
	end
end

-- Sync version of a face record: a newer sighting replaces an older one.
function Bounty.FaceVersion(name)
	local f = findFace(name)
	return f and f.st or 1
end

-- Returns true when this is newer than the sighting we had.
local function noteSighting(name, zone, t, by)
	if not name or not t then
		return false
	end
	local f, key = findFace(name)
	if f and f.st and f.st >= t then
		return false
	end
	f = f or {}
	f.sz, f.st, f.sb = zone, t, by
	f.t = math.max(f.t or 0, t)
	faces()[key or name] = f
	return true
end

-- Returns true when this changed what we knew.
local function noteFace(name, class, race, sex)
	if not name or (not class and not race) then
		return false
	end
	local all = faces()
	local f = all[name] or {}
	local changed = (class and f.class ~= class) or (race and f.race ~= race) or (sex and f.sex ~= sex) or false
	f.class, f.race, f.sex, f.t = class or f.class, race or f.race, sex or f.sex, SG.now()
	all[name] = f
	return changed and true or false
end

function Bounty.FaceMessage(name)
	local f = findFace(name)
	if not f or (not f.class and not f.race) then
		return nil
	end
	return ("E|%d|%s|%s|%s|%d|%s|%d|%s"):format(SG.VERSION, name, f.class or "", f.race or "", f.sex or 0,
		(tostring(f.sz or ""):gsub("|", "")), f.st or 0, (tostring(f.sb or ""):gsub("|", "")))
end

function Bounty.ShareFace(name)
	if faceShared[name] then
		return
	end
	faceShared[name] = true
	ns.Sync.Enqueue("face", name)
end

-- An enemy player near me: remember their look; share it if they're a reported spy.
function Bounty.NoteUnit(unit)
	local okP, isPlayer = pcall(UnitIsPlayer, unit)
	if not okP or plainValue(isPlayer) ~= true then
		return
	end
	local okE, enemy = pcall(UnitIsEnemy, "player", unit)
	if not okE or plainValue(enemy) ~= true then
		return
	end
	local name = SG.unitFullName(unit)
	if not name then
		return
	end
	local okC, _, class = pcall(UnitClass, unit)
	local okR, _, race = pcall(UnitRace, unit)
	local okS, sex = pcall(UnitSex, unit)
	local changed = noteFace(name, okC and SG.str(class) or nil, okR and SG.str(race) or nil, okS and SG.num(sex) or nil)
	if findOpen(name) then
		-- A reported spy: note where, and tell the guild (every few minutes at most).
		local _, before = Bounty.LastSeen(name)
		local okZ, zone = pcall(GetZoneText)
		noteSighting(name, okZ and SG.str(zone) or nil, SG.now(), SG.myName)
		local shared = seenShared[name]
		if not shared or GetTime() - shared > SEEN_SHARE_EVERY then
			seenShared[name], faceShared[name] = GetTime(), true
			ns.Sync.Enqueue("face", name)
		end
		if changed or not before or SG.now() - before > 60 then
			ns.UI.RefreshSoon()
		end
	end
end

-- A guildmate's E message: a spy's look, and (from 0.23) where and when they were seen.
function Bounty.ReceiveFace(name, class, race, sex, zone, seenAt, seenBy)
	if type(name) ~= "string" or #name < 2 or #name > 40 then
		return
	end
	class = class and class:match("^%u+$") or nil
	race = race and race:match("^%a+$") or nil
	sex = tonumber(sex)
	if sex ~= 2 and sex ~= 3 then
		sex = nil
	end
	faceShared[name] = true -- someone already told the guild
	local changed = noteFace(name, class, race, sex)
	seenAt = tonumber(seenAt)
	if seenAt and seenAt > SG.now() - FACE_KEEP and seenAt < SG.now() + 300 then
		zone = type(zone) == "string" and zone ~= "" and #zone <= 48 and zone or nil
		seenBy = type(seenBy) == "string" and seenBy ~= "" and #seenBy <= 48 and seenBy or nil
		if noteSighting(name, zone, math.min(seenAt, SG.now()), seenBy) then
			if SG.now() - seenAt < SEEN_SHARE_EVERY then
				seenShared[name] = GetTime() -- a fresh sighting: the guild already knows where
			end
			changed = true
		end
	end
	if changed and findOpen(name) then
		ns.UI.RefreshSoon()
	end
end

local faceWatcher
local function watchFaces()
	if faceWatcher then
		return
	end
	faceWatcher = CreateFrame("Frame")
	faceWatcher:RegisterEvent("PLAYER_TARGET_CHANGED")
	faceWatcher:RegisterEvent("UPDATE_MOUSEOVER_UNIT")
	faceWatcher:RegisterEvent("NAME_PLATE_UNIT_ADDED")
	faceWatcher:SetScript("OnEvent", function(_, event, unit)
		if event == "PLAYER_TARGET_CHANGED" then
			Bounty.NoteUnit("target")
		elseif event == "UPDATE_MOUSEOVER_UNIT" then
			Bounty.NoteUnit("mouseover")
		elseif unit then
			Bounty.NoteUnit(unit)
		end
	end)
end

function Bounty.Load()
	SG.db.bounties = SG.db.bounties or {}
	local now0 = SG.now()
	for name, f in pairs(faces()) do
		if type(f) ~= "table" or now0 - (f.t or 0) > FACE_KEEP then
			faces()[name] = nil
		end
	end
	watchFaces()
	SG.db.claims = SG.db.claims or {}
	local bounties, claims = db()
	local now = SG.now()
	for id, stored in pairs(bounties) do
		local b = decodeBounty(stored.raw, stored.sig)
		if b and b.id == id then
			local state, c = Bounty.State(b)
			local at = closedAt(b, state, c)
			if at and now - at > KEEP then
				bounties[id], claims[id] = nil, nil
			else
				bounties[id] = b
			end
		else
			bounties[id] = nil
		end
	end
	for id, stored in pairs(claims) do
		local c = decodeClaim(stored.raw, stored.sig)
		if c and c.id == id then
			claims[id] = c
		elseif not (c and bounties[id]) then
			claims[id] = nil
		end
	end
	local store = paidDb()
	for id, stored in pairs(store) do
		local p = decode(stored.raw, stored.sig, PFIELDS, PNUM, "D")
		if p and p.id == id and bounties[id] then
			store[id] = p
		else
			store[id] = nil -- edited, or its report has been cleared away
		end
	end
	-- Every enemy player seen is remembered (so a spy reported later has a portrait).
	-- Busy zones would grow the saved file without end: keep the newest FACE_MAX.
	local all, list = faces(), {}
	for name, f in pairs(all) do
		list[#list + 1] = { name = name, t = f.t or 0 }
	end
	if #list > FACE_MAX then
		table.sort(list, function(a, b)
			return a.t > b.t
		end)
		for i = FACE_MAX + 1, #list do
			local name, spy = list[i].name, false
			for _, b in pairs(bounties) do
				if SG.sameName(b.target, name) then
					spy = true
					break
				end
			end
			if not spy then
				all[name] = nil
			end
		end
	end
	-- Give relays a moment, then mention open notices once.
	C_Timer.After(30, function()
		local n = Bounty.OpenCount()
		if n > 0 then
			SG.print((n == 1 and "1 corporate spy at large." or (n .. " corporate spies at large.")) .. " Type /gnomes to see them.")
		end
		-- The CEO: any spy rewards still to pay.
		if SG.isCEO(SG.myName) then
			local due, copper = Bounty.Unpaid(), 0
			for _, u in ipairs(due) do
				copper = copper + u.copper
			end
			if #due > 0 then
				SG.print(("%d spy reward%s to pay%s. They're marked TO PAY on the Spies tab."):format(#due, #due == 1 and "" or "s",
					copper > 0 and (" (" .. SG.coinText(copper) .. ")") or ""))
			end
		end
	end)
end

-- Used by /gnomes check: a signed notice and claim must round-trip, edits must fail.
function Bounty.SelfTest()
	local now = SG.now()
	local b = { id = makeId(now, "Test-Realm"), poster = "Test-Realm", target = "Fizzwick", reward = "50 gold",
		created = now, expires = now + DURATION, status = "open", u = now }
	seal(b, BFIELDS, "B")
	local c = { id = b.id, claimer = "Other-Realm", t = now, guid = "Player-1-0000", victim = "Fizzwick", zone = "Hillsbrad" }
	seal(c, CFIELDS, "C")
	local okB = decodeBounty(b.raw, b.sig) ~= nil and decodeBounty((b.raw:gsub("50 gold", "500 gold")), b.sig) == nil
	local okC = decodeClaim(c.raw, c.sig) ~= nil and decodeClaim((c.raw:gsub("Other", "Cheat")), c.sig) == nil
	local okM = matches(b, "fizzwick", "") and not matches(b, "Fizzbang", "")
	return okB and okC and okM
end

-- Drop notices from players the roster now shows aren't officers.
function Bounty.OnRoster()
	local bounties = db()
	for id, b in pairs(bounties) do
		if SG.IsOfficer(b.poster) == false then
			bounties[id] = nil
		end
	end
end
