# Apple Watch companion v1

Native SwiftUI companion, watchOS 11+. The watch is a remote
and result display, not a second timer or microphone.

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
