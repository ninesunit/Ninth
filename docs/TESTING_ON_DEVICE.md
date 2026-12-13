# Testing on the phone

Every build: install, run the checklist for the current phase, then send Claude either
screenshots or a bug report (Ninth › Report a bug → paste).

## Getting a build

**Tagged release (easiest):** on your iPhone open
`github.com/ninesunit/Ninth/releases`, download `Ninth-<version>-<sha>.ipa`, then
*Share › FlareStore* (or open it from FlareStore's import).

**Any branch build:** GitHub › Actions › latest green **Build** run › *Artifacts* ›
`Ninth-ipa` (a zip with two IPAs). Unzip in Files, use the one **without** `-nowidgets`.

If FlareStore fails to sign/install, try `…-nowidgets.ipa` and tell Claude which one worked.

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
