# ProcAndRoll

Rotate your Kingdom of Loathing name proclamation after you speak. Public
channels use the KoLmafia relay browser. Clan chat and several other channels
use the chatbot. Rotation starts **off**.

## Already using the cleanup-rotation branch?

Run these in KoLmafia's graphical CLI, then **reopen or reload the chat pane**.
Keep your current chatbot setting.

```
git update sticky-ricky-01-ProcAndRoll-cleanup-rotation
proc on
```

Try two lines in `/games`, `/radio`, `/newbie` or `/trade`. Give the first
line a moment to appear before sending the second. The first uses your
current proclamation. The switch happens after KoL confirms the line.

## Try it

For a new install, use the following commands. Keep only one copy installed.
If another project supplies `relay/mchat.ash` or `relay/lchat.ash`, check for
a conflict before installing. KoLmafia can only use one override per page.

```
git checkout sticky-ricky-01/ProcAndRoll cleanup-rotation
proc
proc on
get chatbotScript
```

`proc` lists the proclamations you own and highlights the active one. It leaves
your name alone. To try a single change, run `proc next`.

Open or reload **tabbed chat in the relay browser** for public channels. No
chatbot is required for those. Classic relay chat also works when KoL's send
confirmation shows the channel in brackets and a sender link. Unlabeled
classic lines are skipped. The standalone desktop chat window and direct
game website do not load the relay hook.

For clan chat, KoLmafia has one chatbot slot. Pick the setup that fits it.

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

Open chat and try two messages in `/clan` with a pause between them.

## Commands and settings

| gCLI command | What it does |
| --- | --- |
| `proc` | Refresh the list, sync to the checked name and show rotation status. |
| `proc next` | Switch once, even with rotation off. Report the result or reason for failure. |
| `proc on` | Enable rotation and sync to the character sheet. |
| `proc off` | Stop automatic changes. Leave the current name in place. |
| `set procIncludeNone = false` | Skip the plain name. Use `true` to include it again. |
| `set procPublicChat = false` | Disable the public relay hook only. Set to `true` and reopen chat to restore it. |

`procRotate` defaults to `false`. Both `procPublicChat` and `procIncludeNone`
default to `true`. Rotation needs two eligible choices. If you own just one
proclamation, keep the plain name in the cycle.

## If the name stays the same

1. Run `proc`. This also resyncs after a purchase or a change made with the
   character sheet's cog.
2. Try `proc next` to check that KoL accepts a change. Automatic rotation stays
   quiet so it won't interrupt chat.
3. For public chat, check that `procRotate` is on and `procPublicChat` hasn't
   been disabled. Reload the relay chat pane after enabling rotation.
4. For chatbot channels, check the chatbot slot. In KoLmafia r29552 the standard hook
   receives `/clan`, `/hobopolis`, `/slimetube`, `/dread`, `/hauntedhouse` and
   `/talkie`. The public relay hook skips those channels to avoid double turns.
   Private messages can reach the chatbot too, but only a matching sender
   triggers rotation.

Fast messages can share a proclamation if the first switch is still in flight.
Bot announcements sent under your name also count. Use `proc off` before a
burst of scripted chat if you want to avoid a request for every line.

## How rotation works

The relay hook observes completed chat responses in the browser. It sends no
chat commands and adds no polls. In tabbed chat it recognizes your player ID
on public lines and emotes. It ignores startup history and remembers the
latest handled public message ID in `_procPublicMid` so a repeated poll
cannot rotate twice. Classic chat uses only labeled send confirmations.
The local callback receives session and player identifiers, the channel and
a message ID or classic marker. No chat text is forwarded or stored by
ProcAndRoll.

Both chatbot adapters call `procTurn(sender)`. The three-argument adapter fits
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
or executable to also run the ASH suite and verify all six entry points.
The client check uses a temporary directory and needs no login. The browser
response tests use the built-in Node.js test runner.

```sh
python3 .github/check.py
python3 .github/check.py /path/to/KoLmafia.jar
node --test tests/proc_public_chat.test.js
```

For an interactive development install, run
`tools/dev-install.sh /path/to/KoLmafia-root` after edits, then
`call tests/proc_name.test.ash` in the gCLI. The installer copies the scripts
and tests, replacing files of the same name. Use a separate test install.

Use invented names and handwritten fixtures. Keep real character sheets,
session details, chat logs and player history out of the repository.
