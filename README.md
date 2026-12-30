# SF6 Analyzer

## Visual Studio development

Open SF6Analyzer.sln in Visual Studio 2026 with the x64 C++ v145 build tools.
The three utility projects group the Lua source, tests and release tools.
REFramework runs the Lua files inside SF6. Use Build Solution (Ctrl+Shift+B).

Both Debug and Release x64 build SF6Analyzer.Tools, which checks Lua syntax,
runs the standalone tests, verifies a ZIP under out/ and deploys changed scripts
and fonts to SF6. The Tests project remains available for separate test runs.
A test failure stops deployment. To package without installing, run
`./tools/build.ps1 package` or pass /p:SF6AutoDeploy=false to MSBuild.
For a running game, use ScriptRunner > Reset scripts to load updated Lua files.

The build uses Python with Lupa (Lua 5.4). This workspace has local dependencies
in .test-deps. For a fresh checkout, install Lupa with python -m pip install lupa
and set SF6_PYTHON to that interpreter's full path before opening Visual Studio.
The wrapper otherwise tries the local Codex Python runtime and then python on PATH.

From Developer PowerShell in the solution directory, run
`./tools/build.ps1 diagnostics` for the additional historical replay tests.
These need the history-v111, history-v120 and v099 Analyzer exports under
reframework/data. Set SF6_GAME_DIR to override D:\Steamv2\steamapps\common\Street Fighter 6.

To install a tested build explicitly, run `./tools/build.ps1 deploy`.
It backs up changed existing scripts and fonts under out/backups before copying.
Export live results before resetting scripts. Saved game data stays in place.

## Installation

With REFramework installed, extract the reframework folder into the Street Fighter 6
game directory. Back up any existing Analyzer files first. After updating, use
ScriptRunner > Reset scripts or restart the game. Reloading clears live statistics.

## Getting started

After starting SF6, press Insert and expand Script Generated UI > SF6 Analyzer.
Version 1.2.2 starts paused in training. Choose Start training capture for manual use.
For offline Versus, open General, choose Switch to offline Versus, set rounds to win (1-3, default 2)
and choose Start Versus tracking before the first round. Capture continues with the menu
closed. Pause before leaving offline play. Mode selection is manual. Reset clears only
the selected live session. Persistent history survives resets and reloads.

## Match history and settings

Match history automatically keeps the last 50 completed offline Versus summaries,
newest first. It starts with the existing last-match cache when available.
Choose Review, then close REFramework with Insert. Use F6/F7 for rounds, F9 for
views and F8 to exit. Pause tracking to review during active play. History uses
detected names and a running archive number. Detailed event clips require export.
Two alternating files under reframework/data, SF6Analyzer-history-a.json and
SF6Analyzer-history-b.json, retain successive saves. The newest valid copy loads
automatically. Back up both files together. A failed save can be retried in the menu.

General saves rounds to win. Capture always starts paused. Under Overlay appearance,
open Overlay preferences and select Save overlay preferences to persist changes.
Keyboard shortcuts lists the controls. Advanced diagnostics > Native menu diagnostics
in Versus contains timing adjustments and single-match fallback tests.

## Performance trends

F4 opens and closes Trends when tracking is paused or outside active rounds.
Open Performance trends in the Analyzer menu to choose a player slot, fighter,
opponent and group size. The default compares P1's latest three matches with
the preceding three. The two groups use consecutive matches after filtering
the 50 retained results. Choose 3, 5, 10 or 25 per group. Both groups must be
full. Open the dashboard after changing filters to refresh it.

F6/F7 and F9 navigate Overview, Offense, Neutral, Defense and Combat. F8 exits.
Pink is previous and cyan is recent. Changes are recent minus previous.
Green indicates improvement and red indicates regression. Counts such as
blocks have no preferred direction. pp means percentage points. Yellow starred changes flag fewer than five
opportunities for sampled metrics, attack coverage under 90% on affected rows,
or partial legacy data for new metrics. These thresholds are heuristics.
Show rate fractions replaces percentages with counts while keeping pp changes.
Missing denominators show --. Rate sample sizes lists the underlying counts.

Career statistics > Character profiles shows the last ten retained results
for the selected side and fighter, newest on the right. ? marks unscored results.
Last-five win rate ignores unscored results. Lifetime matchups shows each
opponent's record and average damage taken by your fighter. Compare vs sets
the Trends filters. F4 opens that comparison.

## Career statistics

F5 toggles the dashboard outside tracked active rounds. Lifetime is the default.
On first load, the analyzer imports retained Versus matches once. Earlier matches
that are no longer saved cannot be reconstructed. New completed matches update
cumulative counters even after detailed history reaches its 50-match limit.
Clearing recent history leaves the lifetime counters intact.

Back up SF6Analyzer-lifetime-a.json and SF6Analyzer-lifetime-b.json alongside
both history files in reframework/data. Both lifetime files store verified copies
of the cumulative counters and last processed match number. If a write fails,
use Retry lifetime save before clearing history or reloading scripts.

Under Career statistics > Character profiles, choose P1 or P2, then select a
fighter to open that side's lifetime profile. Use the other side's fighter
filter to narrow it to a matchup, then reopen the dashboard. Slots stay separate
even if a person switches sides. Period also offers all saved matches, the latest
5, 10, 25 or 50 matching entries, or this session within retained history.

Close REFramework with Insert. F6/F7 and F9 navigate Overview, Offense, Neutral,
Defense, Rates and Combat. F8 exits. The post-match view selection stays unchanged.
Win rate excludes unscored matches, which interrupt win streaks. Round wins,
perfect wins and damage per round use all rounds played. Attack success and whiff
rates use tracked attack sequences. Whiffs punished % uses your own whiffs.
Neutral's whiff punish rate uses opponent whiffs. Average damage for anti-airs,
whiff punishes and block punishes divides each category's damage by its event count.
Rates use combined counters. No opportunity shows --. Counts are estimates.

## Combat metrics

Attack success uses all attempts. Classified success and blocked rate use
only landed, blocked, estimated whiff and interrupted outcomes as their denominator.
Coverage is that denominator divided by all tracked sequences. Unclear exits,
unfinished attempts and legacy gaps remain outside it. A paired 37/38 animation
keeps a sequence open until a hit signal with damage or exit. It can occur in
combos too. The paired counters are diagnostic estimates of possible throws.

Interrupt rate uses attempts recorded from v1.2.2 onward. Damage per landed
uses observed damage on landed sequences, including connected follow-ups within
the sequence. Combo average uses complete observed chains of two or more hits.
Both use only newly measured samples. Average punish damage combines tracked
whiff and block punish damage divided by their combined count. It includes
older results with those counters. Missing averages display --.
The Combat tab flags legacy attempts. Raw totals remain additive in saved
records. Session, history and lifetime exports include separate combat summaries.
Trends includes derived window metrics and sample counts.

## History and exports in v1.2.2

Filter by fighter on either side, or cycle All results, P1 wins, P2 wins and
Unscored. Timing and export opens the selected match's diagnostics and export.
Clear saved history requires confirmation, affects all entries regardless of filters,
and clears the last-match cache. Manual exports and character ID history remain.

New matches record local completion time when available. Duration runs from the
first tracked round to results, including intermissions. A tilde indicates an
estimate at 60 samples per second when wall time is unavailable.
The two history files use a generation number so late F10 markers and draw timing
survive reloads even when the match count stays the same. Older matches retain
their summaries. Missing timing is unavailable and never counted as zero.

Under Exports, each option updates its own file in reframework/data.

- Export performance trends writes SF6Analyzer-trends-v122.json with the current
  filters, archive IDs, both periods, changes and low sample flags. Incomplete
  comparisons leave the previous file untouched.
- Export lifetime statistics writes SF6Analyzer-lifetime-v122.json. Group keys
  use P1|P2 and * for all fighters in a slot. Each stores both sides' raw counters.
- Export current session writes SF6Analyzer-v122.json with detailed live events
  and GUI data. Export before reloading for full frame data. Empty sessions are skipped.
- Export match history writes SF6Analyzer-history-v122.json with all saved summaries.
- Export synchronization diagnostics writes SF6Analyzer-sync-v122.json with match
  identities and compact timing records. Use this after reloading. Each available
  sync record includes observed signals and calibration markers. drawMinusNative
  is firstDraw minus first34 in samples. Negative values mean early. Estimated
  milliseconds assume 60 samples per second. A persistent 34 has no reference edge.
- Match history > Timing and export writes SF6Analyzer-match-N-v122.json for match N.

## Activation diagnostics

A recorded 0 to 33 transition is diagnostic only. A menu marker past the
deadline without any draw or recorded exit is classified as No draw by marker
and included as a missed activation. New summaries store the recording version. The activation summary counts native,
GUI control and fallback draws against those draws plus finished failures.
Manual, suppressed, test, incomplete and unavailable cases are excluded from
the rate. A successful draw alone cannot verify timing. Only nativeComparable
records have both timestamps. Each calibration marker carries a signed sinceDraw
offset when available.

## Synchronization

Offline Versus uses fight_st 4 for round start and 7 for results. Phase 6 signals
another round. Activity detection remains a fallback for missing or unknown phases.
After KO, MenuProbe checks ResultMenu_1P and ResultMenu_2P for changes in visibility.
Automatic detection uses ResultMenu_1P Segment 33 -> 34 and requires phase 7.
After an observed KO and confirmed match completion, the fallback opens at
306 results samples even when the segment stays at 33 or goes missing. A rising controller Start/Options press during KO or results shortens
this to 32 samples after results if pressed before results, or 5 samples after
the press if pressed during results. Both timings are estimates.
Adjust both under Native menu diagnostics before the match. Entering tracking directly on an existing 34 in results does not start a timer.
The export includes firstSource, preKO, padStatus and Start timing if detected.
autoClockMs uses Lua os.clock when available and is only a clock estimate.
If the first Start precedes results, a second distinct press can advance the
deadline to 24 samples after results. A later repeat triggers immediately if
this target has already passed and the original trigger is still pending.
Repeated presses never postpone the deadline. Set Repeated early Start to 32
to match the standard early timer.
Native and timer triggers stay active through missing reads until phase exit or
an observed departure from 34. F8 still hides the panel. New sync entries retain
up to 128 Start events and 128 changes to P1 segment availability or value,
the reached deadline, fallback state and any recorded suppression reason.
Cross-channel F10 events within eight samples are treated as duplicates.
Native menu diagnostics saves a 0-120 sample display delay for the next signal.
Start at zero. Exported runs include first34, firstSignal, firstAuto and firstDraw
when observed. Marker sinceAuto is positive when pressed after the automatic gate.
For testing, arm Test normal fallback or Test Start fallback under Native menu
diagnostics before the final KO. The choice applies only to the next KO followed
by results. Cancel fallback test disarms it before results. Tests allow timing
on segment 33 while tracking the real transition. Start tests require Start
during KO or results and use the normal timeout if missed. autoMinusNative
is negative for early triggers and positive for late ones, in samples.
F10 checks REFramework before and after HID updates and also tries the game
keyboard during KO and results. The export records the input channel.
Press F10 when Request Rematch appears, including after skipping the outro.
Look for MENU TIMING RECORDED. If missing, use F11 or Record menu timing.
F12 records a separate diagnostic snapshot and may trigger Steam screenshots.
During Versus tracking, menuDiagnostics.markers records the input source, GUI
state and surrounding changes. Calibration never forces the overlay open.
Use Show stats manually under Native menu diagnostics if needed. Control-only detection expires after two missed observations. F8 hides the panel.
Preview bypasses this gate.
Native menu diagnostics can pin a verified object in SF6Analyzer-menu.json.
Character history keeps up to 64 stable phase-4 pairs (three samples), including unknown
IDs, in SF6Analyzer-characters.json independent of match reset and completion.
The Neutral page estimates AA success as anti-airs / (anti-airs + blocked jump-ins +
jump-ins taken). Only grounded, unstunned defenders facing an airborne attack at contact
contribute blocked or hit outcomes. Unresolved jumps and air-to-airs are excluded.
No opportunity shows --. This is not a measure of every punishable jump.
While results are active F6 and F7 cycle overall and round pages, F8 toggles visibility.
The score always describes the match. WIN refers to the selected page. PERFECT requires
full maximum health and zero observed damage. F9 cycles Compact, Offense, Neutral and Defense independently of round selection.
The brighter number marks the better value. Ties use equal emphasis. For whiffs, whiffs
punished, counters taken and damage taken, lower is better. Bars animate over 12 rendered frames and show relative amounts. The four segments indicate the selected F9 view.
Preview Overlay uses the latest completed match or reframework/data/SF6Analyzer-last-match.json.
F8 exits preview. The cache is replaced on match completion, separately from manual exports.
Overlay preferences save labels, anchor, offsets, opacity, size and view to SF6Analyzer-overlay.json.
Character names default to automatic from gBattle.Player.mPlayerType[slot].mValue.
The reader accepts direct numeric IDs too. Unknown IDs and legacy previews use P1/P2.
Identical labels gain slot suffixes. Enable overrides in Overlay preferences to reuse
saved custom labels. Blank overrides use the detected name. The match summary stores
original character IDs and names regardless of display overrides.
Field and roster references: https://github.com/alphazolam/MMDK and https://github.com/HuuuugePony/sf6-tracker
Copy the Barlow Condensed ExtraBold Italic font and OFL license from reframework/fonts when installing.
Run python tests/overlay.py path-to-versus-export.json with Lupa to test recorded matches.
The passive panel is drawn in the upper left. Size can be changed in Script Generated UI.
KO uses HP. Timeout compares remaining health proportions when maximum HP is available.
A draw awards neither side a point. Unresolved round transitions remain unscored.
The match ends at the configured win target. A new active round after a completed match
archives its summary (up to eight) and starts a fresh match. Export before a rematch
to keep detailed clips. The match, previousMatches and signals sections accompany the
current match export. The trace retains the latest 1,500 signal changes and periodic samples.
Field interpretation is provisional. Abandoned matches may need manual reset.
Export current session replaces reframework/data/SF6Analyzer-v122.json with totals,
1,200 newest events, 300 latest valid samples, field names and up to 512 event markers.
Each eventful sample saves up to 60 samples either side, stopping at pause, invalid data,
round change or export time. Overlapping windows merge into clips per segment. Markers retain event labels. Up to 128 older airborne or counter markers receive priority.

Estimates use rendered samples. Damage with hitstop onset and attacker combo 0 to 1 now also qualifies as impact.
The first eligible airborne impact counts once per flight. Pre-impact height separates
grounded anti-airs from air-to-airs. Rising moves and projectiles can be misclassified.
A continuous run of states 29 and 30 counts as one attack sequence. Returning to movement
without observed contact suggests a whiff. A grounded interruption with trade_dm_flag set suggests
a punish. Observed prior blockstun on that attack distinguishes block punishes from
whiff punishes. Punished whiffs count toward total whiffs and the punishment rate.
Counter Hits use counter_dm_flag when the punish flag is absent. Both are hypotheses.
Damage attributed to anti-airs and punishes includes follow-ups with consecutive combo
increments. Best combo and longest combo require at least two hits.
Delayed projectiles, cancels and armor
can distort counts. State transitions and interruptions can leave attempts unclassified.
With Lupa installed, run python tests/replay.py path-to-export.json to replay retained samples.
Damage estimates include chip, poison and manual HP reductions. Healing never subtracts damage.
Player slots may remain populated outside a fight. Missing values show as --.
Check that movement affects X, jumping affects Y, and a hit reduces the target HP.
Field names and position scale follow https://github.com/mkstksf6/mucharo-sf6-capture and need live validation.
Run lua tests/reader.lua from the project root with Lua 5.4 for mock tests.

The entry point is reframework/autorun/SF6Analyzer.lua.
The game uses a separate copy. Copy changed scripts into the corresponding game folder with SF6 closed.

Installed from [REFramework nightly 01481](https://github.com/praydog/REFramework-nightly/releases/tag/nightly-01481-186a3435b7ce4ff4ac270aa9f9605436c7836786).
Archive SHA-256 is 1749cc2d172c4a8eb596b15c9f8d45f591eb6a1ae0c4c5feb4a521b2a40aa312.

To disable this script, move SF6Analyzer.lua outside autorun with the game closed.
To disable REFramework and all its scripts, move dinput8.dll outside the game directory with the game closed.
