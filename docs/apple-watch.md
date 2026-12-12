# Apple Watch companion v1

Native SwiftUI companion, watchOS 11+. The watch is a remote
and result display, not a second timer or microphone.

## Help and Double Tap tip

A small **ⓘ Help** below the results opens a scrollable native sheet with
the system **X** to dismiss. Help covers START/STOP, Double Tap setup, keeping iPhone ready, and the phone’s beep and shot detection. **Learn how**
opens this same sheet at Double Tap. Help and tip buttons have no primary gesture shortcut;
while Help covers the timer, the model blocks START/STOP even if the scene is active.

**Try Double Tap** appears inline after results, before Help, only after this watch
accepts live running then finished phone observations (zero shots qualifies).
Informational run history survives wrist sleep, disconnect and expired observations;
commands still require fresh post-wake communication. Explicit idle, new countdown,
or phone-not-ready observations clear uncompleted history, except the bridge's
`preparing`/not-ready masking while this watch awaits STOP. Initial finished
snapshots, cancelled countdowns and failed starts do not qualify by themselves.
Phone or watch controls can produce the observed run.
The offer waits for fresh, ready, restart-eligible finished results with no command
pending, and hides during another run or Help. Offered/dismissed flags persist in
UserDefaults for the app data lifetime; an offered tip returns with eligible fresh
finished results across relaunches until **Got it**. **Learn how** does not dismiss it.
Only the inline title is centered; the explanatory body stays leading-aligned.

This is not a popup and does not auto-scroll: scroll below the results to see it.
Lowering your wrist can make the watch scene inactive. After an accepted running
observation, a fresh finished observation after wake now earns the tip. Pre-wake
cached results cannot earn or display it. This is informational onboarding, not
proof of a particular run identity: the protocol has no run ID. No command guard
is relaxed and no command is replayed. Host regression checks reproduce both
wrist-down completion and the native bridge's STOP/preparing/finished ordering;
they do not prove installation or rendering on a particular physical watch.

**Once per install** means once per app data lifetime: a clean install starts
unoffered, while relaunches, upgrades and rebuilds preserve **Got it**. Installing
the exact same binary over an existing app also retains app data; there is no
reliable every-install reset here, no build token and no build-phase reset.
A persisted offer still requires fresh, ready finished results before display;
a clean install must first observe a completed run. Help remains available.
Host tests inject isolated UserDefaults suites and clean them up; builds and tests
do not clear live preferences.

Host checks: `python3 ios/WatchLogicTests/test_model.py` (set `TMPDIR` to a scratch directory).

The signed development build was tested on an Apple Watch Series 10. The
Double Tap tip, Help navigation and dismissal, and Double Tap Start/Stop worked
on-device. The upstream PR checkout was also built without signing; that build
was not installed on the watch.

## Use

1. On iPhone, allow microphone access and select the drill and delay. Leave the
   **Timer tab visible, app foreground, phone awake and unlocked**. Other tabs,
   pushed pages, denied microphone permission, background or lock reject starts.
2. Open Shot Timer on the paired watch. Connecting… automatically syncs on open,
   wake and reconnect. Retry Connection appears only after three seconds without
   fresh phone communication; it requests state only and is disabled while pending.
3. Tap **▶ START**, or use system Double Tap, in ready/finished-ready. The
   white capsule has black icon/text. The same primary control stays in place
   as **■ STOP**, a red capsule with white icon/text, during countdown/running.
   Double Tap activates this current button for both START and STOP. Pending,
   stale, disconnected, inactive-watch and phone-not-foreground-ready states
   disable it.
4. Wait for phone acceptance. The watch click acknowledges acceptance; it is
   **not** a synchronized start signal. Listen to the phone's beep.
5. **STOP** during countdown cancels the existing phone countdown using the
   same stop API; **STOP** while running ends the run. Result shows shot count,
   first, and total (last shot time) on three separate, always-present lines.
   Before shots, these read **Shots 0**, **First —**, **Total —**. Missing count
   defaults to zero for display only; no snapshot or fresh observation is invented.
   Connecting… still distinguishes startup from a live phone snapshot.
   An optional fourth line, Last split, appears only for two or more shots with a
   valid nonnegative split. Finished retains final metrics; a new zero-shot phone
   snapshot resets the lines to placeholders.
   Phone history remains authoritative, including its existing empty-run and
   save-failure behavior. Multi-cycle timing retains the phone's cycle semantics.

While the watch app is reachable and the phone Timer is ready, a scoped idle
lease keeps the unlocked phone awake. Closing the watch app, leaving Timer, or
backgrounding the phone restores the previous policy. The watch cannot unlock or wake the phone.
Existing background audio declarations are not permission for remote launch.

Commands use only immediate WatchConnectivity messages. Each has a UUID and
five-second expiry; duplicates are rejected in memory. Expiry and foreground
readiness are checked again across async setup. There is no durable command
queue, automatic start retry, or reconnect replay. After a lost acknowledgement,
check the phone and Retry Connection rather than assuming the timer did not start.

Phone phase, shot metrics/corrections, errors and readiness changes push immediately
through lifecycle-owned Riverpod listeners. Elapsed/mic-only ticks are deduplicated;
a one-second heartbeat remains for freshness and connectivity. Phone Stop produces
Finished/START after teardown, and Reset produces Ready/START.

STOP remains red while running; shot detection alone does not end a string.
Phone buttons and timing semantics are unchanged. Watch status is READY TO TIME SHOTS,
STARTING… (spinner while start acknowledgement is pending), STAND BY only for
an actual phone countdown, LISTENING FOR SHOTS, STOPPING… (pending stop spinner),
or FINISHED.

Initial/reconnect sync uses Connecting…; recovery shows Check iPhone connection
with a pending spinner, never STARTING…. Fixed/random delay comes from the
existing phone settings; instant skips countdown. There is no numeric countdown
or watch-local timing, and sending a command does not invent a confirmed phase.
Foreground/Timer availability is separate from `canStart` (capture/setup/save
ownership). A recovered live snapshot clears obsolete transport warnings and
readiness-only rejection guidance when `ready` is true, including during
countdown/running when `canStart` is false. Actual start/save failures remain.
Legacy readiness wording from an older phone build is normalized to “Open Shot
Timer app on iPhone.”; a late rejection cannot resurrect it over a newer ready
snapshot.

After three seconds without fresh phone state, the watch says “Check iPhone
connection”, labels actual prior results “Results (stale)” (no label for empty
placeholders), offers Retry Connection, and removes gesture eligibility. Sleep/disconnect invalidate freshness; a new
phone observation after wake/reconnect is required. Native sync retains the
original Flutter observation timestamp rather than making cached state look
new. Older/duplicate snapshots and late replies cannot overwrite newer results.
Reconnect only syncs state, never retries a command. Snapshots never run a local
clock. Fresh communication with a phone that is not ready instead says “Open Shot Timer app on iPhone.”
without guessing which readiness requirement is missing. No generic unlock or
microphone footer is shown. Retry stays hidden during normal operation and disappears when a fresh snapshot arrives.
