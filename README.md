# ProcAndRoll

Rotate your Kingdom of Loathing name proclamation after each of your messages
that KoLmafia forwards to a chatbot. Rotation starts **off**.

## Try it

Install this fork in KoLmafia's graphical CLI. If you're trying a branch, append
its name to the checkout command. Keep only one copy of ProcAndRoll installed
because each copy supplies the same script names.

```
git checkout sticky-ricky-01/ProcAndRoll
proc
get chatbotScript
```

`proc` lists the proclamations you own and highlights the active one. It leaves
your name alone. To try a single change, run `proc next`.

KoLmafia has one chatbot slot. Pick the setup that fits it.

- **Empty slot** — Run `set chatbotScript = proc_chatbot.ash`.
- **Your own chatbot** — Import `proc_name.ash` and call `procTurn(sender)`
  before any code that skips your own messages. See the example below.
- **A chatbot installed by another project** — If it has a setting for passing
  the sender to another script, point that setting at `proc_chatline.ash`.
  Editing its installed files will lose your changes on update.

```ash
import <proc_name.ash>

void main(string sender, string message, string channel) {
    procTurn(sender);
    // Continue with your existing handler.
}
```

Open chat, then run `proc on`. Try two messages in `/clan` with a pause between
them. The first uses your current name. After KoLmafia sees it, ProcAndRoll
selects the next name for the following message.

## Commands and settings

| gCLI command | What it does |
| --- | --- |
| `proc` | Refresh the list, sync to the checked name and show rotation status. |
| `proc next` | Switch once, even with rotation off. Report the result or reason for failure. |
| `proc on` | Enable rotation and sync to the character sheet. |
| `proc off` | Stop automatic changes. Leave the current name in place. |
| `set procIncludeNone = false` | Skip the plain name. Use `true` to include it again. |

The settings are `procRotate` (default `false`) and `procIncludeNone` (default
`true`). Rotation needs two eligible choices. If you own just one proclamation,
keep the plain name in the cycle.

## If the name stays the same

1. Run `proc`. This also resyncs after a purchase or a change made with the
   character sheet's cog.
2. Try `proc next` to check that KoL accepts a change. Automatic rotation stays
   quiet so it won't interrupt chat.
3. Check the chatbot slot and channel. In KoLmafia r29552 the standard hook
   receives `/clan`, `/hobopolis`, `/slimetube`, `/dread`, `/hauntedhouse` and
   `/talkie`. It misses `/games`. Private messages can reach the hook too,
   but only a matching sender triggers rotation.

Fast messages can share a proclamation if the first switch is still in flight.
Bot announcements sent under your name also count. Use `proc off` before a
burst of scripted chat if you want to avoid a request for every line.

## How rotation works

Both chat adapters call `procTurn(sender)`. The three-argument adapter fits
KoLmafia's chatbot interface. The sender-only adapter accepts a missing argument
without prompting. Decorated senders are matched using `data-pname` when
available, with a tag-stripping fallback for names split across spans.

The character sheet supplies both the choices and the current position.
ProcAndRoll matches radio buttons to their labels, follows the displayed order
and keeps the IDs and names in the daily `_procList` cache. `_procLast` holds
the last confirmed selection. A missing or invalid cache requires one fresh
read before choosing a target.

A normal turn makes one POST to `charsheet.php` with `action=namecgi`, the
chosen `whichcgi` and the session password. The returned sheet must have exactly
one checked radio and it must match the request. That response refreshes the
cache. An unconfirmed change clears the cached list so the next turn reads the
sheet again. ProcAndRoll never retries a switch on the same message.

## Development

From the repository root, run the static checks alone or pass a KoLmafia jar
or executable to also run the ASH suite and verify all three entry points.
The client check uses a temporary directory and needs no login.

```sh
python3 .github/check.py
python3 .github/check.py /path/to/KoLmafia.jar
```

For an interactive development install, run
`tools/dev-install.sh /path/to/KoLmafia-root` after edits, then
`call tests/proc_name.test.ash` in the gCLI. The installer copies the scripts
and tests, replacing files of the same name. Use a separate test install.

Use invented names and handwritten fixtures. Keep real character sheets,
session details, chat logs and player history out of the repository.
