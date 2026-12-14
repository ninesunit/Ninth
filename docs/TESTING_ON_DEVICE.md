# Testing on the phone

Every build: install, run the checklist for the current phase, then send Claude either
screenshots or a bug report (Ninth › Report a bug → paste).

## Getting a build (easiest: Releases)

Every time Claude updates the app and CI goes green, a **test release** appears automatically.

1. On your iPhone open **Safari** → `github.com/ninesunit/Ninth/releases`.
2. The newest **Ninth x.y.z beta N (abc1234)** is at the top (marked *Pre-release*).
3. Under **Assets**, tap `Ninth-x.y.z-abc1234.ipa` → **Download**.
4. **Files › Downloads** → long-press the `.ipa` → **Share › FlareStore** (or import it from inside
   FlareStore) → install. Installing over the old Ninth keeps your data.
5. If FlareStore can't sign it, use the `…-nowidgets.ipa` from the same release and tell Claude.
6. Check: Ninth › Settings › **Version** ends in the same 7-character code (`abc1234`) as the release.

Only the 5 newest test releases are kept. Real phase releases (`v0.1.0`, `v0.2.0`…) stay forever.

**Backup route** (if a release is missing): Safari → repo → **Actions** → newest green **Build** →
**Artifacts** → `Ninth-ipa` (a zip with both IPAs; tap it in Files to unzip).

---

## Phase 0 checklist

Tick each, screenshot anything ❌ or weird.

### 1. Install + first launch
1. Install the IPA with FlareStore. Open **Ninth**.
2. ✅ Home opens in about a second with the egg and "Morning/Afternoon/Evening, Nines".
3. ✅ A **Capability check** sheet pops up by itself (first launch of every new build).
4. 📸 **Screenshot the whole list** (scroll to get everything). This is the most important
   thing in Phase 0: it tells us what FlareStore's signing allows.
5. Tap **Allow notifications** → allow. Tap **Send test notification (5 s)**, lock the
   phone → ✅ a notification from Ninth arrives.
6. Tap **Test Live Activity (2 min)** → ✅ a countdown on the lock screen / Dynamic Island.
7. Tap **Done**.

### 2. Widget
1. Long-press the home screen › **+** › search "Ninth" › add the small widget.
2. ✅ It shows "Ninth · Still an egg 🥚".
3. ✅ If it says "Seen you … ago", the App Group works. If it says "No App Group", note it.
4. Back in Ninth: Home › Capability check › **Run check again** → *Widget* should be ✅.

### 3. AI Lab (Wi-Fi!)
1. Home › **AI Lab** › *Qwen2.5 1.5B* › **Get** › confirm. (~1.1 GB. Keep Ninth open.)
2. ✅ Progress bar moves, then "Checking file integrity…", then it appears under
   *On this phone*.
3. Tap **Load**. ✅ "Loaded" within ~10 s. Note the *RAM used by model* number.
4. Tap **Run** with the box empty. ✅ Ninth introduces itself; a big *tokens/sec*
   number appears.
5. 📸 Screenshot the tokens/sec + *Model details* section.
6. Type your own question, **Run** again. ✅ Sensible answer.
7. If the app **closes** while loading or running: just reopen it — Home shows an orange
   note about the last session. Then do step 4 of section 5.
8. Optional: try *Qwen2.5 0.5B* too and compare tokens/sec.

### 4. Debug screen
1. Home › ⚙️ › tap **Version** 7 times → ✅ a **Debug** row appears.
2. Open it. ✅ Memory, flags, AI status, logs are there.
3. 📸 Screenshot the *Memory & power* section.

### 5. Bug report
1. Home › **Report a bug** › type anything › **Create report + copy**.
2. ✅ "Copied!" appears. Paste into Claude Code (or Notes) → a Markdown report.
3. ✅ Files app › *On My iPhone* › *Ninth* › *Logs* contains `bug-….md` and `ninth.log`.

### What to send Claude after Phase 0
- Screenshot(s) of the capability check.
- tokens/sec + RAM numbers from the AI Lab.
- Which IPA installed (normal or `-nowidgets`).
- A bug report if anything failed.

---

## Phase 1a checklist (version 0.2.0)

### 1. Starter
1. Install the new IPA over the old one (your Phase 0 test results stay).
2. ✅ The **Pick your partner** screen appears. Tap each card: it highlights.
3. Pick one, optionally type a nickname, tap **Hatch**. ✅ Home appears with your creature's
   pixel sprite (crisp, not blurry) and Mind/Body/Spark/Bond bars.

### 2. Calendar
1. On Home tap **Connect your calendar** → allow **Full Access**.
2. ✅ The **Now** card shows your next class with "… to go" and the room.
3. Optional bridge: in Google Calendar make a calendar called **Ninth**, add an event
   "Test deadline" for tomorrow 5pm. Wait for it to sync to the iPhone Calendar app, open Ninth,
   pull down on Home. ✅ It appears under *Now* as a deadline (calendar badge).

### 3. Capture (the main thing!)
Tap **Tell Ninth something** and try each line. Check the card's guess, tap **Save it**:
- `DSA assignment due Friday 5pm` → ✅ *Deadline*, Friday 5:00 PM, "I'll remind you N times", subject DSA
- `remind me to buy a charger tomorrow` → ✅ *Task*, tomorrow
- `spent RM12 on nasi lemak` → ✅ *Spend*, RM12
- `jogged 3km around the lake` → ✅ *Workout* (+Body XP)
- `riff idea: drop D, lots of fuzz` → ✅ *Song idea* (+Spark XP)
- `hmm` → ✅ saved, and the Inbox badge goes up
- Wrong guess? Tap **Change** on the card, fix it, and tell Claude the sentence.
4. Hold the capture button → ✅ it opens listening (allow Mic + Speech). Say
   "quiz for OOP next Wednesday", tap **Stop**, **Next**. ✅ Deadline, next Wednesday.
5. ✅ Each save shows "+N XP" and your creature.

### 4. Inbox + Coming up
1. Tap **Inbox** → ✅ "hmm" is there. Tap **Done** → it disappears.
2. Tap **Due** → ✅ your deadline/tasks, soonest first. Swipe right on one → **Done** → ✅ +XP.

### 5. Vault
1. Settings › **Vault**. ✅ It says "On this phone".
2. Files app › On My iPhone › Ninth › **NinthVault** → ✅ folders `Tasks`, `Uni/Deadlines`,
   `Money`, `Ninth/Brain/Personality.md`…; your DSA deadline is a `.md` file.
3. Back in Ninth: **Link my Obsidian vault…** → iCloud Drive › Obsidian › your vault → **Open**.
   ✅ Shows the vault's name. Tap **Copy N on-phone note(s)** → ✅ they appear in Obsidian.
4. In Obsidian, open the DSA note and add a line of your own at the bottom. Capture something
   new in Ninth. ✅ Your line is still there (Ninth never rewrites your text).

### 6. Notifications
1. Settings → ✅ **Morning briefing at 8:00** is on.
2. Capture `call mum` (a task). On the card turn on **Has a date** and **Specific time**, set it
   3 minutes from now, **Save it**, lock the phone. ✅ The notification arrives.
3. Tomorrow 8:00 ✅ a briefing like "2 things today, first is … Tiny mission: …".

### 7. Evolution (optional, uses Debug)
Settings › tap Version 7× › Debug › **+100 Mind XP** six times. ✅ "Huh? Wickling is evolving…"
→ reveal → the stage-2 sprite (e.g. Lumoth). (This adds real XP; it's only a test.)

### What to send Claude
- Screenshot of Home with the Now card.
- Any sentence Ninth filed wrong (and what it should have been).
- A bug report if anything broke.

---

## Full app checklist (0.2.0 test releases)

Do these in any order. Screenshot anything that looks off and say what you expected.

**Ninth (home)**
- [ ] Creature breathes and hops by itself; tap it → it jumps + says something; hold → hearts.
- [ ] "Connect your calendar" works (or tells you why and opens Settings). Next class appears.
- [ ] Tell Ninth: `DSA assignment due Friday 5pm` → Deadline card → Save → +XP.
- [ ] Hold the big button → talk → it transcribes.

**Brain**
- [ ] Search a word from something you captured → it's found.
- [ ] Ask Ninth "what's due this week?" (download the model in Settings › AI Lab first for real answers).

**Uni**
- [ ] Start a chapter (name + dates). Add subjects — your calendar's subject codes should be suggested.
- [ ] Timetable shows this week's classes. Tap a subject → attendance %, add an assessment, see "need X% in final".
- [ ] Scan: pick a screenshot of an announcement with a date → deadlines proposed.

**Body**
- [ ] Connect Apple Health → steps chart, workouts from Lyfta/Strava, readiness ring, tiny mission.
- [ ] Focus timer 5 min → lock screen shows the countdown with your creature.

**More**
- [ ] Eat: add 3 places → "Ninth, pick!", Spin, Swipe mode with someone.
- [ ] Money: quick log a kopi, scan a receipt, see safe-to-spend.
- [ ] Games: play all three. Prank kit: try one, exit with a long-press.
- [ ] Rules: teach "remind me to stretch after every jog".
- [ ] Siri: "Add to Ninth" → say something → it's filed.

**Send Claude:** screenshots of anything ugly/confusing, sentences Ninth misfiled, and a bug
report (Settings › Report a bug) if anything breaks.


## Automate-everything update (0.2.x test releases)

### 0. Install via the source (one time)
1. FlareStore → Sources → **+** → paste `https://github.com/ninesunit/Ninth/releases/download/source/apps.json`.
2. Install **Ninth** from that source. From now on new builds show up as updates there.
3. Open Ninth → Settings → Vault → **Back up now** once the vault is linked. Reinstalls restore from it.

### 1. Hero
1. First open shows **Make your hero**: pick skin, hair, colour, hoodie → **Start the adventure**.
   Your old XP carries over (check the level on Home).
2. Tap the hero (jump + quip), hold it (pet). Tap the name row → hero sheet: skills, achievements, gear.
3. Quests card on Home: do one (e.g. capture 3 things) → it ticks itself and pays XP with a sound.

### 2. Train
1. Train → Gym → start today's routine, tick a few sets → rest timer appears on the Lock Screen.
2. Finish → check Apple Health shows the workout.
3. Train → Run → start outside for 2 minutes → pause/resume → finish → route map + splits.

### 3. Uni
1. Uni → "Link your trimester folder" → **Choose folder** → pick your iCloud folder → subjects + assessments appear.
2. Uni → **Open week timetable** → tap a class → map + directions.

### 4. Eat
1. More → Eat → places near you load by themselves. Try a cuisine chip, $ budget, **Hidden gems**.
2. Tap the bookmark to save one; tap the arrow for directions.
3. Slider icon → **Allow "Always" location** to auto-log visits. Optional: paste a Google Places key.

### 5. Modules
1. More → **Customize** → make Eat a tab, hide Prank kit, reorder Home cards.
2. More → Rules & add-ons → Add-on store → **Get** "Water tracker" → approve → it shows a card.

### 6. Briefings + sound
1. Settings → Briefings → set the morning time 5 minutes ahead → lock the phone → notification arrives.
2. Settings → Sound → volume slider; taps and tabs make little chiptune sounds.

Send screenshots of anything weird + a bug report (Settings → Report a bug).


## Nyx update

### 1. Meet Nyx
1. Update from the FlareStore source (the app is now called **Nyx**; your data stays).
2. First open shows **Meet Nyx** → pick her hair, outfit, colours, accessories → **Say hi to Nyx**.
3. Home: tap her (she says her own lines), tap **Talk** (bottom-right of her scene).
4. Talk: hold the mic, say "What's due this week?" → she answers out loud. Hold again: "Remind me to buy a charger tomorrow" → she saves it.

### 2. Folders
1. Settings › Vault › **Link my Obsidian vault…** → in the picker go to **Obsidian**, tap **My vault** so you're inside it, tap **Open**.
   (Tapping Open while still on "Obsidian" also works — Nyx finds the vault inside.)
2. Uni → **Choose folder** → same thing with your trimester folder.

### 3. Train
1. Train › Gym: **Muscle recovery** ring + muscles, **View all**; **This week** body map; the calendar.
2. Tap a routine → Lyfta-style page with muscles + exercises → tap an exercise → looping photos + steps.
3. During a workout, tap an exercise's photo for its guide.
4. Train › Run: activities show maps; open one → pace-coloured route with km markers, splits, pace + elevation charts.
   Strava runs appear too if Health has their routes (Health › Sources › Strava › allow Workout Routes).

### 4. Eat
More › Eat: the map shows every spot (gold = saved, purple = hidden gem). Tap a pin → card → **Go**.

### 5. Nyx's voice (one time, ~2–3 h of waiting)
1. Settings › Voice › **Train her voice in Colab** (or open voice/Nyx_voice_training.ipynb from GitHub in Colab).
2. Runtime › Change runtime type › **T4 GPU**, then Runtime › **Run all**; upload `Nyx_v4_datasets.zip` + the mp3s.
3. When it finishes, step 6 plays a sample. Step 7 downloads `nyx-voice.zip`.
4. Files app: move it into your vault › `Nyx/System/Voices/`. Open Nyx → Settings › Voice shows **Nyx's own voice** → **Say hi**.
