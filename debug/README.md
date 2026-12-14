# Key event logger

A small macOS tool that logs every key event the computer receives from the
keyboard. Use it to debug keymap behavior that's hard to see by just typing,
like home-row mods or layer-taps firing when you meant to type a letter.

It records what the host actually receives after ZMK has resolved hold-taps,
layers and macros, so it shows exactly which modifiers and keys were sent.

## Build

```
cd debug
swiftc -O keylog.swift -o keylog
```

This needs the Xcode command line tools (`xcode-select --install`). The
compiled `keylog` binary is git-ignored.

## Permission

macOS only lets a program read global key events if the app running it has
**Input Monitoring** permission:

1. Open System Settings → Privacy & Security → Input Monitoring.
2. Turn on your terminal app (Terminal, iTerm, Ghostty, …). If it isn't
   listed, add it with **+**.
3. Quit and reopen the terminal.

If the logger prints `Could not create event tap`, the permission hasn't taken
effect yet.

## Run

Run it in its own terminal window, since it keeps running until you stop it:

```
./keylog                 # print to the terminal only
./keylog keys.log        # also write to keys.log (overwritten each run)
```

Then use the computer normally. Press **Ctrl-C** in the logger window to stop.

## Reading the output

```
11:07:26.689 +   42ms  DOWN  SPACE    []
11:07:27.027 +  240ms  MOD+  L-CTRL   [⌃]
11:07:27.045 +   18ms  DOWN  u        [⌃]   <<< SHORTCUT ⌃U
11:07:27.046 +    1ms  DOWN  t        [⌃]   <<< SHORTCUT ⌃T
11:07:27.047 +    1ms  UP    u        [⌃]   (held 2ms)
11:07:27.047 +    1ms  MOD-  L-CTRL   []    (held 21ms)
```

| Column | Meaning |
|---|---|
| `11:07:27.027` | Time of day, so you can find the moment something went wrong |
| `+  240ms` | Time since the previous event |
| `DOWN` / `UP` / `RPT` | Key pressed / released / auto-repeated by the OS |
| `MOD+` / `MOD-` | A modifier went down / up (`L-CTRL`, `R-CMD`, `L-SHIFT`, …) |
| `[⌃⌥⇧⌘]` | Modifiers active at that moment |
| `<<< SHORTCUT` | A key pressed while Cmd, Ctrl or Opt was held |
| `(held Nms)` | How long the key was held, shown on release |

The example above is the misfire that led to the opposite-hand home-row mods
in `config/cygnus.keymap`: a fast roll of "out" resolved the O key as Ctrl,
sending Ctrl+U, which deletes the whole line in most terminal prompts.

**Timing caveat:** ZMK holds back a hold-tap key until it has decided between
tap and hold, then sends the buffered keys together. Keys that show up within
a millisecond or two of each other were usually released in one burst by the
keyboard, not typed that fast. The log shows when the host received the keys,
not when you physically pressed them.

To find a misfire, note the time it happened and search the log:

```
grep -n "^11:07:2" keys.log
grep -n "SHORTCUT" keys.log
```

## Privacy

The logger records **everything you type**, including anything sensitive.
macOS usually hides keystrokes in password fields (Secure Input), but don't
count on it. Stop the logger when you're done, delete the log file, and
consider turning Input Monitoring back off for your terminal.
