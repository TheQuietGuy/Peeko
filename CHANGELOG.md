# Changelog

Every release of Peeko (called Perch from 2.0.0 to 2.5.1, Dynamic Ledge before that and Dynamic
Notch until 1.4.0), newest first. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and versions follow
[Semantic Versioning](https://semver.org/): new features bump the middle number, fixes bump the
last one.

## [Unreleased]

## [3.5.0] - 2026-12-27 — Crystal Clear

### Added
- Live Captions (⌃⌥7): what your Mac plays, or what the microphone hears, as words under the notch while you work. Open it for the whole transcript with times, a summary, Copy and Save file. Everything happens on this Mac; the sound isn't kept, and the words go when you clear them or quit. It stops by itself after ten quiet minutes. Needs macOS 26, and a one-time download from Apple for a language your Mac doesn't have yet.
- Ask (⌃⌥6, or the Ask button on Home): one bar for everything. Type a sum, "5 km in miles", "timer 25", "todo buy milk", a tool, an app, or part of a clip or file name, and press Return. Questions go to Apple's model on your Mac, which can be wrong and doesn't know today's news.
- Writing help in Ask for the text you copied last: fix it, shorten it, make it friendlier, summarise it or draft a reply. Needs Apple Intelligence.
- Inbox (⌃⌥8): keeps the notifications you'd otherwise miss, up to 50, in memory only. Off until you turn it on; needs Accessibility access. Notifications silenced by a Focus never show a banner, so they aren't kept.
- Script cards: any script can show its progress beside the camera and in Inbox by writing a small JSON file. Cards can't run anything.
- Screen Grab (⌃⌥9): drag over part of the screen and the picture lands in Files. Type "grab text" in Ask to copy only the words. Needs Screen Recording access.
- Arrange Windows (⌃⌥0): thirteen places for the window you're using (halves, quarters, thirds, fill, centre), the next screen, and Put back. Needs Accessibility access.

### Changed
- Glass is really see-through now: the whole panel is clear glass with a light smoke, instead of near-black with a frosted edge. Text, cards and buttons on it are brighter so they stay readable, and Reduce Transparency or Increase Contrast in System Settings makes it solid. Closed, it's still the plain black notch.
- Black catches a little light along its lower edge when open (not in Pitch Black), Brutal has a bolder outline and plate, and Dot Matrix's grid is brighter near the camera and fades behind what you read.
- The tool grid puts the everyday tools on its first page. Stopwatch, Countdowns, Voice Memo, Mirror and Colours moved behind More.

### Fixed
- Typing a new countdown or a city for Weather is no longer lost when the pointer drifts off the notch.
- A finished voice memo shows in Finder when Files is switched off, instead of opening Files anyway.

## [3.3.0] - 2026-12-21 — Pip has feelings

### Added
- Thirteen new faces for Pip, each tied to something real: follows a file you drag, hearts when you rest the pointer on it, a hop for the charger, headphones, a coming meeting, a timer you stopped, a break you took, a shortcut that failed or a lost connection, a muted microphone, music, freezing weather, late nights and quiet minutes. See them all in Settings › Appearance › Pip's faces.
- Hide While Focusing: pick apps to keep out of sight during a focus session. They keep running, and "Open anyway" on the notch lets one through. Settings › Activities & Alerts.
- Rest your eyes: a nudge to look far away every 20 to 60 minutes. It waits for a pause in your typing, stays quiet during calls and timers, and counts time away as a break. Off until you turn it on.
- App Volume (⌃⌥5): turn one app down or mute it, from a list of the apps playing sound. An app at 100% is left alone. If Peeko quits, crashes or you switch to AirPods or another output, the app's own sound comes back at once; after a switch Peeko then turns it down again there. Volumes go back to 100% when Peeko quits. Needs macOS 14.4 and System Audio access.
- Clean Keyboard (⌃⌥4): locks the keyboard for up to a minute so you can wipe it. Unlock with the mouse. Needs Accessibility access.
- Internet alerts: the notch says when the connection drops and when it's back. Short drops are ignored.
- Export and import your settings (Settings › General › Backup), without notes, clips, history or sign-ins.
- File tools: drop files of one kind on the notch and the likeliest jobs are there by name, such as Convert, Compress Image and Remove Background, with All Tools for the rest. With several files, the wand on each one works on that file alone. Results are saved beside the original, which is never changed, and nothing is uploaded.
  - Video: convert (MP4, MOV, H.264, HEVC), compress, resize, trim, change speed, mute, replace the sound, merge, make a GIF, extract frames or sound.
  - Sound: convert to M4A, WAV or AIFF, and trim.
  - Pictures: convert (also to PDF), compress, resize, rotate or flip, trim empty edges, watermark, remove the background, remove metadata, read the text.
  - PDF: convert to Word, RTF, HTML, OpenDocument or plain text (the text, not the layout), compress, turn into images, merge, split, extract, delete or reorder pages, add or remove a password, read the text (scans too).
  - Documents: Word, RTF, HTML, Markdown, text and OpenDocument to each other or to PDF.
  - Any file: rename copies, zip, unzip. Text: word counter, change case, QR code.

### Changed
- Every tool by name, no shortcuts needed: the grid button now says Tools, the grid opens on what you use most with More for the rest, and an Edit button picks the ones beside Home (holding a tile still works). Right-click a tile to open it or keep it beside Home.
- A Tools list when you right-click the notch, and in the menu bar menu, where it replaces the separate Stats and Weather items.
- Zip, Clear and All Tools in the tray have names instead of only icons. Right-click a file for its likeliest jobs.
- Lighter: live music bars do about half the drawing, and the song's key is worked out twice a second instead of thirty times.
- Moving the pointer over the tool grid takes about half the work in Dot Matrix, where long names shrink to fit. Long names there, like Clipboard, are no longer cut off.
- Live music bars stop listening after half a minute of silence, which could keep the Mac from sleeping, and check again now and then.
- The check for voice notes in WhatsApp and Telegram runs only while one of them is open and the display is awake.
- More motion where it says something: the marker in the top bar slides to the page you open, file tools slide in and back out, the tray gives a little under a file that lands, and ticks, finished tools and the charger's bolt hop once.
- Buttons press without a wobble.
- Reduce Motion now covers the panels too: springs become a short ease and slides become fades.
- A mouse wheel moves the rows that run sideways (file tools, files, clips, countdowns). File tools fade out at the edge when there are more. Trackpad swipes are unchanged.

### Fixed
- Renaming or moving a pinned file no longer drops it from the tray.
- A full to-do list makes room by removing the oldest finished item, never an open one. With 50 open ones it keeps what you typed instead.
- A coding assistant's question that you set aside comes back when the notch closes by itself.
- Renaming a file in Downloads is no longer announced as a finished download.
- Large, smooth GIFs are kept short enough not to fill the memory.
- An update cleans up after itself, and reminders late on the day the clocks go back are shown.
- Focus sound (brown or pink noise) no longer crashes Peeko when a focus session starts, and it carries on when you switch to AirPods or another output.
- A voice memo is saved if Peeko quits while recording, and automatic updates wait for a memo or a file tool to finish.
- Converting a file no longer hides behind a faint button that showed only under the pointer.
- Merge into PDF makes photo pages paper-sized instead of metres tall, and says so when a file is locked or can't be read instead of leaving it out.

## [3.2.0] - 2026-12-12 — Pick up where you left off

### Added
- Anchor: type what you're doing in the Stopwatch panel (⌃⌥S) and press Return. It stays under the notch with the time while you work, and Pick Up reminds you of it after a break.
- Pick Up Where You Left Off: back from a lock, sleep or a call of five minutes or more, the notch shows the app and document you were in. Click to carry on. On by default in Activities & Alerts.
- Stats battery card: where the power goes (in from the charger, used by the Mac, into or out of the battery), why a plugged-in Mac isn't charging (full, holding at a limit, charger too weak), and a Charge Limit button that opens Battery settings.
- Stats busiest apps: rank by CPU, power (watts per app), memory or disk writes.
- Stats warns when the disk is 90% full; click to open Storage settings.
- Studio (⌃⌥1): a synth you play from the keyboard, GarageBand Musical Typing style (A to ' for the notes, Z and X for the octave) or with the mouse or a MIDI keyboard. Four waves, tone, edge, fade in, ring, echo and space, five starting sounds, an arpeggiator, and Dream, ambient music that plays itself.
- Jam along: the synth listens to the song playing, finds its key and snaps every note into it, so nothing sounds wrong.
- Studio drums: kick, snare, hat and clap on a 16-step pattern, played on A S D F. Hit a pad while it plays to record it in.
- Studio tuner (it listens to the microphone only while open and keeps nothing) and metronome, with tap tempo and the playing song's tempo.
- Visualizer (⌃⌥2): what your Mac is playing in 32 bands, as bars, mirror, wave, radial or LED dots, in the album's colours, with falling peak caps, the song's tempo and key, and a flash on every beat. It can show the Studio's sound instead.
- Pulse to the beat: the song's colour glows around the notch on every beat Live music bars hears, and fades; the notch itself stays still. Off by default; turn it on in Settings › Now Playing.
- Voice Memo (⌃⌥3): one press records, the next saves it to Music › Peeko Memos and puts it in the tray.
- Convert sound, video and documents, not just pictures: MP3, WAV, AIFF, M4A and FLAC to M4A, WAV or AIFF; MOV and MP4 to each other (no re-encoding) or to just their sound; Word, RTF, HTML, text and OpenDocument to each other. A Convert button shows on every file in the tray as you point at it.

### Changed
- The open notch is a row of places. Swipe sideways with two fingers to move from Home to the shortcuts beside it and back, and each page slides in from the side you're heading to. Pages that scroll sideways themselves (Clipboard, Files, Countdowns) keep their scrolling.
- Home leads with what matters now: a meeting starting within 15 minutes moves to the front, with a Join button when it has a call link.
- The launcher's grid has a second page for the new Studio, Visualizer and Voice Memo tiles; names never shrink to fit.
- Live music bars leave Peeko's own sound out, so the bars and key guess hear only other apps.
- A redesigned frontend. Every panel now shares one card: the same corners, spacing and fill, with inner shapes that nest. Home is a row of matching cards instead of loose columns split by lines, in both the standard and elongated layouts.
- Quick actions (timer presets, Focus, Connect, shortcuts) wear a soft wash of their own colour, so Timer reads orange and Calendar red at a glance. Dot Matrix stays grey.
- The grid shows each feature's ⌃⌥ shortcut only under the pointer, and long names like Stopwatch fit.
- Countdowns share the row instead of leaving half the panel empty; Clipboard's Search and Clear sit in their own card; the GPU graph fills its tile.
- Settings: the sidebar is grouped (Peeko, Features) with coloured icons like System Settings, Now Playing and Coding Assistants have their own pages instead of hiding in General, and Settings reopens where you left it.
- Alerts lead somewhere: a charging or low battery alert opens Stats (low battery shows apps by power), and a meeting alert joins the call or opens your day.

### Fixed
- Converting a photo keeps which way up it was taken, so a phone picture no longer turns sideways.

## [3.1.0] - 2026-12-08 — More music sources

### Added
- **Telegram and other untitled audio.** Voice messages and audio files without song tags
  (Telegram Desktop, and any app that plays without a title) now show in the notch under the
  app's name, with its controls, like Control Center.
- **Voice notes from apps that don't report them.** Telegram's App Store app and WhatsApp don't
  tell macOS what they're playing; Peeko now shows them while they play, from their sound
  alone. Message sounds and calls are left out, and the buttons open the app.
- **Sleep timer** on the music view: pause after 15 to 90 minutes, with a countdown.
- **Favourite button** for Apple Music songs, like the heart in Music's own player. macOS asks
  once for permission to control Music, the first time you tap it.
- **Scrobbling to ListenBrainz** (Settings › Now Playing): paste your token once and each song
  you play for half its length, or 4 minutes, is logged to your profile. Only the artist, title,
  album and length are sent; the token stays in the Keychain.
- **Google Calendar** (Settings › Home & Widgets › Calendar): shows whether a Google account is
  connected, and opens Internet Accounts to add one. Its events then appear in the notch like
  any other calendar's, without Peeko ever seeing your Google password.

### Fixed
- Two lyrics tests that waited a fixed time could fail on a busy Mac; they now wait for the
  answer.

## [3.0.5] - 2026-12-07

### Changed
- **Every theme has its own typeface**, bundled with Peeko, in place of variations of the
  system font: Bricolage Grotesque for Black (plain when small, with ink traps when big), Outfit for Glass, Space Grotesk for Brutal, Doto for Dot Matrix
  (round LED dots, so numbers look like a display) and Tilt Neon for Neon (letters bent like
  glass tube). They're used across the notch: numbers, lyrics, labels and the scrolling song
  title. Brutal's big numbers are always bold, like a poster, and Dot Matrix uses its biggest
  dots for small text so it stays readable. Settings keeps the system font. All five are free under the SIL Open Font License,
  included in the app.

### Fixed
- **The notch now steps aside for more full-screen apps and games.** On Macs with a notch,
  apps that go full screen below the camera housing weren't noticed, and neither were games
  that open their full-screen window a few seconds after launch or Windows games run through
  Wine, CrossOver, Whisky or Marquee (like Counter-Strike 2).

## [3.0.0] - 2026-12-07 — The Neon Fun update

### Added
- **Neon theme.** Pure black at rest. Once the notch opens, a glowing neon tube traces its edge
  in the song's colour (cyan when nothing's playing) and flickers on once, like a sign warming
  up. The line being sung and Pip's eyes glow too. When a timer, focus session, build or
  download finishes, the tube runs once through every colour. With Reduce Motion it just lights,
  with no flicker or colour sweep. Choose it in Settings › Appearance.
- **Lyrics for more songs.**
  - Songs that LRCLIB has only as plain text now show lyrics, with the timing spread over the
    song and a "≈" beside the timing buttons to say it's approximate.
  - Your own lyrics: put `Artist - Title.lrc` (or `Title.lrc`, or `.txt` for plain text) in
    Music › Lyrics and Peeko uses it first.
  - **NetEase lyrics** (opt-in, off by default) for songs neither LRCLIB nor Spotify has,
    especially Asian pop. NetEase doesn't offer this publicly, so it may stop working.
  - Songs LRCLIB marks as instrumental stop the search there, so no wrong lyrics are guessed
    for them.
- **Arabic in Latin letters.** With Romanised lyrics on, Arabic lines are spelled the way people
  text them ("habibi ya nour al-'in"). Vowels that aren't written in the Arabic are guessed.
- **Translation** recognises Spanish, French, Italian and Arabic lyrics, as before for other
  languages (macOS 15 or later).

- **Every theme has its own typeface**, all versions of Apple's system font: Black stays SF
  Pro, Glass is Rounded, Brutal is Expanded like a poster, Dot Matrix is Mono throughout, and
  Neon is Condensed like tube lettering. Lyrics follow the theme too.
- **Numbers and lyrics are drawn in the theme's style**, like a display: Dot Matrix makes them
  out of dots, Glass frosts them, Brutal gives them a hard shadow, and Neon makes them glow
  (only the line being sung, so the rest stays calm). Timers, temperatures and stats follow too.
- **Neon Runner** (⌃⌥Q, in the grid): a one-button game in the notch. Click to run, click to
  jump the blocks; it speeds up as you go and remembers your best.
- **Teleprompter** (⌃⌥V): your Notes, large, scrolling past a reading line at a speed you set.
  Pair it with Hide from Screen Sharing for calls.
- **Focus sounds**: brown or pink noise while a Pomodoro runs, made on your Mac (no downloads).
  It stops when the session pauses or ends.
- **Focus bloom**: a little flower grows beside the Pomodoro clock, from seed to bloom. It never
  wilts.
- **Focus card and badges**: copy a picture of this week's focus (bars, total, streak) with the
  badges you've earned, like "7 days in a row" or "10 hours focused".
- **Confetti** when a timer, focus session, build or download finishes (Settings › General;
  never with Reduce Motion).
- **Pip reads the room**: narrowed eyes and a bead of sweat when the Mac is running hot, sleepy
  eyes when the battery is nearly empty.
- **Big Line** on the lyrics page (in the … menu): just the line being sung, karaoke-size.
- **Magic Keyboard, Mouse and Trackpad battery** in Stats.

### Changed
- **Neon, redone**: violet glass instead of black, with nothing held back over the camera, and
  a tube whose colours turn slowly around the edge, led by the song's colour.
- The grid holds eight across, so everything still fits on one page, with one-word names.
- The theme cards in Settings wrap onto a second row in a narrow window.

## [2.9.0] - 2026-12-05

### Changed
- **Busiest apps in Stats count an app once.** Helper processes are added into their app, so
  "Claude Helper (Renderer)" and "Claude Helper" no longer take two of the four rows.
- **Brutal cards match.** The music card on Home now has the same white edge and offset plate as
  the Countdowns and Stats cards.

### Fixed
- **The date on Home was cut to "Sun 2…"** when the weather sat beside it. It now leaves out the
  month ("Sun 29") instead.
- **MacBook Pro with the Dynamic Island.** Peeko no longer draws over Apple's island: on that
  screen it always uses the pill, floating just below the menu bar. If detection gets it wrong,
  `defaults write com.sarhan.Perch display.systemIsland -bool YES` (or `NO`) settles it.
- **Tap outside to close on touch screens.** Tapping another app, or anywhere that takes the
  keyboard from Peeko, now closes the open notch, like a click does.
- **Displays rearranged.** When macOS moves screens around after an external monitor connects,
  the notch places itself again once the arrangement settles.
- **Less work when nobody's looking.** Pip stops blinking while the notch is hidden for a
  full-screen app, the display sleeps or the Mac is locked, and the lyric fill runs at 30 frames
  a second instead of 120 on ProMotion screens.

## [2.8.0] - 2026-11-29

### Added
- **The lyrics page.** Click the lyric line in the music view to see several lines at once:
  the line being sung large, filling in as it's sung, the next lines waiting and the last one
  fading out. Lines scroll up with a spring as the song moves on. Click any line to jump the
  song there. Instrumental breaks show three dots that light up as the break passes.
- **Fix lyrics that run early or late.** Beside the lyrics page, − and + move this song's
  lyrics by a quarter of a second. Peeko remembers it for the song. The … menu beside them holds
  translation, Latin letters, lyric cards and hiding wrong lyrics.
- **Wrong lyrics?** One click hides them for that song. Settings › Now Playing shows how many
  songs are hidden or moved and resets them.
- **Translated lyrics** (macOS 15 or later, off until you turn it on): songs in another
  language get a translation under the line being sung, made on your Mac by Apple's Translation.
  macOS asks to download each language the first time.
- **Romanised lyrics**: Korean, Chinese and Japanese kana spelled in Latin letters, so you can
  sing along. Japanese that mixes kanji is left as it is, since its kanji would come out wrong.
- **Lyric cards**: copy a picture of the line being sung, with the song, its art and colours,
  ready to paste into a story or a chat.
- Enhanced LRC files with word stamps time the sweep from them, and `[offset:]` tags are read.

### Changed
- Lyrics are set in SF Pro, the system font, in every theme, as Apple's own lyrics are. Each
  theme marks the sung line its own way: it fills with white on Black and Liquid Glass, a white
  bar runs under it on Brutal, and a single red dot sits beside it on Dot Matrix.
- Black draws a hairline in the song's colour around the notch while music plays, like iPhone's
  Dynamic Island.
- Liquid Glass keeps the song's colour as a light tint, so lyrics stay easy to read.
- Brutal's offset plate stays monochrome; the song's colour is kept for the key labels.

### Fixed
- A lyrics file with a malformed time stamp (such as `[nan:00.00]`) could crash Peeko. Anyone
  can publish lyrics, so such stamps are now ignored.
- Looser LRCLIB searches could pick a remix or another version of the song. A match now needs
  the same title once extras like "(feat. …)" and "Remastered" are removed.
- A song that started while Wi-Fi was coming back never got lyrics; requests now wait for the
  network.
- Live music bars kept listening while a timer or Home covered them. They now stop after five
  seconds out of sight.
- Skipping songs during an intro could show the next song's title cut off.
- VoiceOver now reads the lyric line, not just "Lyrics".
- The release scripts still built and signed the app under the original project's name and
  bundle id, which installed copies would have refused as an update.

## [2.7.0] - 2026-11-27

### Added
- **More songs have lyrics.** Before giving up, Peeko now searches LRCLIB again without the
  extras players add to names ("feat. …", "- 2011 Remaster", "[Official Video]", "Artist -
  Topic"), then by free text, keeping only results with the same title.
- **Spotify lyrics (opt-in).** For Spotify songs LRCLIB doesn't have: turn it on in Settings ›
  Now Playing and sign in to Spotify once, in a Peeko window. Peeko then asks Spotify for the
  song's lyrics the way its web player does, opening the web player out of sight for a few
  seconds about once an hour. Spotify doesn't allow this and may break it at any time; turning
  it off signs you out.
- **Focus streaks.** Finished Pomodoro sessions count up: the Pomodoro panel shows today's focus
  minutes and how many days in a row you've focused.
- **peeko:// links**, so scripts, Shortcuts and Raycast can drive the notch:
  `peeko://timer?minutes=10`, `peeko://focus`, `peeko://open/countdowns` (Now Playing, Timer,
  Stopwatch, Countdowns, Stats or Colour Picker) and
  `peeko://done?title=Build` (or `&ok=0` for "Build failed"), for example
  `make && open -g "peeko://done?title=Build"`. Web pages can open links too (after asking),
  so links can't open the camera, your copies, notes or calendar, change settings, or replace
  a timer that's running.
- A setting to turn off the song's colour glow (Settings › Now Playing).

### Performance
- Clicking anywhere no longer asks the app you clicked about its window. Peeko only does that
  once the pointer moves with the button held (to catch a document window dragged to the
  Tray), and stops if the window doesn't follow.
- The drag watcher ran 20 times a second all day; it now runs only while a mouse button is held.
- Live music bars stop listening while the notch is hidden for a full-screen app and while the
  display sleeps, and draw at no more than 30 frames a second.
- Calendar reloads when events change, after sleep and at midnight, instead of every minute.
- Pip looks at the pointer when it moves instead of checking twice a second.
- The media helper checks every minute, not every 5 seconds, while nothing plays.
- Download spinners animate without rebuilding their view every frame.

### Fixed
- A failed automatic update could delete the installed app if its first step failed; the old
  copy now always stays until the new one is in place.
- A coding assistant's answer could, in a rare race, reach the next request instead of the one
  you saw. Each request now has its own number for its whole life.
- The music bars' private sound device showed up in the speaker menu.
- Clipboard history cut clips at 20,000 characters, so picking a long one pasted only part of
  it. Clips up to 200,000 characters are now kept whole.

## [2.6.0] - 2026-11-26

**Perch is now Peeko.** Another Mac notch app is already called Perch, so this one has a name
of its own: Pip still peeks out beside the camera. Settings, permissions and saved files carry
over (the app's identity underneath is unchanged).

### Added
- **Dot Matrix theme.** Inspired by LED displays: pure black with a faint grid of unlit
  dots once the notch opens, the music bars as columns of lit dots, big numbers (timers,
  temperature, days left) drawn in dots, open views scanning in from the left, and precise
  motion with only a hint of settle. At rest it's still just the notch.
- Between lyric lines (and before the first), the lyrics strip shows the song and artist.
- Home widgets can be reordered by dragging in Settings › Home Page.
- **Weather works like a weather app.** Click a day in the week to see its hours (every three
  hours) and its rain chance, UV and sunrise and sunset; today shows how it feels now, with
  humidity, wind and the UV index. The rain alert moved under the temperature, where it fits.

### Performance
- A long lyric line now glides once to show its end, instead of crawling for the whole line,
  which kept SwiftUI redrawing the notch every frame. While music played with lyrics the main
  thread went from about half busy to about a fifth.

### Changed
- **Brutal, reworked.** Graphic rather than loud: black and white like a printed poster, with a
  crisp white outline, a solid offset plate instead of the coral shadow, and black keys with
  white edges whose labels carry the action's colour. The song's colour still fills the plate.
- **Several tabs or apps playing.** When two play at once, macOS reports whichever spoke last,
  so the notch used to flip between them. A different source now waits a moment before taking
  over; if the one showing keeps playing, the other goes in the switcher (a second tab of the
  same browser is named by what it plays) instead of the view jumping.
- Keep Awake turns itself off when the battery runs low on its own power.
- On a screen without a notch, Perch now floats as a pill by default, instead of drawing a
  notch that isn't there.
- Updates are checked against Perch's own GitHub releases (TheQuietGuy/Perch), never the
  original app's, and open the release to download.

### Removed
- The anonymous daily usage signal, which had nowhere to go in Perch.

## [2.5.1] - 2026-11-25

### Fixed
- **Long lyric lines were cut off.** The lyrics strip is a little wider, and a line that still
  doesn't fit slides left while it's sung, finishing about a second before the next line, with
  soft edges instead of "…".
- **A pause when opening the notch.** Perch looked for a camera every time Home opened, which
  walks every capture device on the main thread. It now looks once, when Mirror first opens.
- The AI usage refresh timer can now be coalesced with others by macOS.

## [2.5.0] - 2026-11-23

### Added
- **Colour Picker** (⌃⌥X). Pick a colour from anything on screen with the system magnifier;
  its hex is copied straight away. Recent colours stay in a row, and each copies as HEX, RGB,
  HSL or SwiftUI code. No permission needed.
- **Countdowns** (⌃⌥Y). Days left to exams, deadlines and trips, soonest first, as cards that
  turn orange in the last three days.
- **Lyrics in the notch.** When a song has timed lyrics, the line being sung hangs under the
  compact music view, in time with the song. Turn it off with Lyrics in Settings.
- **The song colours the notch.** While music plays, Black glows in the album's colour, Glass
  is tinted by it (Liquid Glass on macOS 26) with its lit edge in that colour, and Brutal's
  hard shadow takes it on.

### Changed
- **Six music bars that follow the real sound, on by default.** The bars measure what your Mac
  is playing in six bands, sub-bass (kick) to air (hi-hats), with a finer analysis window that
  tells the kick from the bass line. They also adjust to each song's
  loudness, so a loud track pumps with the beat instead of sitting at the top. macOS asks once
  for System Audio Recording; if you refuse, the bars go back to their own motion.

### Animation and efficiency
- Springs retuned to about 0.2 bounce on open (lively, never wobbly), no bounce on close, and
  a small pulse on hover. Open content now follows the shape a beat later with a soft blur.
- The grid's tiles pop in one after another when it opens.
- Lyrics redraw only at the moment each line starts, instead of five times a second.
- Pip checks in every 3 seconds while asleep instead of twice a second.
- Shadows are drawn once per shape group, and Glass's song glow comes from a hairline edge so
  the glass itself carries no shadow.
- Stats reads the battery every 20 seconds instead of every 2.

### Removed
- Unused code: an unfinished per-app EQ engine and a handful of properties nothing called.

### Fixed
- **Dragging a window into Files after allowing permission.** Two causes: every local build was
  ad-hoc signed, so macOS treated each rebuild as a new app and quietly dropped the
  Accessibility and Automation permission you'd given (Settings still showed it on); and the
  first "Allow Perch to control…" prompt was cut off by the script's 5-second deadline. Builds
  are now signed with one local certificate (`Perch Local Signing`), and Perch asks macOS for
  Automation permission first and waits for your answer, with a clear message if it's off.

## [2.4.0]

### Added
- **A Pip menu bar icon**: a tiny notch with Pip's eyes, tinted for light and dark menu bars,
  instead of the generic eyes symbol.
- **More in the menu bar menu**: the weather at a glance (click for the full view), Stats,
  and Show Pip.
- **Pip says welcome back**: it smiles when you return after being away, and in the morning.
- **Keep Awake keeps Pip awake too**: no dozing off while your Mac is kept awake.

### Added
- **Weather can use your location.** "Use My Location" in the Weather view (or Settings ›
  Home & Widgets › Weather). macOS asks once; the location is only used to fetch the forecast,
  and a reading is reused for an hour. A filled arrow beside the place name means Weather is
  following you; click the name to switch to a city.

## [2.3.0]

### Added
- **Customise Home.** Settings › Home & Widgets › Home Page: switch widgets on or off and
  reorder them (Now Playing & Live, Today, Weather, Timer, Shortcuts, AI Agent Usage). Home
  shows the first three that have something to show; Timer and Shortcuts share a column
  before anything is left out.
- **Weather, its own view.** In the grid and on ⌃⌥H: now, feels-like, humidity, wind and
  sunset, the next hours with the chance of rain, a rain warning, and the week with each day's
  range, laid out like Apple's Weather. The first time, it asks for your city right in the
  notch. A Weather widget for Home shows now and the next four hours.

### Changed
- **The black Dynamic Island look is the default**, as Mac users expect. Brutal and Glass are
  in Settings › Appearance.
- The grid is seven across, so all thirteen features still fit on one page.

## [2.2.0]

### Changed
- **One navigation bar everywhere.** Home, your shortcuts and whatever's open sit in the same
  bar on every view; the current one is highlighted and named ("Home", "Files", "Stats"), and
  a view opened from the grid joins the bar while open, with its name on the right. The
  separate back-button header for panels is gone, so anything is one click away.
- **The grid fits on one page.** Six across, every feature visible; no hidden second page.
- **Home's Today card.** The calendar card now always shows today's date and the weather,
  then your next event, so Home is useful before the calendar is connected.
- **Brutal buttons on Home.** Quick actions (timer presets, Connect) are flat colour blocks
  that press onto a coral shadow. The Brutal chip shadow is coral too: black vanished on the
  black notch.
- **Hide in full screen is on by default.**

### Added
- **Escape closes the notch** while the pointer is on it (not in Notes or Clipboard search,
  where Escape belongs to the text field). It never takes Escape from other apps otherwise.
- **Alerts wait while you read them.** An alert doesn't disappear while the pointer is over it.
- **VoiceOver hears alerts** as they appear.
- **Pip's ears answer the pointer**, so hovering or clicking them opens the notch like the notch.

## [2.1.0]

### Added
- **Stats opens like Files.** It's a shortcut beside Home from the start (four shortcuts now
  fit), and opens its own tab instead of only switching the notch readout. The switch for
  memory and CPU beside the camera is at the top of the tab.
- **Much more in Stats**, in two rows: CPU with user/system split, a two-minute history and a
  bar per core; memory with an app/wired/compressed bar and swap; GPU use with history; network
  speed with history and your local IP; battery level, time left, health, cycle count, power
  draw, temperature and charger wattage; free disk; load average; the busiest apps; uptime and
  how warm the Mac is. Everything is read on this Mac, only while the tab is open.
- **Clipboard size.** Keep the last 20, 50 or 100 copies (Settings › Home & Widgets).

### Changed
- Pip's eyes are a little bigger, and they only move when the pointer really does, so a
  still Mac isn't woken twice a second.

## [2.0.0] - Perch

### Added
- **Pip.** The resting notch grows two small ears with eyes in them. Pip blinks, follows the
  pointer, widens its eyes on hover, smiles after something finishes, and sleeps at night or
  when you're away. Settings › Appearance › Pip on the notch.
- **New name and icon.** The app is now Perch, with its own bundle ID, so it runs beside
  Dynamic Ledge without sharing settings or sockets.

### Changed
- Brutal is the default theme.

### Added (fork, earlier)
- **Brutal theme.** Settings › Appearance: a neo-brutalist look. Once the notch opens it gets a
  thick lemon edge and a hard coral shadow, quick-action buttons press down onto their shadow
  like real keys, and it snaps open without wobbling. At rest it's still just the notch.
- **Hide when an app is full screen.** Settings › General › Privacy & Focus.
- **Hide from screenshots and screen sharing.** Settings › General › Privacy & Focus.
- **Headphone battery.** Settings › Activities & Alerts › Headphones: AirPods and other Bluetooth
  headphones connecting, with their battery level.
- **Weather.** Settings › Home & Widgets › Weather: the temperature and conditions for a city you
  type, at the top of Home, from Open-Meteo.

### Changed (fork)
- Update checks are off by default and anonymous usage counting is disabled, so this fork never
  replaces itself with the original app or counts towards its numbers.

## [1.5.0] - 2026-11-09

### Added
- **Stats and AI usage in Home.** While they're on, they join Home's live section with calls and
  music. Two share the section, half each, and clicking one opens it.
- **Switch between live activities.** With more than one going on, an opened activity shows the
  others as small circles beside the camera. Click one to go to it.
- **Close when answered in Claude Code.** A switch in Settings › General › Coding Assistants
  for the check that closes a request in the notch once it's answered in Claude Code's own
  window. It's on unless you switch it off; off, nothing is read from Claude Code's sessions.
- **Home from an approval.** The back button on a coding assistant's request opens Home and
  leaves the request waiting. It comes back when the notch closes, or goes away if you answer it
  in the assistant.
- **Pill for other screens.** Pick **Pill** in Settings › Appearance and external displays (and
  Macs without a notch) show a floating pill just below the top edge, like the Dynamic Island,
  instead of a notch. A MacBook's own notch always stays a notch.
- **AI Agent Usage.** See how much of Codex's and Antigravity's limits you've used and when they
  reset, in Home or its own panel. It's off until you turn it on in Settings ›
  General › Coding Assistants. While it's on, the lowest limit left shows beside the camera when
  nothing else is playing or running; click it for the details. Its launcher tile turns it off
  and on again, like Stats, and off it stops checking. Codex checks your limits with OpenAI using
  its own sign-in; Antigravity's are read on this Mac. Dynamic Ledge sends nothing itself and
  needs no API keys.
- **Choose where sound plays.** A button in the open music view switches between your Mac's
  speakers, AirPods and other headphones, and displays with speakers.
- **Convert images in the Tray.** Right-click an image and pick **Convert to** for a PNG, JPEG,
  HEIC, TIFF or GIF copy, saved next to the original and added to the Tray. The original isn't
  touched.
- **Zip and Merge PDF in the Tray.** Buttons beside the Tray put everything in it into one .zip,
  or its PDFs and images into one PDF, saved next to the first file and added to the Tray.
  Right-click a file to compress just that one.
- **"Done" alert for coding assistants.** When Claude Code, Codex or Cursor finishes, the notch
  says so, with the project's name. Turn it off in Settings › General › Coding Assistants, which
  also takes its hook back out of the tool's settings.
- **Install updates automatically.** An optional switch in Software Update installs a verified
  new version when the daily check finds one, then relaunches. Off by default. It waits while a
  timer or stopwatch runs, a call is on, or a coding assistant is waiting for your answer.
- **Text from images.** Copy a screenshot or picture and its text shows up in Clipboard, ready to
  paste. The text is read on your Mac and the image isn't kept. Turn it on in Settings › Home &
  Widgets › Text from images; it's off until you do.
- **Live music bars.** The bars beside the camera move with what's actually playing. Turn on Live
  music bars in Settings › General › Now Playing; macOS asks once to let Dynamic Ledge hear your
  Mac's sound. It's only measured to move the bars, never recorded or sent. Needs macOS 14.2.
- **Choose how the notch moves.** Settings › Appearance › Motion: Springy for more bounce,
  Calm for no bounce at all, or Standard as before.
- **Update count.** The anonymous daily count also says once when a Mac moves to a new version,
  and which version it came from, so I can see how many people update. It now also includes the
  kind of Mac (its model code, like "Mac14,2"), whether an update was installed automatically or
  clicked, which step failed if an update didn't install, and, once, if the app didn't quit
  properly last time. No crash logs or anything else is sent.

### Fixed
- An approval answered in Claude Code's own window now leaves the notch straight away, instead
  of staying there until it timed out. Claude's questions and plans, which have their own choices,
  stay in Claude Code instead of showing Allow and Deny in the notch.
- With nothing going on, the notch stays exactly the size of your Mac's notch at every size, even
  with Show when idle on or Settings › Appearance open. It no longer pokes out at the sides.
- Approvals from the notch keep working right after an update, without restarting Dynamic Ledge.
- Zip, Merge PDF and Convert to work for files in places that can't be written, like a mounted disk image: the result goes to Downloads.
- Clicking Zip or Merge PDF twice no longer makes two copies.
- Converted images are named like Finder copies ("Photo 2.jpg").
- AI Agent Usage stops checking when Dynamic Ledge stops its services.

### Changed
- **Moves like the Dynamic Island.** Opening springs out quickly with a small overshoot and the
  content grows and bounces with it; closing settles back without a bounce. Content swaps
  faster with a lighter blur, hovering lifts the notch and what's in it by 5 %, and open views
  have rounder, smoother corners. Glass now moves the same way and no longer stutters as it
  starts to open, closing draws the content back into the notch instead of blinking it out,
  and Springy bounces without wobbling.
- **Two activities at once.** The second one's bubble is as tall as the notch and hangs from
  the top edge with the same rounded corners (a circle beside the floating pill), and it slides
  out of the notch's side like the Dynamic Island's instead of popping out of its middle.
  Hovering it now opens that activity; before, it opened the first one.
- **Slimmer music.** While music plays, the artwork and bars sit closer to the camera, and the
  open player has the Dynamic Island's proportions.
- Coding-assistant requests show Allow and Deny as white and grey buttons stacked on the right,
  with the request beside them.
- AI Agent Usage covers Codex and Antigravity. Claude Code keeps its limits only on Anthropic's
  servers, which would mean using your Claude sign-in, so it isn't listed.
- **Settings looks like System Settings.** A sidebar with search, back and forward buttons, the
  page title in the toolbar, and coloured icons inside each page. Now Playing, Coding Assistants,
  About and Software Update open from General. The pictures in Appearance now show the real
  notch shape, and the Glass one shows its smoked, frosted look.
- Calendar has larger dates and a scrollable list of events. In the elongated Home, swipe the
  date strip to move through the month.
- The elongated Home fits your display's size and scaling, keeping controls readable.
- No scroll bars in the notch, even with a mouse connected. They covered the widgets and
  squeezed the timer's wheels. The elongated Home settles on a widget as you scroll and fades
  out at its edges instead of cutting widgets off.
- The elongated calendar and timer move like Apple's pickers: the day or number in the middle is
  largest and brightest, and the ones either side shrink and fade smoothly as you scroll. Scroll
  the days to choose one, or click a day to glide it to the middle.
- The installer disk is named after its version ("Dynamic Ledge 1.5.0 Installer"), so it isn't
  mistaken for the app in Finder's sidebar and two open disks don't end up with the same name.
- Opening the installer shows an arrow from Dynamic Ledge to Applications, with a line saying to
  drag it across.
- A shorter README, with step-by-step install, update and uninstall guides and a clear privacy
  and permissions section.

## [1.4.3] - 2026-11-02

### Fixed
- Dragging a file from the Tray into Finder keeps its name, and dropping it into apps like
  WhatsApp or Mail works.
- Right-click a Tray item and choose **Copy** to paste the file into another app, as with Finder's
  Copy.

## [1.4.2] - 2026-10-31

### Added
- **Glass theme.** Pick **Glass** in Settings › Appearance for a smoked-glass notch: black around
  the camera, easing into frosted glass along the bottom edge, which catches the light. It moves
  with softer, springier motion, and a slider sets how dark the glass stays. Black stays the
  default.
- **Download progress.** While Safari, Chrome or another browser downloads into your Downloads
  folder, the notch shows how far along it is. Open it to see the file, how much is left and
  roughly how long, with buttons to show it in Finder or stop it. Part of the Finished downloads
  setting.
- **Approve coding assistants from the notch.** Claude Code, Codex, Copilot CLI, Antigravity and
  Cursor each have a switch in Settings › Activities. When one wants to run a command or change a
  file, the notch shows what it wants to do, with Allow and Deny. Close it, or leave it for two
  minutes, and the assistant asks in its own window as usual. Claude Code, Codex and Copilot CLI
  only ask the notch when they would ask you anyway; Antigravity and Cursor ask before every
  terminal command. Switching one on adds a hook to its settings file, and switching it off takes
  it out again. Codex asks you to review new hooks once (/hooks). Long commands and file changes
  make the notch a little taller, and you can scroll through and select the whole request. The
  hook only trusts answers from the same copy of Dynamic Ledge, so right after an update,
  approvals go to the assistant's own window until Dynamic Ledge restarts.
- **Scrolling titles.** Long song and video titles scroll in the open music view while they play,
  so you can read the whole name. They stay still when paused or with Reduce Motion on.
- **Anonymous usage count.** Once a day the app sends TelemetryDeck a random, hashed ID with the
  app and macOS versions, so I can see how many Macs use it. Nothing about you or what you do is
  sent.

### Changed
- **Signed with Dynamic Ledge's own certificate.** macOS now keeps Accessibility, Camera, Calendar
  and other permissions when the app updates. Because of the switch, this one update may ask you
  to allow them once more.
- **The update button.** A new version shows as an **Update** pill when you open the notch, then
  shrinks to a round download button beside the grid. Point at it to see the label again.
- Smoother opening and closing: the notch's shape is now drawn by the graphics card instead of
  being redrawn on the CPU for every frame.

### Removed
- The "Connected" alert for AirPods and other headphones. macOS already shows it at the top of
  the screen, so the notch was repeating it.

### Fixed
- The notch no longer freezes while macOS asks for access to your Downloads folder.
- Turning on an assistant keeps its settings file as a link when it is one (for example into a
  dotfiles folder), and keeps the file's permissions.

## [1.4.1] - 2026-10-30

### Added
- **A new Home.** Up to three sections side by side. Whatever's live comes first: a call or the
  microphone, and music, each with its own buttons (Hang Up, mute, play). When two are on, they
  share the section. Click one to open its full view again. A running timer or stopwatch sits at
  the top of the Timer section, above the quick-start buttons.
- **Lyrics.** Songs with timed lyrics show the line being sung, in the music view and on Home.
  Lyrics come from lrclib.net, which is sent only the song's name, artist, album and length.
  Songs without them look as before. Turn them off in Settings › Activities.
- **Search and pin in Clipboard.** Search your clips as you type, and press Return to copy the
  first match. Pin a clip to keep it at the front and after you quit (up to 20). Clearing the
  history leaves pinned clips.
- **Pinned files in the Tray.** Pin a file to keep it in the Tray after you quit. A pinned file
  that's renamed or moved is still found. Clearing the Tray leaves pinned files.
- **Choose which apps show music.** In Settings › Activities, pick **Only these apps** and tick
  the ones you want, like Spotify. Anything else playing, such as a video in your browser, stays
  out of the notch. Apps join the list once they play something, or add one yourself.

### Fixed
- Hang Up works with WhatsApp's Leave call button as well as End call, and the call view closes
  as soon as you hang up.
- WhatsApp holding on to the microphone after a call, or while you record a voice note, no longer
  shows as a call (once Dynamic Ledge has Accessibility access; without it, WhatsApp mic use still
  shows as a call, as before).

## [1.4.0] - 2026-10-27

**Dynamic Notch is now Dynamic Ledge.** Same app, new name. Updating from Dynamic Notch keeps all
your settings, and the app renames itself in your Applications folder the first time it opens.
With Homebrew, it's now `brew install --cask shandilyaswagat/tap/dynamic-ledge`; existing installs
move across on their own.

### Added
- **Your own shortcuts.** Beside Home at the top left of the open notch, keep up to three
  shortcuts to the features you use most. They start as Files and Clipboard. To change them, open
  the grid and hold any feature, then click features to add or remove them and click Done. The
  shortcuts themselves stay put: holding or dragging them does nothing. A shortcut for
  something you've switched off in Settings is hidden until you switch it back on, and the Files
  shortcut shows how many files are in the Tray.
- **Elongated layout.** Pick it in Settings › Appearance and Home stretches across the top of the
  screen, with everything in one long row you can scroll sideways:
  - Music with a handle you can drag to any point in the song.
  - Mirror: click the circle to see yourself right there.
  - Calendar: tap a day in the strip to see its events, and join Meet, Zoom, Teams or Webex calls
    with one click.
  - Notes you can format, right in the row.
  - A timer with hour, minute and second wheels, plus 1 and 5 minute buttons.
  - A to-do list: type a task, press Return, tick it off. It's kept on your Mac.
  Tray and Clipboard go wide too.
- **On the Lock Screen.** Turn on Show on Lock Screen in Settings › General and, while your Mac
  is locked, the notch keeps showing a running timer, your music or charging beside the camera,
  just as it looks when you're logged in. It's off until you turn it on, since anyone at your Mac
  can see it.
- **Update button.** When a new version is out, a blue Update button appears at the top right of
  the open notch, next to the grid and Settings. One click installs it and relaunches.
- **Hang up from the notch.** On a Zoom, Teams, Webex or WhatsApp call, the call view has a red
  button that ends the call (Zoom asks you to confirm). The first time, macOS asks to let Dynamic
  Ledge use Accessibility. Click the app's icon to jump to the call window instead.
- **Click any date in the Calendar.** In the Calendar's month, click a day to see its events;
  click today or the same day again to go back to what's coming up.
- **Turn the camera off in Mirror.** A button in Mirror turns the camera preview off and back on.
- **A first look.** The very first time you open Dynamic Ledge, Home opens for a few seconds so
  you can see it's running.

### Changed
- **Free software.** Dynamic Ledge is now licensed under the GNU General Public License, version 3
  or later: you can use, study, share and change it, and changed versions you share stay free too.
- **A new app icon:** a friendly little cloud on a soft purple tile.
- **A roomier Tray:** more space between files, and the remove button sits clear of the top edge.
- **Stats uses even less.** With the notch closed it reads just memory and CPU, and it stops
  reading while your display is asleep.

### Fixed
- With Open on Hover, hovering over Stats now opens Stats instead of Home.
- Home no longer spills past its edges when music is playing; the Focus button drops its label
  when there isn't room.
- macOS asks for Accessibility access at most once each time the app starts, not on every try.
- Voice Control and other assistive tools can open Home even while the notch is tucked away.
- Holding or dragging anything on the open notch no longer brings up the Tray drop view.
- An activity's name at the top left ("Microphone", for example) no longer runs under the camera;
  it shortens to "Mic", or just the back arrow, when there isn't room.
- In Clipboard, the delete button sits inside the card's footer instead of hanging off its corner.

## [1.3.5] - 2026-10-27

### Fixed
- Dynamic Notch no longer quits right after you allow Reminders access, and the notch reopens on
  your list once you do.
- Reminders notices access you turn on in System Settings, and shows tomorrow's to-dos after
  midnight without waiting for a change.
- The Tray preview in the drop view shows your four newest files, not the four oldest.
- A long list of Shortcuts can no longer leave the list stuck loading.
- A live stream reporting a nonsense length can no longer crash the music time display.

## [1.3.4] - 2026-10-26

### Added
- **Stats.** Click the new Stats tile in the grid (or press ⌃⌥P, or use Settings › Home) and your
  memory and CPU show beside the camera whenever nothing else is going on, turning yellow and
  then red as your Mac gets busy. Click the tile again to turn it off. Click the numbers in the
  notch to see memory, CPU, free disk space and network speed. Everything is read on your Mac and
  never leaves it.
- **Format your notes.** Notes has a colour dot and A, B, I and U at the bottom: bigger text, bold,
  italic, underline and colours. Formatting is kept across launches.

### Changed
- The grid shows five tiles to a row and scrolls to more pages, with dots on the right.
- Dragging files to the notch looks cleaner: a dashed blue Files Tray on the left, with the files
  already in it peeking out, and a solid blue AirDrop on the right.

## [1.3.3] - 2026-10-25

### Changed
- **A real notch on every screen.** Screens without a notch, like an external monitor, now get a
  notch at the top centre instead of a floating island. It stays out of sight until something's
  going on, like music, a timer or a call.
- **Rest your pointer to bring it out.** On a screen without a notch, rest your pointer at the top
  centre for a moment (the same delay as hover, 0.4 seconds by default) and the notch slides down.
  Click it to open Home, or with Hover on it opens by itself. Move away and it slides back up, and
  the menu bar underneath keeps working until then.
- **Smoother animations.** Opening has a little give, like the iPhone's island, and what's inside
  now grows out of the notch instead of popping in. Closing slides the notch smoothly back into
  the edge with crisp outlines, and switching between Home, Tray and Clipboard is a soft
  crossfade.
- The floating pill style is gone, along with its position settings, so Settings › Appearance is
  simpler. If you were using it, you'll see the notch style instead.

## [1.3.2] - 2026-10-25

### Fixed
- Connecting Calendar or Reminders could look like it did nothing: you clicked Allow, and the notch
  still asked you to connect. It now shows your calendar and to-dos as soon as you allow access.
- Everything you open from the notch (Home, Tray, Clipboard, Calendar and the rest) now sits evenly
  inside it, instead of crowding up against the top.
- The empty Tray had a stray line about a browser. It now says files stay until you quit and your
  originals aren't touched.

## [1.3.1] - 2026-10-25

You can install this from Settings › About › Install and Relaunch. If your button says Download
instead, grab this version by hand once and drag it into Applications. From then on, updates
install right from Settings, and each one is checked before it's installed.

### Fixed
- When a copy of the app can't update itself (for example a build you made yourself), the update
  button now says Download instead of Install and Relaunch, since it opens the download page.

## [1.3.0] - 2026-10-25

### Added
- **Several apps playing at once.** When a second app starts playing music or video while the
  first keeps going, the music view shows a button for each so you can switch between them.
- **Click or hover.** Settings › General has a simple choice for how the notch opens: click it,
  or just rest the pointer on it. With Hover, you can also pick how quickly it opens (0.1 to 0.5
  seconds). If you had "Expand on hover" on, you're already set to Hover.
- **Drop whole windows into Tray.** Drag a saved Pages, Numbers, Keynote, TextEdit, Safari or
  Chrome window by its title bar onto the notch and it lands in Tray. macOS asks for
  Accessibility access the first time, and some apps ask for Automation access too.
- **Choose your screen.** Settings › General › Display lists your screens by name, plus All
  displays. With All displays, music, timers and alerts show on every screen, and whatever you
  open appears on the screen you're using.
- **Links in Tray.** Drop a web link onto Tray and it's kept as a shortcut you can drag out later.

### Changed
- **A nicer island on other screens.** On displays without a notch, the floating island is now a
  rounded rectangle in a very dark grey, so it stands out on bright wallpapers. The notch on your
  MacBook stays pure black.
- **Safer updates.** Every update is signed, and the app checks that signature before installing
  anything, so a tampered download can't sneak in.
- **Tray is now a scratch space.** It holds up to 30 items and empties when the app quits. Your
  original files are never touched.
- The timer row in Home is tidier: "Timer ›" opens the full timer, and 5m, 10m, 15m and Focus
  start one straight away. The Calendar and Shortcuts rows match it.
- The Calendar panel looks like Apple's Calendar widget: the month name in red, a dot under days
  with events, and Up Next with each event's calendar colour. Click an event to open it in
  Calendar. It now shows the whole coming week, including all-day events.
- The back arrow is a plain chevron that highlights under the pointer, like macOS toolbars.
- The feature grid has more room: taller tiles, lighter type and a small coloured dot for what's
  on right now.
- The notch stays on your MacBook's screen again by default instead of following the pointer to
  other displays. Choose Follow the pointer in Settings › General if you want that.

### Fixed
- Connecting Calendar, Reminders or the camera could seem to do nothing, because the permission
  dialog didn't always appear while the app sat in the background. The app now comes forward to
  ask, and if macOS already has an answer on file it opens the right switch in System Settings.
- If Calendar access was off, the Calendar row disappeared from Home with no way to turn it on.
  It now stays, with an Allow Access button. "Add Events Only" access is explained too.
- After connecting Calendar, nothing showed up on a day with no more events. The Calendar row now
  always shows once connected, and the notch opens on your calendar right after you allow access.
- Dropping several files at once, or one after another, now adds every file to Tray, and
  documents from Pages and other apps drop in properly.
- Dragging a browser or editor window no longer drops the app itself into Tray by mistake.
- Hover didn't open the pill while it was showing on its own (Show when idle, or while trying
  sizes in Settings › Appearance). It now opens at every size, and the whole hover puff around
  the notch counts, not just the camera housing.
- Very long song titles or huge album art from a music app can no longer slow the app down.

## [1.2.0] - 2026-10-24

### Added
- **Everything in one grid.** The grid button at the top right shows every feature as a tile,
  each with a keyboard shortcut (⌃⌥ + a letter, like ⌃⌥R for the timer).
- **Clipboard.** A tab with the last 20 things you copied. Click one to copy it again. Passwords
  from password managers are skipped, and the history is never saved to disk.
- **Scratchpad.** A quick notes pad in the grid. It saves as you type and stays open while you
  write. Press Escape or click outside to close it.
- **A new Timer panel.** Pick Timer, Pomodoro or Stopwatch, slide the ruler to any length and
  press Start. Open it from the timer icon or the ••• button in Home.
- **Pomodoro.** Tap Focus in Home for a 25 minute session. When it ends, the notch offers a
  5 minute break, then the next session. You can change both lengths in Settings.
- **Stopwatch.** Counts up next to the camera, with pause and reset.
- **Calendar panel.** Click your next event in Home to see this month and what's coming up.
- **Reminders.** Today's to-dos from the Reminders app. Click the circle to tick one off.
- **Mute your mic during calls.** A mute button in the call view that works for every app.
- **Keep Awake.** A tile in the grid that stops your Mac from sleeping.
- **Finished downloads.** Turn it on in Settings › Home and the notch tells you when a file lands
  in Downloads. Click to show it in Finder or drag it straight out.
- **Gestures.** Swipe sideways on the music to skip songs, pull down on the notch to open it and
  push up to close it.
- **Second screens.** The notch follows your pointer to other displays, where it shows as a
  floating island.
- **Updates inside the app.** Once a day it checks GitHub for a new version and can install it
  for you. You can turn this off in Settings › About.
- **Homebrew.** Install with `brew install --cask shandilyaswagat/tap/dynamic-notch`.
- The first-launch hello greets you by your first name, with a waving hand.

### Changed
- Only Home, Tray and Clipboard sit in the tab bar; everything else is in the grid, so the top
  right has just the grid and Settings.
- A running timer looks like the iPhone's: pause and cancel on the left, the time on the right.
  Every kind of timer uses the same orange.
- The quick timers in Home are now 5, 10 and 15 minutes, plus Focus and ••• for anything else.
- The battery is gone from the top of Home, since it's already in your menu bar.

### Fixed
- While music (or a timer, call or stopwatch) was open, there was no way back to Home and the
  other features. Every open activity now has a back arrow at the top left.
- After a while (sooner if you connect headphones or join calls often) the app could get stuck
  using a full CPU core and stop responding, including the menu bar icon.

## [1.1.0] - 2026-10-21

### Added
- **File Tray.** Drag files onto the notch and drop them on Tray to keep them handy. Drag them
  back out whenever you need them, double-click to open, right-click for more.
- **Mirror.** A quick camera preview in the notch so you can check how you look before a call.
  The camera only turns on while you're looking at it.
- **Calendar.** Your next event shows up in Home, and the notch gives you a heads up 5 minutes
  before it starts.
- **Shortcuts.** Pin up to 4 of your shortcuts to Home and run them with one click.
- **Volume and brightness.** The notch shows the level when you change them.
- **Battery level** in Home.
- **Hover to open.** With "Expand on hover" on, resting on the notch opens Home.
- Home now has tabs (Home, Tray, Mirror) and a new layout: wider and shorter, with your music on
  the left and everything else next to it.
- A new Home tab in Settings to turn each of these on or off.

### Changed
- Dropping files on the notch now gives you two choices: Tray or AirDrop.
- The app asks for camera access only when you open Mirror, and calendar access only when you
  click Connect.

## [1.0.0] - 2026-10-21

### Added
- First release. The notch grows to show music, timers, calls, charging, low battery,
  headphones and AirDrop.
- Small, Medium and Large sizes, plus width and thickness fine-tuning.
- Pitch black look so the extension blends into the notch.
- Optional floating pill style.
- Menu bar icon, Settings window, open at login.

[1.5.0]: https://github.com/shandilyaswagat/dynamic_ledge/releases/tag/v1.5.0
[1.4.3]: https://github.com/shandilyaswagat/dynamic_ledge/releases/tag/v1.4.3
[1.4.2]: https://github.com/shandilyaswagat/dynamic_ledge/releases/tag/v1.4.2
[1.4.1]: https://github.com/shandilyaswagat/dynamic_ledge/releases/tag/v1.4.1
[1.4.0]: https://github.com/shandilyaswagat/dynamic_ledge/releases/tag/v1.4.0
[1.3.5]: https://github.com/shandilyaswagat/dynamic_ledge/releases/tag/v1.3.5
[1.3.4]: https://github.com/shandilyaswagat/dynamic_ledge/releases/tag/v1.3.4
[1.3.3]: https://github.com/shandilyaswagat/dynamic_ledge/releases/tag/v1.3.3
[1.3.2]: https://github.com/shandilyaswagat/dynamic_ledge/releases/tag/v1.3.2
[1.3.1]: https://github.com/shandilyaswagat/dynamic_ledge/releases/tag/v1.3.1
[1.3.0]: https://github.com/shandilyaswagat/dynamic_ledge/releases/tag/v1.3.0
[1.2.0]: https://github.com/shandilyaswagat/dynamic_ledge/releases/tag/v1.2.0
[1.1.0]: https://github.com/shandilyaswagat/dynamic_ledge/releases/tag/v1.1.0
[1.0.0]: https://github.com/shandilyaswagat/dynamic_ledge/releases/tag/v1.0.0
