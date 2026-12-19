# Smoking Gnomes Inc.

The guild's gnome-harvesting Production Report: a leaderboard for gnomes killed in world PvP, plus Corporate Spies (bounties) reported by officers.

## Install (guild members)
**With WowUp (recommended, updates itself):**
1. Install [WowUp](https://wowup.io) (version 2.24.0 or later supports WoW Forever) and make sure it has found your Forever install.
2. Go to **Get Addons → Install from URL** and paste this repository's GitHub link.
3. That's it. WowUp updates the addon whenever a new version is released.

**By hand:** download the latest `SmokingGnomes-vX.Y.Z-forever.zip` from this repository's **Releases** page and unzip it into `World of Warcraft\_forever_\Interface\AddOns\`.

Log in, then type `/gnomes` or click the addon button next to the minimap. If someone in the guild has a newer version, the addon tells you once per session.

## Job titles and salaries
Your title is based on lifetime **honorable** gnomes: a gnome counts unless it was grey to you (the game's own rule; at level 60, gnomes of level 47 and below are grey). Grey gnomes still score weekly points and count on the PvP tab, but they don't move you up the ladder. If the addon couldn't read a gnome's level, it counts as honorable. Gnomes from before 0.20 all count as honorable, since their levels weren't recorded.

| Honorable gnomes | Title | Salary per week |
|---|---|---|
| 0 | Unpaid Intern | - |
| 1 | Lab Assistant | - |
| 5 | Test Subject Handler | 10s |
| 10 | Field Harvester | 25s |
| 25 | Pharmacist | 50s |
| 50 | Senior Chemist | 75s |
| 75 | Lab Supervisor | 1g |
| 100 | Head of R&D | 1.5g |
| 150 | Regional Director | 2g |
| 250 | Chief Medical Officer | 3g |
| Guild master | CEO | - |

Your title shows on the Production Report, and in your tooltip to every guildmate running the addon. `/gnomes ranks` prints this table in game, and hovering "Your career" on the Lab Log shows it too.

## Company rules (for guild masters)
The addon works for any Horde guild. The guild master (the CEO) sets the house rules with `/gnomes company`, and every guildmate running the addon follows them:

| Rule | Command | Default |
|---|---|---|
| Officers: how many top guild ranks report spies, set the bonus and name the Employee of the Week | `/gnomes company officers 3` | the top 2 ranks |
| Payroll: whether job titles earn salaries | `/gnomes company payroll on` | off (on for <Smoking Gnomes>) |
| Pay scale: salaries as a percentage of the ladder below | `/gnomes company scale 50` | 100% |
| Payroll cap: the most a week's payroll may cost | `/gnomes company cap 25` | none |
| Employee of the Week in guild chat | `/gnomes company announce off` | on |

`/gnomes company` on its own shows the rules in force to anyone. Switching the payroll on starts it with the week running at the time, so nobody is owed salaries for earlier weeks. Without a payroll, job titles are for bragging rights and the Payroll button is hidden.

## Payroll
- **No work, no pay:** your salary is owed only for a week in which you harvested at least one honorable gnome. Inactive members cost nothing.
- After each weekly reset, the **Payroll** view lists last week's salaries: click the gold coin at the top of the window, or type `/gnomes payroll`. Everyone can see it.
- **The CEO (guild master) pays everyone**, by mail, then types `/gnomes payroll paid`. Everyone on that payroll gets a popup. Nothing is posted in guild chat. For now only the CEO can mark pay done, so nobody gets paid twice; officers who want to chip in deposit gold in the guild bank.
- The CEO's weekly memo lists **who to pay**: each employee owed a salary with the amount, the Employee of the Week bonus, the total, and the commands to type afterwards. Officers' memos point them to the guild bank instead. The memo shows once a week per character, so an alt logging in first doesn't use up the CEO's.
- Until last week's salaries and bonus are marked paid, the CEO also gets a chat reminder shortly after logging in (and just after the reset, if online then).
- The CEO's memo ends with **Staff**: how many guildmates run the addon, who started using it last week, and who played in the last 7 days without it. Characters whose guild rank or public note says "alt" are left out of that last list. "New" counts from the first time the CEO's addon heard of someone, from 0.26 on.
- The CEO is never on the payroll and can't be Employee of the Week.
- **Budget cap:** `/gnomes payroll cap 25` limits the payroll to 25g a week. Above that, every salary is cut by the same share and the Payroll view says so. `0` removes the cap.
- The first payroll covers the week the guild master switched it on (for <Smoking Gnomes>, the week ending 2 December 2026). Until that week ends, the Payroll view previews it.

Last week's top harvester (not counting the CEO) is **Employee of the Week** for the following week. They get a star on the board and a line in their tooltip.

Whoever won Employee of the Week most often in a month is **Employee of the Month** for the next month (a tie goes to more points). They get a gold medal by their name on every board and a line in their tooltip, and the Report tab's All time view names them where This week names the Employee of the Week. The first one is December 2026's, shown from January.

## Weekly memo
- The first time you log in after each weekly reset, a short memo pops up once: your gnomes and points last week, your place, your payday (or, if there wasn't one, why not), the Employee of the Week and any new Commendations. `/gnomes memo` shows it again. It's only shown to you; nothing is posted. It waits until you're out of combat, and skips weeks in which nobody harvested anything.

## Employee of the Week bonus
- After each weekly reset, the addon of the first guild master or officer online names last week's top scorer **Employee of the Week**. The guild master's addon posts it in guild chat, once, the next time they log in (one line a week; `/gnomes test eotw` shows the line without posting it).
- **Bonus:** officers set the weekly gold bonus with `/gnomes prize 50` (0 for none). It applies to the next winner, and to the latest one still unpaid. The CEO pays it by mail, then types `/gnomes paid`: guild chat gets a thank-you.
- Starts with the week ending 2 December 2026. Only the guild master and officers (the top two ranks) can name winners or set the bonus, and only the CEO can mark it paid; everyone's addon checks that against the guild roster. Every week's winner is kept, for a Hall of Fame later.

## Guildmates' kills
- Off by default. Switch on **Guildmates' kills** in Settings to get a popup when a guildmate running the addon harvests a gnome ("Lih Zaddi smoked Fizzwick, in Felwood"). Nothing is posted in guild chat.
- At most one of these popups a minute, however big the guild gets. Kills in between are counted, and the next popup shows the latest one with "Plus 3 more by the company". Your own kills always get their popup.

## Corporate Spies (bounties)
- **Who can post:** officers, which means the top two guild ranks unless the guild master changes it with `/gnomes company officers <n>`.
- **How to report one:** use the **Spies** tab: type the spy's full name, first and last (or leave it empty to use your current target), set the reward in the game's own gold and silver boxes, then click **Report**. Or type `/gnomes spy Legs Dogman 50g`. A first name alone isn't accepted: it could match someone else with that first name.
- **Who it can target:** any player, not just gnomes. Use `Name-Realm` for players from another realm.
- **Claiming:** the first guildmate to land the killing blow (or whose pet does) in the open world claims it automatically. If two claims arrive, the earlier kill wins. The addon checks that the claimed kill really was the named player whenever it can.
- **Rewards:** always an amount of gold (and silver), shown with the game's coin icons so nobody misreads it. No amount means bragging rights.
- **Collecting:** whoever lands the killing blow (you or your pet, open world) while the case is open claims it; the earliest kill wins. **The CEO pays every spy reward**, like salaries and bonuses, so nobody gets paid twice.
- **For the CEO:** a popup says who to pay as soon as a spy is eliminated ("Pay Lih 5g"), a chat line at login lists any rewards still due, they're on his weekly memo's pay list, and his Spies tab marks them **TO PAY**. Once he's mailed it, he clicks the case (or types `/gnomes spy paid Legs Dogman`) to mark it paid.
- **For everyone else:** the case says **ELIMINATED**, then **PAID** once the CEO has paid it, and the winner gets a popup. Cases still to be paid stay on the list past the weekly reset until they're paid.
- **The list:** withdrawn reports disappear straight away, expired ones after a day, and eliminated spies stay on the tab as trophies until the weekly reset.
- **Expiry:** reports expire after 7 days. The officer who reported a spy can withdraw it with shift + right-click on the Spies tab, or `/gnomes spy cancel Fizzwick`.
- **Portraits:** a spy shows their race icon (or class icon) once anyone in the guild running the addon has seen them up close (target, mouseover or nameplate). Reporting your current target includes their look straight away. The addon remembers enemy players it has seen for 30 days. Guildmates who were offline get the portrait with the case when they next log in. A spy the company has already harvested shows the gnome icon straight away (the male one, as kill records don't say which) until someone sees them up close.
- **Last seen:** once anyone running the addon spots a reported spy, the case says where and when ("Seen in Felwood, 20m ago"). Sightings go to the guild every 5 minutes at most per spy. **This shares your zone, with gank mode on or off:** when you see a reported spy up close (target, mouseover or nameplate), guildmates with the addon are told your name, the zone and the time. Nothing is sent when no reported spy is near.
- **What everyone sees:** a popup when a spy is reported or eliminated, a red "Corporate spy" line when hovering them in the world, and "Spies eliminated" in each player's tooltip on the board.
- Notices and claims are signed and relayed the same way as kill counts, so people who were offline still get them.

## Recruiting race (officers)
Human Resources runs a race between the officers: whoever brings in the most new employees. The CEO (guild master) is the referee and pays the prizes; his own invites only count toward the company total.
- **Goals:** the CEO sets them, e.g. `/gnomes hiring goal 10 100`: the first officer to 10 recruits wins 100g. Up to 4 goals at once (10, 25, 50 ...). The first goal starts the race; `/gnomes hiring start 3` also counts invites from the last 3 days (up to 14), until a goal has been won.
- **Who gets the credit:** the officer who invited them, read from the guild's own log (Guild → Log), so it works even when the recruit doesn't run the addon. Any officer running the addon reads the log and shares what it finds.
- **What counts:** a recruit counts once they've reached level 20, been in the guild for 7 days and the CEO has approved them. Below the level they're "in training": they show on the board but never reach the CEO's approval list, so inviting people who never play wins nothing. The CEO changes the level with `/gnomes hiring level 30` (1 for any level); officers get a popup when it changes. Someone who'd been in the guild before, or a new character on an account that already has one in the guild, is flagged and doesn't count. Leaving during the 7 days ends it.
- **Approving:** the CEO's Report tab, **Hiring** view, lists recruits past their 7 days under the officers. Click one to approve it; shift + right-click strikes it (an alt, or someone who wasn't really recruited). A chat line at login says when new ones are waiting, and his weekly memo lists them. `/gnomes hiring approve <name>` and `/gnomes hiring strike <name>` do the same.
- **Winning:** the first officer whose approved recruits reach a goal wins it. Everyone gets a popup; the CEO mails the prize, then types `/gnomes hiring paid`, and the winner gets a "prize paid" popup.
- **What officers see:** a popup when someone they invited joins, and when the CEO approves one. The Hiring view ranks the officers by approved hires, with those on trial or in training beside them; hover an officer for their recruits. Nothing is posted in guild chat.
- `/gnomes test hiring` prints what your client reads from the guild log and shows the "New hire" popup. Nothing is recorded or sent.

## Contests
The CEO (guild master) runs timed hunts with a prize: a "Night Elf Druid Hunt" tonight, a "Gnome Harvest" all weekend.
- **Setting one up:** PvP tab, **Contest** view, **NEW CONTEST** (or `/gnomes contest new`). The form has three rows: the target race and class (one of each, or "Any"; every race and class the Alliance plays on Forever, Skyborne and Shaman included), when it starts (now or up to 24 hours later) and how long it runs (1 hour to a week), and the prize in gold with a "fair fights only" switch. The name comes from the targets. One contest runs at a time.
- **Scoring:** killing blows by you or your pet on the targets, in the open world (not battlegrounds), during the contest. Points are the weekly board's: fair fights score more. With "fair fights only" on, grey kills don't count at all. Ties go to more kills, then to whoever got there first. Group assists don't count; a groupmate running the addon scores their own killing blows.
- **The CEO is the referee:** he doesn't compete, and his own kills only add to the company total. He can end a contest early (**END NOW**) or call off one that hasn't started.
- **Popups:** when a contest is set for later, when it starts (or when you log in during one), on each of your contest kills ("Druid Hunt: 2nd, 0.5 behind Grimtusk"; on a gnome kill this replaces the line under "Gnome smoked!"), and for the winner, two minutes after the end. Nothing is posted in guild chat.
- **The prize:** the CEO's addon names the winner. He mails the gold, then clicks the winner's row (marked TO PAY) or types `/gnomes contest paid`; the winner gets a popup. Unpaid prizes are on his weekly memo and in a chat reminder at login.
- **The Contest view** is on the PvP tab, next to Players and Zones. It shows the contest that's coming up or running, or "No contest on" (the CEO starts one there). Once a contest is over it's gone from the view; the winner's popup and the CEO's prize to-do stay.
- Only players on this version or later take part; older copies ignore contest records.

## Company quota
One weekly goal for the whole company, so every gnome counts for something even if you'll never top the board.
- **Setting it:** the CEO types `/gnomes quota 50 50`: 50 gnomes this week, a 50g bonus. It repeats every week until he changes it or types `/gnomes quota off`. Only the CEO sets it.
- **What counts:** every gnome anyone in the company harvests that week (the CEO's too). The Report tab's This week view shows a gold **Company quota** bar under your own (44 / 50 gnomes, 6 to go), and the footer says the bonus and how many have chipped in. Hover the bar for the names and this week's hunts ("Hunts this week: 2, bringing in 11 gnomes").
- **Met:** everyone gets a **QUOTA MET** toast. The bonus is shared evenly by everyone who chipped in that week: a gnome or an assist (not the CEO, who pays it). It goes on his weekly memo's pay list ("Quota: 10 staff, 5g each"); once mailed, `/gnomes quota paid`. `/gnomes quota last` lists who chipped in last week.
- Nothing is posted in guild chat.

## Hunts (officers)
An officer gets people out hunting together. No prizes, nothing to set up.
- **Calling one:** an officer (or the CEO) clicks **CALL A HUNT**, under the Report page's description on This week (or types `/gnomes hunt`). A short form asks **where** (the zone you're in, or one of the company's top hunting grounds from the Zones view), **when** (now, or in 30 minutes, 1 or 2 hours) and **for how long** (1 or 2 hours). It starts on here, now, one hour, so **CALL THE HUNT** right away is two clicks. Contests stay on the PvP tab; hunts are on This week.
- **One at a time:** a planned or running hunt is the one hunt on for the whole company; once it ends, an officer can call the next right away. **END** on the band (or `/gnomes hunt end`) ends it early, or calls off one that hasn't started (everyone who got the call is told).
- **The call:** everyone with the addon gets a callout ("Lih Zaddi initiated a hunt", or "Lih Zaddi called a hunt · Riverglades · 22:40 to 23:40" for a planned one) and a toast with a **JOIN** button that whispers the leader for an invite. A planned hunt calls again when it starts. Nobody gets them in a dungeon or battleground or in combat; they come once they're out, while the hunt is still on. The leader gets the callout too, a toast that opens the page, and another when a planned hunt starts.
- **On the Report page:** the hunt takes the Employee of the Week band's place on This week: "Hunt in Riverglades at 22:40 · starts in 58m" while it's planned, then "Hunt in Riverglades", who's leading, the gnomes so far and the time left, with **JOIN** (or **END** for the leader). JOIN works before it starts, so the leader can invite people ahead of time.
- **The result:** the hunt counts the company's gnomes harvested in that zone while it runs. Afterwards the leader and everyone who scored in it get a **HUNT OVER** toast (7 gnomes in 60 minutes by 5 staff, and where the quota stands if one is set). Hunts feed the company quota: their gnomes count, and everyone in the hunting group running the addon gets an assist for the group's kills, so they chip in for the bonus too.
- **The CEO's memo** lists the hunts each officer led last week.

## The CEO's reminder
Once a day, about a minute after the CEO logs in, a **CEO TO-DO** toast says if there's no contest this week or no company quota set yet. **START** opens the contest form. Nothing shows once both are in place.

## Staff survey
R&D asks the staff what to build next. The question ships with the addon, so nobody has to set anything up.
- **Voting:** about a minute after you log in, the survey pops up once per account (it waits until you're out of combat and the weekly memo and the bulletin are out of the way). Tick as many options as you like and **CAST VOTE**; **CHANGE VOTE** works until it closes. Later, the small survey tab at the end of the tab row (with a gold dot until you've voted) or `/gnomes survey` opens it.
- **One ballot per account:** voting on an alt changes the account's ballot instead of adding one. Each ticked option gets one vote from it.
- **Results:** shown after you vote, and to everyone once it closes, for a week: the votes for each option and how many ballots were filed. Votes are signed and relayed like kill counts, so people who were offline still get them. Nothing is posted in guild chat.
- **Older copies:** a ballot with one tick counts everywhere. One with several ticks only shows on copies from 0.27.1 on; 0.27.0 skips it until it's updated.
- The first survey, "What should the lab build next?", closes on 22 December 2026.
- **Built options leave:** Company quota was built in 0.27.1, so it's off the ballot and its votes don't count. Anyone whose only tick was Company quota gets the survey once more to pick again. Copies on 0.27.0 still show it until they update.

## Company bulletin
- After each update, a small note slides in at the top of the screen once, about 40 seconds after you log in (after the weekly memo, never in combat): **NEW FROM R&D**, how many changes, and how many jobs are yours. It blocks nothing and fades after 15 seconds (it stays while the mouse is over it). **READ** (or a click anywhere on it) opens the bulletin card; right-click puts it away.
- The card lists **What's new**, one line each, and what to do about it. The guild master gets a **CEO to-do** list (commands to type, the CEO's decisions) and officers get theirs, above the to-dos for everyone. Each is shown once per account, and an alt seeing the news first doesn't use up the CEO's list. Someone who skipped versions gets the notes for all of them.
- `/gnomes news` opens the latest card again. A fresh install starts with the welcome page instead.
- Every release has one: the release build refuses a version without its bulletin notes (`News.NOTES` in Core.lua).

## Repeat customers
- Every gnome kill is shared with the guild as a small signed record.
- Hovering an Alliance player shows "Smoked by the company: 3×", plus who has killed them most often. Regulars get a label: Repeat customer (3), Loyal patient (10), Lifetime subscriber (25).
- The **Lab Log** shows the same count next to each of your kills.
- When you log in, guildmates send only the kills made since you were last online. Your addon tells them when that was, for the character you're on; it doesn't say when you played your others.
- Counting starts with version 0.8.0. Earlier kills aren't included.

## Commendations
The **Lab Log** has two views: **Harvests** (your recent kills and career) and **Commendations**. Type `/gnomes commendations` to open it there.

| Row | Commendation | How |
|---|---|---|
| Output | First Day on the Job | Harvest your first gnome |
| | Quota Met | 10 gnomes |
| | Overtime | 50 gnomes |
| | Productivity Bonus | 100 gnomes |
| | Shareholder Value | 250 gnomes |
| Field work | Bulk Order | 3 gnomes within 5 minutes |
| | Senior Management | A level 60 gnome, at level 60 |
| | Customer Retention | The same gnome 5 times |
| | Field Trip | Gnomes in 10 different zones |
| | Hostile Takeover | A gnome in an Alliance capital or starting zone |
| Corporate | Employee of the Week | Be the week's top scorer |
| | Whistleblower | Collect a Corporate Spy bounty |
| | Diversified Portfolio | 100 Alliance kills in the open world |
| | ??? | Hidden until you earn it |
| | Chief Medical Officer | Reach the top of the job ladder (250 honorable gnomes) |

- Earning one shows a popup, after the kill popup. Nothing is posted in guild chat.
- A **gold star** marks the first guildmate to earn each one. Hover a badge to see when and where you earned it, your progress, and who else has it.
- Guildmates see "Commendations: 7 of 15" in your tooltip.
- **From before this version:** the first time you log in with it, you get every commendation your saved data already proves, marked "earned before records began". Those never count as firsts. Zones and kill times only go back as far as the addon has kept them (your last 25 kills and 30 days of company kills).
- Commendations travel in your signed record, like your kill counts. Guildmates check that they add up (Quota Met needs 10 gnomes), and they never go away.

## Guild crest
The window and popups use the logo file. `/gnomes crest` shows what the game itself gives for the guild's tabard emblem, large, and prints its file number and colours, which is what the logo is rebuilt from. `/gnomes crest on` tries drawing that live crest in the window instead, and `/gnomes crest off` switches back.

## Gank mode
Turn it on with `/gnomes gank`, shift-click on the minimap button, the Settings view, or a key (Key Bindings → Smoking Gnomes Inc.).
- Enemy gnomes you see (nameplates, mouseover or target) get a **"Gnome spotted"** popup with a short ping, plus how often the company has smoked them. Corporate spies of any race get a red **"Corporate spy spotted"**.
- A small panel lists everyone spotted in the last 3 minutes. **Click a name to target that player.** The **"Target the last spotted gnome"** key binding does the same.
- The panel also lists, quietly, gnomes that **your party or raid has targeted** ("Molly's target") and gnomes that **guildmates in your zone spotted** ("Molly · 2m ago"). Clicking only reaches about 100 yards, so these may be out of range. Hover a row for details.
- Your own gnomes always come first. At most 3 guildmates' spots are listed; the rest are counted in the header ("+5 guild"). Switch guild spots off in Settings if you only want your own.
- Drag the corner of the panel to resize it (outside combat): wider for long names, taller for up to 12 names.
- Each player is called out at most once every 3 minutes. Battlegrounds and arenas are ignored.
- Targeting always needs your click or key press. Addons can't choose a target by themselves, the same as Next!. The list can't change during combat, so it updates when the fight ends.

## Settings
Click the cog in the window header, or type `/gnomes settings`: window size (70–150%, or drag the window's corner; the gank panel sizes separately by its own corner), window width (100–150%: a wider window gives long names and goals room; a name that still doesn't fit shows the first name and the surname's initial, like "Zul'mara S.", and hovering the row shows it in full), background opacity, gank mode, callout sound, popups and the minimap button. **Done** goes back to the tab you were on, and **Slash commands** at the bottom lists the commands.

Long lists (Production Report, PvP, Payroll, spies) scroll with the mouse wheel; your own line stays pinned at the bottom when it's off the page.

## Rules
- **Gnome:** your killing blow (or your pet's) on a player whose race is Gnome.
- **Assist:** a gnome killed by someone in your party or raid, or a gnome that dies near you while you're awarded honor for it (you helped, even if the killer isn't grouped with you). Assists score no points and are used only to break ties.
- **PvP tab:** every Alliance player you (or your pet) kill in the open world, gnome or not, this week and lifetime. It's for general PvP stats; points, titles and Employee of the Week still come from gnomes only. Counting starts from version 0.17; earlier kills there are only your gnomes. Its **Zones** switch shows the hunting grounds: zones ranked by company gnome kills this month and all time (counted from 0.22). Hover a zone for this month's hot spot, in map coordinates. From 0.22 every harvest also records where on the map it happened.
- **World PvP only:** kills in battlegrounds and arenas don't count.
- **Weekly points:** the Production Report's "This week" view ranks by points. Each gnome scores by its level against yours, so a fair fight is worth the same at level 20 as at 60:

  | The gnome is… | Points |
  |---|---|
  | your level or higher | 1.25 |
  | 1–5 levels below you | 1 |
  | 6–10 levels below | 0.5 |
  | 11 or more below | 0.25 |

  Ties go to more gnomes, then more assists. Lifetime totals and job titles still count gnomes. Kills from before points arrived count 1 point each. `/gnomes points` prints this table in game.
- **Weekly reset:** at the server's weekly reset. Last week's top scorer is Employee of the Week, shown in the window header.

## How sync works
- Numbers travel over the hidden guild addon channel. Nothing appears in guild chat.
- After a kill, your addon sends your numbers to everyone online.
- When someone logs in, the players online pass along what changed while that person was offline, including the kills they missed. The first login of each week gets everyone's numbers in full, which mends anything a dropped message left out. Hover a name to see whether you heard from them directly or "through guildmates".
- New kills go ahead of anything else waiting to be sent, so guildmates hear about them within seconds even in a big guild.
- If you reinstall or move to a new PC, the guild sends your numbers back to you within about a minute of logging in.

## Anti-tamper
- Each player's numbers are stored and sent as one signed record. Editing the saved file, or sending numbers with a `/run` script, breaks the signature, and every other player throws that update away.
- If your own saved file has been edited, your addon resets your numbers and takes your real ones back from the guild.
- Other players also check that each update makes sense: numbers can't go down, and they can only go up at roughly a kill every 30 seconds since the last update, with a cap of 100 per update. Anything else is rejected and shows up in that player's tooltip.
- Hovering a name shows the last gnome they killed, so made-up kills are easy to question.
- Because the addon code is readable, someone determined could still work around this. It stops casual cheating; it can't stop all cheating.

## Commands
| Command | Effect |
|---|---|
| `/gnomes` | Open or close the leaderboard |
| `/gnomes stats` | Print your numbers |
| `/gnomes status` | Check it's working: kills seen this session, guildmates with the addon heard from, version |
| `/gnomes board` | Print this week's top 10 in chat |
| `/gnomes points` | How weekly points work |
| `/gnomes standings` | Show the login message again: this week's top 3, your place, and the Employee of the Week (it appears by itself about 30 seconds after you log in; switch it off in Settings) |
| `/gnomes prize <gold>` | Officers: set the weekly bonus (0 for none) |
| `/gnomes paid` | CEO: mark the latest bonus as paid |
| `/gnomes welcome` | Show the short how-it-works page again (it opens by itself the first time) |
| `/gnomes commendations` | Open the Lab Log on your commendations |
| `/gnomes memo` | Show last week's memo again |
| `/gnomes demo` | Fill the window with a made-up company for screenshots, staffed with made-up names (yours included). Nothing is saved or sent, and guild news that arrives meanwhile is filed when it ends; it ends on `/gnomes demo`, closing the window or combat |
| `/gnomes ranks` | Every job title, the honorable gnomes it takes and its weekly salary, with your place marked |
| `/gnomes payroll` | Open the Payroll view: last week's salaries |
| `/gnomes payroll paid` | CEO: mark last week's payroll as paid |
| `/gnomes payroll cap <gold>` | CEO: weekly payroll budget (0 for no cap) |
| `/gnomes company` | The company rules; the CEO changes them (officers, payroll, scale, cap, announce) |
| `/gnomes spies` | List suspected corporate spies in chat |
| `/gnomes spy <full name> [gold]` | Officers: report a corporate spy, e.g. `Legs Dogman 50g` (leave the name out to use your target) |
| `/gnomes spy cancel <name>` | Officers: withdraw your report |
| `/gnomes spy paid <name>` | CEO: mark an eliminated spy's reward as paid |
| `/gnomes hiring` | Open the recruiting race (Report tab, Hiring view) |
| `/gnomes hiring goal <recruits> <gold>` | CEO: add a recruiting goal, or change its prize; the first one starts the race |
| `/gnomes hiring remove <recruits>` | CEO: remove a goal nobody has won yet |
| `/gnomes hiring start <days>` | CEO: count officers' invites from that many days back (0 to 14) |
| `/gnomes hiring level <level>` | CEO: the level recruits must reach to count (20 unless set; 1 for any level) |
| `/gnomes hiring approve <name>` / `strike <name>` | CEO: approve a recruit past their 7 days, or strike one |
| `/gnomes hiring paid` | CEO: mark the latest recruiting prize as paid |
| `/gnomes contest` | The PvP tab's Contest view: the contest that's on, or "No contest on" (the CEO starts one there) |
| `/gnomes contest new` | CEO: the form to start a contest (targets, start, length, prize) |
| `/gnomes contest end` | CEO: end the running contest now, or call off one that hasn't started |
| `/gnomes contest paid` | CEO: mark the latest contest prize as paid |
| `/gnomes quota` | The company quota: where it stands this week and who chipped in (`last`: last week's) |
| `/gnomes quota 50 50` | CEO: set the weekly quota (gnomes) and its bonus (gold); it repeats each week. `off` stops it, `paid` marks last week's bonus paid |
| `/gnomes hunt` | Officers and the CEO: the form to call a hunt (where, when, how long; `end` ends or calls off yours). Everyone: opens the Report page, where JOIN asks for an invite |
| `/gnomes survey` | Open the staff survey: vote on what R&D builds next, or see the results |
| `/gnomes news` | The company bulletin: what the last update changed, and your to-dos |
| `/gnomes who` | Officers: who in the guild has the addon and which version, plus guildmates online without it and how many have never been seen with it |
| `/gnomes toast` | Turn popups on or off |
| `/gnomes gank` | Gank mode on or off |
| `/gnomes settings` | Window size, background opacity and switches |
| `/gnomes minimap` | Hide or show the minimap button (left-click opens the window, right-click shows commands, drag to move) |
| `/gnomes help` | List all commands in chat and open the Commands view (also under Settings › Slash commands) |
| `/gnomes crest` | Show the guild crest large with its exact colours (for screenshots) |
| `/gnomes crest on` / `off` | Try the live guild crest instead of the logo file, or switch back |
| `/gnomes killlog` | The last 20 kill signals this session: deaths near you, honor awards, party kills, and what was credited |
| `/gnomes tipdebug` | Print what the tooltip hook sees for the next 5 players you hover |
| `/gnomes version` | Show your version, and whether a newer one is out |

## Releasing a new version (maintainers)
1. Commit the changes.
2. Tag the commit and push the tag: `git tag v0.9.1` then `git push origin main v0.9.1`.
3. GitHub Actions builds `SmokingGnomes-v0.9.1.zip`, writes the version into the `.toc`, and publishes the release. WowUp users get it automatically.

Keep `## Version: @project-version@` in the `.toc`; the release build fills it in.
| `/gnomes sync` | Ask the guild for fresh numbers |
| `/gnomes test` | Show a fake kill popup. Your numbers don't change. |
| `/gnomes test promo` | Show a fake promotion popup |
| `/gnomes test commendation` | Show a fake commendation popup. Nothing is earned. |
| `/gnomes test contest` | Show a fake contest kill popup. Nothing is recorded. |
| `/gnomes test news` | Show the update toast for the latest bulletin. Nothing is marked seen. |
| `/gnomes test hiring` | Print the guild log's recent joins and who invited them, and show a fake "New hire" popup. Nothing is recorded. |
| `/gnomes check` | Self-test the anti-tamper signing |

## Test plan (before sharing)
1. `/console scriptErrors 1`, then `/reload`. You should see no Lua errors.
2. `/gnomes check`. You should see "Check passed".
3. `/gnomes test`. You should see a "Gnome smoked!" popup with the guild logo, and "Test Gnome (test)" under **My kills**.
4. With two guild members online who both have the addon: each should appear on the other's board within about 20 seconds of logging in.
5. Relay: player A kills a gnome while player B is online and player C is offline. When C logs in, A's kill should appear on C's board even if A has logged off.
6. Kill a real gnome in the open world. Check the popup, the board, and that a guildmate sees your new count.
7. Corporate spies: an officer reports one. A guildmate online should get the popup and see it on the **Spies** tab. Kill the spy and check that both of you see it as eliminated.
8. Commendations: open the Lab Log and switch to **Commendations**. Badges you've already earned show in colour, the rest grey with progress. Hover a few. `/gnomes test commendation` shows the popup. Kill 3 gnomes within 5 minutes: the Bulk Order popup should follow the third kill popup, not cover it.
