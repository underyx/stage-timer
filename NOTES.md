# Stage Screen: notes

Measurements, reasons and history that do not fit `CLAUDE.md`. Read on demand.

## What the design holds to (2.0, 2026-12-22)

The app was written again for 2.0, on what the versions before it had taught.

- **The clock is the app.** Up to 1.2 it was a small monitor over a panel of controls. About half
  of all starts have no second display, so for half of its users that monitor was the screen. Now
  the clock has all the room there is, the keys float over it, and a tap gives it the whole device.
- **No progress indicator.** 2.0 (14) had the background drain along the longer side as the time
  ran, in place of the thin bar before it. The owner liked neither it nor the need for one
  (2026-12-22): the time says what is left, amber that it is nearly over, red that it is.
- **Rows of digits in a tall space.** Minutes over seconds makes them nearly twice as large on a
  phone held upright. 2.0 (14) set them in the system font's compressed bold, for height, and the
  owner found it too much like Impact. Of standard, rounded and lightly condensed they took rounded.
- **The plus never moves stacked digits off the middle.** Up to 2.0 (15) it was half as high as the
  digits and pushed both rows to the right, beside a hole next to the seconds. It is smaller now,
  the same room is left on the other side, and it grows in as the digits make way for it.
- **What cannot be done now is not there.** Two tries at the same problem came before: a tap that
  wiped a running timer, then a hold for Reset and an alert for the rest. Before a start the deck
  has the lengths; in a run it has more and less time in the same place; Reset waits for a pause.
  Black out waits for a connected screen: the owner found it useless without one (2026-12-24).
- **What the clock reads can be set** (the pencil), in both modes, for a run started late or a slot
  that was cut. It sets the time at the moment of the tap on Set, not a difference.
- **A message is a draft until Done.** It used to be typed live, letter by letter, once it was on
  the screen.

Lengths that people start (PostHog, October to December 2026, people): 5 min 25, 1 min 12, 2 min 11,
10 min 10, 20, 30 and 45 min 8 each, 60 min 7, 15 min 6, 3 min 4. All ten presets earn their place,
and a long tail between 20 and 50 minutes is set by hand.

Taps and screens are no longer captured automatically: the taps carried no key's name. The model
sends `timer_started`, `timer_used`, `timer_reset`, `reset_undone`, `time_set`, `message_shown`
(never its words), `full_screen_entered`, and `display_connected` and `display_disconnected`.

## The timer that stood still while the iPad slept (2026-12-10)

**The report.** A tester on 1.2 (12), on an iPad: the timer pauses when the iPad goes to sleep or
is locked, and goes on from where it was when it wakes. Second hand; the iPadOS version, whether a
display was connected and how the iPad was put to sleep are not known.

**What the code says.** The timer cannot lose a sleep. Since 1.0 the run is `banked + (now -
startedAt)` on the wall clock, saved and restored as dates, and nothing pauses it when a scene
leaves the front (the only callers of `pause()` are the Start key and its keyboard shortcut). Up
to 1.2 (12) the views drew it for `TimelineView`'s `context.date`. That date is the one way a
stale time could reach the screen, so 1.2 (13) stopped using it: the views read `TimerModel.now`.

**What was tried, and did not reproduce it.** All on GitHub's `xcode-27` runner, Xcode 27.2, iPad
Pro 13-inch (M5) simulator on iOS 27.2, a Debug build of main with a one-hour countdown running
and a line logged on every evaluation of the display's and the caption's bodies: the date the
tick was handed, `Date()`, and `ProcessInfo.systemUptime`. The logging, the scripts and the UI
test are on the branch `claude/sleep-clock-experiment`, which is not for merging: its `ci.yml`
runs the experiment in place of the tests, and one script sets the runner's date with `sudo date`,
which is not for the owner's Mac. Each run was a `workflow_dispatch` of CI on that branch.

| Run | What was done to it | What the ticks were handed |
| --- | --- | --- |
| 48547692720 | Mac's wall clock moved 10 min on, app in front | The real time from the first tick after the move: lag 0.018 s, the countdown went 58:25 to 48:32 |
| 48547692720 | App sent to the background, clock 10 min on again, app brought back | The real time on return: lag 0.007 s, 47:40 to 37:09 |
| 48550363824, 48552761036 | Clock 10 min on, app in front (the lock step failed: these runners have no Simulator.app to click) | The real time again, largest lag 0.06 s |
| 48555915653 | Device locked from a UI test (`XCUIDevice` `pressLockButton`), a real minute, unlocked with two presses of Home | The real time throughout. The app got `didEnterBackground` and kept ticking while locked: a simulator under a UI test is not suspended |

So `TimelineView(.periodic)` on iOS 27.2 compares its schedule with the wall clock on every
update, and catches up after a jump. That agrees with the OpenSwiftUI project's reading of
SwiftUI's `TimelineView.UpdateFilter` (`while nextTime <= Date()`), which also shows a second path
taken only on a device, when BacklightServices supplies the frame's date
(`updateFromBacklightServices`). Nothing here could exercise that path, and it is a guess that it
matters.

**What no simulator does.** On a sleeping device the uptime clock (`mach_absolute_time`,
`CACurrentMediaTime`, what SwiftUI's own time runs on) stands still while the wall clock goes on.
Moving the wall clock is the same thing seen from `Date()`, and not the same thing seen from
anything that counts on the continuous clock or is told about the backlight.

**What 1.2 (13) does about it.** The views draw for `TimerModel.now` (in 2.0, `TimerModel.reading`), and `resync()` (every scene
calls it on becoming active) moves `tickingSince`, the date both `TimelineView`s count from, so
their schedules are rebuilt. `theScreenFollowsAClockThatMovedOnWhileNothingRan` holds the first:
it moves the timer's own clock ten minutes on under a mounted screen, and on main the picture read
49:27 beside 59:27 (run 48551529202). That shows the views drew for the tick's date. It does not
show that the tick's date is what went stale on the iPad.

**If 1.2 (13) does not cure it**, the stale time is not coming through the tick's date and the
reasoning above has a hole. Ask for: the build number on the iPad, the iPadOS version, whether a
display or a keyboard is attached, how the iPad is put to sleep, and a screen recording of the
timer across a lock of a known length. A Debug build on a device with the logging above (one
line per tick: tick date, `Date()`, `systemUptime`) would settle what a tick is handed after a
sleep.
