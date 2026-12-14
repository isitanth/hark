# Changelog

What changed in Hark, newest first. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).
Each release is also on the [Releases](https://github.com/isitanth/hark/releases) page, with its disk image.

## [Unreleased]

## [0.2.4] - 2026-12-14

### Added

- The Ask panel's rendered answer can be selected with the mouse: a drag over it selects the answer's text and copies
  it, and a click opens the editor to write in it, the same editor the Edit control opens, with Done rendering the
  answer again.

## [0.2.3] - 2026-12-14

### Added

- The Ask panel renders the model's markdown — bold, italics, headings, lists, tables and code — as the answer streams
  and in review; the review shows the answer rendered, and its Edit control opens the raw text for tweaking, with Done
  closing it again.

### Changed

- The ask prompts no longer ban markdown: what the panel renders is what the model wrote, and Insert and Copy place the
  plain text.

### Fixed

- A commands.yaml nested hundreds of levels deep, or built from anchors and aliases, is refused like any other invalid
  file instead of making Hark quit or hang at launch and at every reload. In a file edited by hand, a `&` right after a
  space and before a word (`Ben &Jerry`) now reads as an anchor; Settings writes such text so that it reads back.
- An exact answer whose formula adds hundreds of terms one by one is refused as an invalid plan instead of making Hark
  quit in the middle of the ask, and the model is asked again to use a sum. Formulas of up to about 160 terms in a row
  still work.
- An exact percentage of a total the model wrote out term by term no longer freezes Hark: the check took twice as long
  with each term, minutes from about 30 terms.

## [0.2.2] - 2026-11-06

Several exact figures pasted into Numbers stay whole, one per row, and VoiceOver reads a single exact result once.

### Fixed

- Several exact results pasted onto a Numbers cell keep each figure whole, one per row: Copy, and Insert when the
  figures land on the clipboard, add a one-column table beside the text, where Numbers split each French figure at its
  decimal comma (89 | 67,00 €). TextEdit, Notes and Mail paste the figures as a table; one result is copied as before.
- VoiceOver reads a single exact result once: it read the figure again as the result line's value. When the figure
  shown is rounded, the exact value still follows it.

## [0.2.0] - 2026-11-06

Several exact figures from one framed table, numbered and reusable in a follow-up, with the cells they used lit on the
window itself; and requests you can type instead of saying them.

### Added

- Type your request instead of speaking it. When the Ask panel listens (the Ask key, Services › Ask Hark, or a
  follow-up), start typing in its field: the microphone stops at the first character, Return sends, ⌥Return starts a
  new line, and the Ask key sends too. A frame drawn with ⌃⌥ still goes with what you type. Accents from a dead key or
  a held key work, and Esc closes an accent before it cancels the ask. Speaking works as before.
- Several exact results in one ask. Ask for up to three figures over a framed table (a total, an average and the
  largest line, say): Hark computes each one on its own and numbers them ①②③ across the conversation. A figure that
  cannot be trusted shows its number and why, and the others stay. Copy and Insert take the figures one per line.
- Reuse a result in a follow-up: "multiply result 1 by 12" computes from the exact value Hark kept, and the working
  line shows "① €89.67 × 12 =".
- The cells a result used light up on the window itself, not on a copy of the screen. Click a result's number, or press
  ⌘1 to ⌘3, to light up its cells. They hide while the page may move (a scroll, a key, a click in the frame, a move or
  a resize of the window) and come back once Hark finds them again; if it cannot be sure, the panel says so.

### Changed

- The working line names its functions in words, as VoiceOver reads them: "highest (38, 79.19, 47.29) =" instead of
  MAX(…).

### Fixed

- Cells a result only counted or compared are outlined in blue: their grey outline faded to nothing over a white page
  in dark mode.

## [0.1.0] - 2026-11-04

Exact figures from a framed table: Hark reads the cells on your Mac, the model writes only the formula, and Hark
computes the result itself.

### Added

- Exact figures from a framed table. Frame part of the screen with ⌃⌥ and ask for a calculation (a total, an average,
  a difference, a percentage, the largest line): Hark reads the cells on your Mac, the model only writes the formula
  over them, and Hark computes the result itself, shows the working and lights the cells it used on screen. Copy and
  Insert take the result alone. On macOS 26 and later; Settings › Ask has the switch.

### Changed

- When you ask about a framed region and the answer needs a calculation, the model now shows the figures it uses and
  the calculation first, and gives the result alone on the last line. Asked for the result first, it wrote a total
  before adding anything and was usually wrong: on 20 test tables, 18 results are right this way, against 1 before.
  In a conversation, an earlier turn that computed a figure folds to its result line, not to the first line of its
  working.

### Fixed

- The Ask panel no longer quits while its answer grows: a height that fell between two points made it resize itself
  until it crashed, after a framed follow-up for example.

## [0.0.9] - 2026-10-24

Polish after 0.0.8's Liquid Glass: the Ask panel's buttons stay readable when you work in another app, and the
Settings panes line up.

### Fixed

- On macOS 26 and later, the Ask panel's buttons no longer look disabled when you click back into the app you were
  in while the answer shows: their labels stay readable and the main one, Insert, Replace or Copy, stays blue.
- A streaming answer in the Ask panel starts on the first line of its box, where the editable answer then takes its
  place, instead of under a blank line.
- The Settings panes line up: in Ask, the server address and API key fields start at the same edge in French too;
  Log's filter sits as far below the toolbar as the other panes' content; and on macOS 26 and later, Commands and
  Log no longer draw a line under the toolbar.

## [0.0.8] - 2026-10-23

Settings redrawn: a resizable window with its panes in a sidebar, in macOS 26's Liquid Glass design, and Hark can
show in the Dock.

### Added

- Settings › General › Show Hark in the Dock: Hark gets a Dock icon, a place in ⌘Tab and its own menus, and a
  click on the icon with no window open opens Settings. Off by default; Hark stays in the menu bar either way.

### Changed

- Settings is a normal window with the panes in a sidebar. It can be resized, remembers its size and place, and
  every pane fills it: the commands table and the log list take the extra height. ⌘, opens it.
- On macOS 26 and later, Settings, the menu bar panel and onboarding take the Liquid Glass design; they were drawn in
  the macOS 15 look.
- Scroll bars in Hark's windows hide when you are not scrolling, also with a mouse connected, as they do with a
  trackpad alone. "Show scroll bars: Always" in System Settings keeps them on show; Hark reads that setting when it
  starts, so a change to it takes effect the next time Hark opens.

### Fixed

- Settings › Commands is no longer cut off above and below its table.
- The Settings panes line up: in Commands, the opening verbs, skipped words and polite endings start at the same
  column and the table names its Test column; in Model, the note and Delete all models… sit in line with the
  models; Log keeps the same side margins as the other panes.
- Delete all models… and each model's Delete… are readable in dark mode: plain buttons, with the red kept for
  their confirmation, which deleting one model now asks for as well.

## [0.0.7] - 2026-10-23

### Changed

- The Settings tabs all have the same width and are evenly spaced, so the selection is the same size on every tab;
  the window is a little wider so all seven fit.

## [0.0.6] - 2026-10-23

Ask Hark keeps the conversation: follow an answer up with the Ask key, in words or with another part of the
screen, until you close the panel.

### Added

- Ask Hark keeps the conversation: while an answer shows, press the Ask key again and keep talking about the same
  selection or frame, and hold ⌃⌥ to show it another part of the screen as you go; closing the panel ends the
  conversation, and the frames go with it.

### Changed

- Settings › About ends with "Engineered with ❤️" in every language.
- While the Ask panel is open, the talk key says how to close it before dictating, instead of doing nothing.

### Fixed

- The Ask panel, on macOS 26 and later, and the recording panel no longer show a thin dark rectangle around their
  rounded corners: their shadows follow the rounded edge.
- Hark relaunched right after quitting could start without its speech model, and every dictation and ask then failed
  until the next restart. It now loads the selected model at every launch.

## [0.0.5] - 2026-10-22

A better Liquid Glass design for the Ask panel, in line with macOS 27's Human Interface Guidelines. Screen context:
show Hark part of the screen while you ask, for richer requests, with a gesture that stays out of the way.

### Added

- A polite ending may follow the app in a voice command: "ouvre Safari, s'il te plaît", "open Safari please". The
  phrases are listed under `endings:` in commands.yaml; without that key they are "please", "s'il te plaît" and
  "s'il vous plaît", and `endings: {}` turns them off. Settings › Commands shows them.
- "Arke" counts as the name at the start of a request, like "Hark", "Arc" and "Ark".
- Ask Hark can use Claude: pick Claude (Anthropic) under Settings › Ask › Provider, paste a key from the Claude
  Console and test it. Hark speaks Anthropic's Messages API (`api: anthropic` in a profile of commands.yaml), with
  `claude-opus-5-5` at low effort by default. Each provider keeps its own key in the Keychain, so switching back to
  the local server keeps its key.
- Ask Hark can see part of your screen: during an ask, hold ⌃⌥ and drag a frame around what you mean, and keep
  talking. The frame goes to the model with your words, and the model first says in one line what it understood you
  want, then answers. The frame stays in memory and is never written to disk or to the log; when the model is not on
  this Mac, the panel names where it goes. macOS asks for Screen & System Audio Recording the first time you frame
  something, and again after about a month without a capture. With the disk image's ad hoc signature, it asks again
  after each update.
- Hark says when a model cannot read images, and why: the model named, MTPLX running in AR mode, or the permission
  missing, each with what to do. Settings › Ask shows whether the model reads images and whether Hark may capture the
  screen.

### Changed

- The menu bar icon is a drill, like the app icon, and its shape says what Hark is doing: an outline at rest, filled
  while it records, with a dot when the recording is hands-free, the battery alone while it transcribes, a sparkle
  while the model answers, "!" for a problem to look at, and a cross for a second when what you said came to nothing.
  Three short animations go with it: the trigger when a recording starts, the bit turning while Hark works, and a
  shake when something failed. None play when Reduce Motion is on.
- "application", "appli" and "app" are skipped words in voice commands, so "Hark, ouvre-moi l'application Messages"
  opens Messages.
- The Ask panel is redrawn in Liquid Glass, following macOS 27's Human Interface Guidelines, on macOS 26 and later;
  it keeps its look on earlier versions.

### Fixed

- A commands.yaml that was never edited, from 0.0.3 or 0.0.4, now takes the current default at launch. Before, it
  kept the verbs of the version that installed it. An edited file is never replaced.
- The last words of an answer no longer go missing from the Ask panel when they arrive just as the answer ends.

## [0.0.4] - 2026-09-29

### Added

- The Ask key (⌃⌥A by default): hold it while you speak, or tap it to start and again to stop. With text selected,
  it is Ask Hark on that text, with Replace. With nothing selected, it is the assistant: ask a question or for a piece
  of writing, and the answer streams into the panel, with Insert at the cursor when a text field has focus, else Copy.
- "Hark, …" on the talk key does the same, with "Hey", "Hello" or "Salut" allowed before the name. Whisper writes a
  French "Hark" as "Arc", so "Arc" and "Ark" count too. "Hark, open Safari" still opens Safari.
- The Ask key and "Hark, …" read the selection through Accessibility, and with ⌘C only in apps where Accessibility
  returns nothing (web pages, Mail, Chromium and Electron apps), with the clipboard put back. Never in editors where
  ⌘C copies the whole line, never in a password field.
- Voice commands know the tu, vous and nous forms of the French verbs ("ouvre", "ouvrez", "ouvrons"), and skip small
  words inside an app name.

### Changed

- Before Replace or Insert, Hark checks the selection in those apps too, and compares words rather than white space.
- The panel's recent list marks asks and shows the model's time. When the model server has a problem, the panel says
  which one and which Settings tab fixes it.

### Fixed

- Dictation types into a Mail draft. It used to go to the clipboard.

## [0.0.3] - 2026-09-28

### Added

- Ask Hark: select text in any app, choose Services › Ask Hark, and say what to do with it ("summarize this", "make
  it a bulleted list", "translate into English", or a question). The answer streams into a panel at the top right of
  the screen, where you can edit it, then Replace the selection (⌘↩), Copy it, or Cancel (Esc).
- Settings › Ask: the address of an OpenAI-compatible model server (one on your Mac by default) and its API key, kept
  in the Keychain. Dictation and commands never depend on it.
- The log records each ask as one line, with the model and its time. The selected text and the answer are never
  written to disk.

### Changed

- commands.yaml is version 3, with an optional `llm:` block. Version 2 files still read.
- Replace checks first that the same app is in front and its selection has not changed; otherwise the answer goes to
  the clipboard. The panel can be dragged and remembers where you leave it.

## [0.0.2] - 2026-09-28

The first public release.

### Added

- Dictation into the focused field: press ⌃⌥V to start and again to stop, or hold it and let go. ⌃⌥Esc cancels.
- Voice commands: an opening verb and an app, "open Safari", "ouvre le Finder". Everything else is dictated as text.
- Local transcription with whisper.cpp, on the GPU with the Neural Engine for the encoder. Three models: Small, Medium
  and Large v3, downloaded in Settings › Model.
- English and French: the language is detected on each utterance, or fixed in Settings. The app comes in both.
- The clipboard when no text field has focus, with a notification. Text for a password field is copied concealed and
  kept out of the log.
- A recording panel with the voice's spectrum, the elapsed time and an optional live transcript. Other audio is
  lowered while you speak.
- The log: one JSON line per utterance, in `~/Library/Application Support/Hark/logs/`.
- Commands in `~/Library/Application Support/Hark/commands.yaml`, edited in Settings › Commands and reloaded when the
  file changes. If an edit breaks it, Hark keeps the last good version and the menu bar icon says so.

[Unreleased]: https://github.com/isitanth/hark/compare/v0.2.2...HEAD
[0.2.2]: https://github.com/isitanth/hark/compare/v0.2.0...v0.2.2
[0.2.0]: https://github.com/isitanth/hark/compare/v0.1.0...v0.2.0
[0.1.0]: https://github.com/isitanth/hark/compare/v0.0.9...v0.1.0
[0.0.9]: https://github.com/isitanth/hark/compare/v0.0.8...v0.0.9
[0.0.8]: https://github.com/isitanth/hark/compare/v0.0.7...v0.0.8
[0.0.7]: https://github.com/isitanth/hark/compare/v0.0.6...v0.0.7
[0.0.6]: https://github.com/isitanth/hark/compare/v0.0.5...v0.0.6
[0.0.5]: https://github.com/isitanth/hark/compare/v0.0.4...v0.0.5
[0.0.4]: https://github.com/isitanth/hark/compare/v0.0.3...v0.0.4
[0.0.3]: https://github.com/isitanth/hark/compare/v0.0.2...v0.0.3
[0.0.2]: https://github.com/isitanth/hark/releases/tag/v0.0.2
