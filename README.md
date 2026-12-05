# macOS in Roblox (coolui)

A Lithora-style loader UI for Roblox executors: a shop screen with an HD Admin
rank viewer, and a "Load macOS" button that boots into a macOS Tahoe-style lock
screen with Liquid Glass, then a desktop:

- a menu bar with the Apple menu (About This Mac, System Settings, Sleep,
  Restart, Shut Down, Lock Screen, Log Out) and per-app menus
- Sleep hides macOS so you can play the game; "Wake macOS" at the top of the
  screen brings it back to the lock screen. Its "Keep apps running" option
  keeps the music playing while it's asleep
- Restart and Shut Down ask first (60-second countdown, like a Mac) and can
  reopen your windows afterwards, even after Shut Down
- a startup screen (Apple logo, progress bar and the startup chime) on Restart
  and the first time macOS starts; System Settings > General can show it every
  time. Logging in plays the Mac's log-in sound
- Redownload (System Settings > General): restarts into the startup screen,
  downloads the music, sounds and clock font again and remakes every glass
  image, saying which file it's on ("Downloading music 1/2 ·
  loadingsuccess.mp3"). A downloaded file is only replaced once its new copy
  has arrived, so a failed download never leaves you without it
- Light and Dark appearance (System Settings > Appearance)
- Spotlight (the menu bar's magnifier or Ctrl+Space): a dark Liquid Glass
  "Search or Ask" bar with a glowing cursor that finds apps, settings,
  actions, files in the workspace, and works out sums
- Ask: with your own Claude API key (System Settings > Ask), Spotlight sends
  your question to Claude Opus 5.5. While it works, the bar turns into a
  "Working" pill with a spinning ring of dots that soon names what you asked
  about, and a rainbow glow runs around the screen's edges. The answer and the
  bar then become one card (headings, lists, the sites it searched) with a
  ripple of light spreading through it, and you can ask follow-ups from its
  bottom row. Claude can search the web and use the desktop: open apps,
  arrange windows, read, write and open files in the workspace, make folders
  and move, rename, duplicate or trash files (Empty Trash still asks you),
  play music and switch Music's style, look up the weather anywhere (or where
  you are, if Weather may use your location), check the battery of your PC and your
  wireless devices (headphones, mice, keyboards), download YouTube videos into
  the YouTube app's Downloads, add or remove widgets, read the game's chat,
  and change settings, including **Hide Roblox's buttons**, Listening Images
  and YouTube's picture size (Sleep, Restart and Shut Down still ask you
  first). In Lyric Studio it can open songs, add a Roblox sound by its id,
  clean up lyrics (or undo that, or revert), find covers for you to pick, or
  save one you name straight away, like a YouTube video's thumbnail ("use the
  thumbnail of this video as the cover"). Some things only happen after a
  permission prompt like macOS's, each showing exactly what will happen, with
  **Don't Allow** / **Allow** (Return can't allow it; only a click can):
  - running code in Terminal (*"Ask" would like to run code in Terminal.*,
    with why and the exact code),
  - Auto-Sync (*"Ask" would like to use your Groq account.*: it uses your Groq
    key; the prompt shows the song's length and how much of Groq's free
    limits Auto-Sync has used: 2 hours of audio an hour and 8 a day, plus the
    requests Groq says are left today). Groq's free plan never bills (past a
    limit it just says no until it resets); a paid plan is billed for all of
    it. System Settings > Ask > **Auto-Sync without asking when it's free**
    (off unless you switch it on) lets ones that fit in the free limits go
    ahead without the prompt. Ask can switch that prompt back on by itself,
    but turning it off needs your OK in a prompt whose Allow only works after
    5 seconds,
  - sending a chat message (*"Ask" would like to send a message in Chat.*,
    with the exact text and where it goes).

  Code that touches your keys is refused before it's even asked, and Ask's
  file tools can't read your Claude, Groq or GitHub keys. While Ask waits for
  you in Lyric Studio (picking a cover, confirming Revert or Upload), its pill
  says what it's waiting for; after 3 minutes it stops waiting and leaves the
  panel open. Ask
  has its own sounds: one when you send a question, one when Claude starts
  working on it (searching or using the desktop), and one when the answer comes
- Wi-Fi and battery menus in Liquid Glass. With the PC helper running (see
  below) they show your PC's real battery (level, charging, time left; none
  on a desktop PC, like a desktop Mac) and network (the Wi-Fi network's name
  and signal, or Ethernet). Without it the "network" is the game you're in,
  its signal bars follow your ping, and the battery shows as unknown (Roblox
  can't read it)
- a Liquid Glass Dock; over the live 3D scene the glass is redrawn as the
  camera moves
- windows you can drag, stretch by their edges and corners, zoom, minimize to
  the Dock and close; their red, yellow and green buttons stretch like jelly
  when you pull on them
- Mission Control: **F3** or **Ctrl+Up** (or "Mission Control" in Spotlight,
  or asking Ask) shows every open window at once, shrunk and spread out over
  the dimmed desktop, each with its app's icon and name under it (its title
  when you point at it). Minimized windows show too, shaded. Click one to
  bring it to the front (a minimized one comes back from the Dock); click
  anywhere else, or press Esc or F3 again, to go back
- Finder (browses the executor's workspace folder), Notes, Chat, Terminal
  (shell commands plus Luau), Music, YouTube, Safari, Timer, System Settings
  and Preview
- a desktop with icons: it shows the `Desktop` folder in the workspace, down
  the right side of the screen. Right-click the desktop for **New Folder** and
  **New Text File** (named in place, like on a Mac), or an icon for Open,
  Rename, Duplicate, Copy Path and Move to Trash. Double-click opens (text
  files in Notes, pictures in Preview, songs in Music); drag icons around (where
  you put each one is remembered), onto a folder to put them inside, or onto
  the Trash. Finder does the same with right-clicks and its New Folder button,
  and the File menu has them all
- widgets on the desktop, in Liquid Glass with the glass's bending rim at
  their borders (rendered once on the wallpaper, drawn live over the 3D scene):
  - **Clock**: an analog dial with a sweeping second hand; the medium one adds
    the day, the time and the date.
  - **Batteries**: rings showing the charge of your PC's battery and your
    wireless devices: headphones, mice, keyboards and controllers, over
    Bluetooth or a USB receiver like Logitech's LIGHTSPEED (one device shows
    its name, charge and hours left). Needs the PC helper (see below).
    Click it for System Settings > Battery.

  Right-click the desktop for **Edit Widgets…**: a gallery to add Clock or
  Batteries, small or medium, with a − on each widget to remove it. Drag a
  widget to move it (where it is is remembered), or right-click it for Small,
  Medium and Remove Widget. To begin with there's a Clock and Batteries in the
  top left
- a real Trash: Move to Trash puts things in `coolui_assets/Trash` and
  remembers where they came from. In Finder's Trash, right-click for **Put
  Back** or **Delete Immediately**, or press Empty (also File > Empty Trash)
- Safari: a real web browser. The PC helper runs Microsoft Edge or Google
  Chrome hidden on your PC and the window shows its page: click, scroll and
  type on it like a browser, with back, forward, reload and an address bar
  that takes a link or a search (DuckDuckGo). Ask can open a page in it
- System Settings > Roblox > **Hide Roblox's buttons** hides Roblox's menu,
  chat and voice buttons in the top-left corner while macOS is up, so the menu
  bar starts at the edge. Only the buttons go: Esc still opens Roblox's menu
  (Leave, Respawn) even if macOS stops responding, and the buttons come back
  when you turn it off, while macOS sleeps and when it shuts down
- Chat: the game's own chat in a window (Roblox's chat window stays hidden):
  the server channel, Roblox's Global chat (everyone playing the game, in any
  server) when Roblox has it on, team chat when the game has teams, and
  private whispers. Type "/w name message" with a username or a display name, or pick
  someone from the + list. It goes through Roblox's chat, so its filter and
  rules apply; whispers you get while Chat is in the background show a
  banner. Some games turn typing in chat off, and Chat says so
- Music: a library built from folders. `coolui_music/` is the library, every
  folder in it is a category (lofi, fun and dance come from this repo), and
  categories can hold more categories. Each one can have an `info.json` with
  its title, picture and description (see "The music library" below). The
  sidebar shows the tree, each category has a page with its cover, Play,
  Shuffle and its songs, and changes to the folders show up by themselves.
  Every start and Restart checks this repo's `music/` folder and downloads
  new songs and categories, with a banner saying what arrived. The lyrics
  button (top right) shows a song's lyrics, lit line by line as they're sung;
  click a line to jump there. Lyric Studio (see below) makes the lyrics and
  adds songs to your own Music. Ask can play a song or a whole category
  ("play some lofi")
- Music's style switch (top right) picks how Music looks:
  - **macOS**: the Music app above.
  - **Masters**: the [Masters](https://github.com/DanielNov2014/Masters-client-sided)
    player, inside the Music window. It starts the first time you pick it
    (downloading itself into the workspace if it isn't there yet) and stays
    loaded for the rest of the server, paused while Music is closed. Your
    songs show up in it as Discovery rows and stations, one per category, and
    play with their covers and lyrics. Settings › Extras › **Public music**
    turns Roblox's catalogue (For You, Explore, search, stations) on or off.
    If Masters was already started from its own loader in that server, Music
    can't take it over; rejoin and open it from Music.
  - **Masters lyrics**: the macOS Music app, with Masters' lyrics view: lines
    that light up with Masters' easing, three-dot breaks that fill up, and a
    background made from the cover whose glow and grain follow the music
- Timer: a countdown with a ring that empties as it runs (it chimes and shows
  a banner when it's done) and a stopwatch with laps. Ask can start timers
- Weather: search for any city and keep it in the sidebar, or let it use your
  location (it asks first, like macOS: *"Weather" would like to use your
  current location.*; it then works out your town from your internet address
  through ipwho.is, and never asks again once you've said Don't Allow, though
  **Use My Location** asks again). Each place shows its temperature, sky and
  today's high and low over a sky that follows the weather and the time of
  day, then the next 24 hours, 10 days with their range bars and chance of
  rain, and tiles for feels-like, UV, wind, humidity, rain, visibility,
  pressure, sunrise and sunset and air quality. °C or °F (it guesses from your
  country until you pick). Forecasts come from Open-Meteo, which needs no key
- YouTube: search, Home, Shorts, Live and Downloads tabs, and real playback
  of videos (seek, pause, up to 1024×576), Shorts (upright, with next and
  previous) and live streams, with sound. Download saves a video on your PC
  and plays it from there. Paste a YouTube link to play it. Needs the PC
  helper running on your PC (see below)
- a background switch between the Tahoe wallpaper and the 3D scene
- anti-AFK while it's open, so Roblox's 20-minute idle kick doesn't end it
  (its virtual right click no longer opens the desktop's right-click menu
  while you're in another window)

## Run it

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/DaniBoy2014/macosinroblox/main/coolui.lua"))()
```

## Repo layout

```
coolui.lua                    the script
assets/music/loadingsuccess.mp3   sound when the loader finishes
assets/music/shopmusic.mp3        looping shop music
assets/fonts/Inter-Bold.ttf       outlines for the Liquid Glass clock
assets/fonts/OFL.txt              Inter's license (must stay next to the font)
assets/sounds/startup_chime.wav   the startup chime (startup screen)
assets/sounds/volume_mount.wav    the log-in sound
assets/sounds/boop.mp3            the notification sound (every banner)
assets/sounds/breeze.mp3          the banner when macOS connects to the PC helper
assets/sounds/ask_loading.mp3     Ask: a question is sent
assets/sounds/ask_generating.mp3  Ask: Claude starts working on it
assets/sounds/ask_responding.mp3  Ask: the answer comes
music/                            the music library everyone gets (see below)
  lofi/info.json, fun/info.json, dance/info.json
lyricstudio/                      Lyric Studio: syncs lyrics and adds songs to your Music (runs on your PC)
macos_helper.py                   the PC helper: YouTube, Safari, battery, Wi-Fi and devices (runs on your PC)
youtube_helper.py                 the old name: it just starts macos_helper.py
```

The script downloads each asset once and caches it in the executor's
workspace (`coolui_music/` and `coolui_assets/`), so later runs don't download
again. Notes saves to `coolui_assets/Notes.txt`, and any mp3, ogg or wav you
put in `coolui_music/` (or a category folder in it) shows up in Music, as does
a `<name>.sound` file holding a Roblox sound id (`rbxassetid://1837849285`). Settings (appearance, the startup screen,
windows to reopen) are kept in `coolui_assets/settings.json`. If a file is
missing from this repo, the script falls back to its old download source.

The Claude API key for Ask is saved as plain text in
`coolui_assets/claude_api_key.txt` (never in settings.json). It's only sent to
`api.anthropic.com`, Settings shows just its first and last characters, and
Claude's file tools can't read it. Requests use Anthropic's server-side
fallback, so a declined request can be retried on a fallback model, and every
request is billed to your Anthropic account: each question is one or more
Claude Opus 5.5 calls plus a tiny Claude Haiku 5.5 call that names the topic
for the Working pill, and web searches cost about a cent each (System
Settings > Ask can turn searching and desktop control off).

## The music library

### Adding music for everyone (this repo)

This repo's `music/` folder is the shared music tree. It's laid out exactly
like `coolui_music/` below: a folder per category, each with an `info.json`,
and the songs (mp3, ogg or wav) and pictures inside. To add music:

1. Put the songs in a category folder, like `music/lofi/rainy day.mp3`, or
   make a new folder with its own `info.json` for a new category (folders
   inside folders work too).
2. Commit and push (or upload and edit on GitHub's website).
3. Wait for the **Music index** check on the commit (Actions tab, about half a
   minute). It lists the music in `music-index.json`, which is what macOS
   reads. A red cross means a JSON file in `music/` is broken: the check says
   which file and line (usually a missing comma). It also warns about a
   picture, song or lyrics file that an `info.json` names but that isn't
   there.

Every time macOS starts (Load macOS) or restarts, it reads `music-index.json`
and downloads only what's new or changed into `coolui_music/`, showing
"Adding new music 1 of 3" on the loading or restart screen. Once the desktop
is up, a banner says what arrived ("2 new songs in Lofi"). Click it to open
Music. GitHub can take up to about 5 minutes to serve a new
`music-index.json`, so a start right after a push may not see it yet.

- Songs people add to their own `coolui_music/` stay. Nothing is ever deleted
  there, even when a file is removed from the repo.
- A file from the repo that someone deletes locally stays deleted, until it
  changes in the repo or they use System Settings > General > Redownload
  (which gets the whole library again).
- When a file changes in the repo (an edited `info.json`, say), the new
  version replaces the local copy. Make shared changes here rather than in
  `coolui_music/`.
- What came from GitHub is remembered in `coolui_assets/music_library.json`.
- `music-index.json` is made by `.github/scripts/music_index.py`; don't edit
  it by hand. Without it, macOS falls back to asking GitHub's API, which
  allows only 60 requests an hour from one network. If that says no, macOS
  starts anyway and checks again next time.
- GitHub takes files up to 100 MB, but big songs take longer on the first
  start after they're added.

### The folders

Music reads its library from folders in the executor's workspace:

```
coolui_music/
  info.json           (optional) the library's own title and description
  lofi/
    info.json
    cover.png         found by itself if info.json doesn't name a picture
    rainy day.mp3
    rainy day.png     a picture named like a song is that song's cover
    rainy day.lyrics.json   its lyrics (Lyric Studio makes these)
    chill/            a category inside a category
      info.json
      coffee.mp3
  fun/
  dance/
```

Each category's `info.json` says how it looks. Every key is optional, and a
folder without one is still a category (named after the folder):

```json
{
  "title": "Lofi",
  "description": "Slow, warm beats to study, read or relax to.",
  "image": "cover.png",
  "color": "#8E5CF7",
  "artist": "Various Artists",
  "genre": "Lofi Hip-Hop",
  "year": 2026,
  "shuffle": false,
  "volume": 0.8,
  "songs": {
    "rainy day.mp3": {"title": "Rainy Day", "artist": "Lo-Fi Kid", "image": "rain.png", "volume": 0.6}
  }
}
```

- `title`, `description`: shown on the category's page and in the sidebar.
- `image` (or `cover`): a picture in the category's folder, a path in the
  workspace, an `rbxassetid://` id, or an `https://` link to a PNG or JPEG
  (downloaded once and kept in `coolui_assets/music_covers/`). Without one,
  the cover is the category's `color` with its first letter.
- `artist`: the songs' artist unless a song gives its own (categories inside
  it inherit it).
- `genre`, `year`: shown under the title.
- `shuffle`: Play shuffles this category.
- `volume`: 0 to 1 (up to 2 for quiet files), for every song in the category.
- `songs`: a song's title, artist, picture, volume and `lyrics` file, by
  file name. It can also be a list, `[{"file": "rainy day.mp3", "title":
  "Rainy Day"}, …]`, which then sets the order (otherwise it's by file name).

#### Covers

A song's cover is any of these (the first one found):

1. `"image"` or `"cover"` in its `info.json` entry: a picture in the same
   folder (`"cover": "pull.png"`), or an id or link as above.
2. A PNG or JPEG named like the song: `rainy day.png` next to `rainy day.mp3`.
3. Otherwise the category's cover.

A song (or a category, for its songs) can also have a **listening image**:
`"listening": "rainy day street.jpg"` in its `info.json` entry. It fills the
lyrics screen behind the lyrics while the song plays, darkened so they stay
readable. It shows in all three Music styles: macOS, Masters lyrics and the
Masters player's Now Playing. In the two Masters styles it gets Masters'
effect on top: it brightens and dims with the music, under the moving grain. Any shape works; wide pictures fit best. To turn them
off, untick **Listening Images** in Music's style menu (top right) or turn off
Settings › Extras › **Listening images** in Masters; both are the same switch.

Square pictures look best (others are cropped to a square), and about 500 to
1000 pixels is plenty. Lyric Studio's Add to macOS can set a song's cover
too. Remember the commas in `info.json` between entries:

```json
"Farex Pull My Pearl.mp3": {
  "title": "Farex Pull My Pearl",
  "artist": "DrDonut",
  "cover": "pull.png"
}
```

New Category (in the sidebar) makes a folder with a ready-to-fill `info.json`
inside the category you're looking at and opens it in Notes. The info button
on a category's page opens its `info.json`, and if the file isn't valid JSON
the page says so. Play on a category plays everything in it, its
subcategories included.

### Lyrics

A song's lyrics are a file next to it, named like it:

- `rainy day.lyrics.json` (or `rainy day.json`): the Roblox lyrics JSON that
  Lyric Studio and lyricsync write: `{"Lyrics": [{"Line": "…", "TimeStart":
  1.07, "TimeEnd": 5.4}, …]}`. Blank lines are instrumental breaks, shown as
  • • •, and the `CERTIFICATION` entry is shown as the credits at the end.
- `rainy day.lrc`: `[01:23.45] a line`, the usual synced lyrics format.
- `rainy day.txt`: plain lines, shown unsynced.

`"lyrics": "file name"` in the song's `info.json` entry points somewhere
else. The lyrics button at the top right of Music shows the playing song's
lyrics over the page, with its cover. The line being sung lights up and
scrolls into place, and clicking a line jumps the song there. Lyrics files in
the repo's `music/` folder are downloaded at start-up like everything else.

## Lyric Studio (adding songs with lyrics)

`lyricstudio/` is a program for your PC that turns a song into synced lyrics
and adds both to Music. It's lyricsync (Whisper speech-to-text that times
every line) with a window around it. Its own README has the details; the
short version:

1. Install Python 3.9 or newer, then run `lyricstudio/setup.bat` once.
2. Optional: a free Groq API key makes syncing take seconds instead of
   minutes. Put it in `%USERPROFILE%\.lyricsync\groq_key.txt` (outside the
   repo). A `.ROBLOSECURITY` cookie for downloading gated Roblox audio goes in
   `%USERPROFILE%\.lyricsync\roblosecurity.txt`. Never put either in the repo
   folder.
3. Run `python lyricstudio/lyricstudio.py`. Put in a Roblox music id and press
   Download (or Load Audio... for a file of your own), then Auto-Sync. Fix
   any lines in the editor and check them with Preview.
4. Press **Add to macOS**, pick a category (or type a new one, like
   `lofi/chill`), and check the title and artist. It goes into `coolui_music`
   in Real's workspace, and Music shows it within a few seconds.

It copies the audio, saves the lyrics as `<title>.lyrics.json`, adds a cover
(the Roblox thumbnail, or a picture you choose with **Choose picture…**), and
records the title and artist in the category's `info.json`. It only ever adds to your own PC: songs everyone gets
come from this repo's `music/` folder, which only the repo's owner can
change. From the command line it's one step:

```bat
cd lyricstudio
python -m lyricsync song.mp3 --id 6910191685 --user YourName --macos lofi --title "Rainy Day" --artist "Someone"
python -m lyricsync macos song.mp3 --category dance --lyrics songs/song/song.json
python -m lyricsync macos
```

(The last one lists your categories. If your executor isn't Real, point it at
its workspace once with `python -m lyricsync macos --workspace PATH`.)

**✨ Clean Up** fixes what Whisper gets wrong: lines that break mid-sentence
and misheard words. Claude (Sonnet 5.5) regroups the words into one sung
phrase per line and corrects them, and every line keeps Whisper's own timing.
Add a note to say what else to fix. It needs a Claude API key (Set Key…, or
the one you gave macOS in System Settings > Ask).

### Lyric Studio in macOS

The **Lyric Studio** app (in the Dock) does the same inside macOS, without
Python:

- The sidebar lists every song in Music. **Open File…** brings a song in from
  your PC with Real's file picker and puts it in the category you type.
  **Sound ID…** adds a Roblox sound instead: paste its id or link, and the
  Creator Store fills in its title and artist, and its genre as the category
  (like `electronic`) unless you've typed one. It's kept as `<title>.sound` (a
  text file holding the id) in the category, Music plays it from Roblox, and
  Auto-Sync downloads its audio from Roblox (into `coolui_assets/sound_cache`)
  to listen to it like any song. Roblox only hands most sounds' audio to a
  signed-in account, which the game can't be; then macOS plays the sound in the
  game and the PC helper takes it from the Roblox app's own copy on your PC
  (it's saved after that, so it only has to happen once).
- **Auto-Sync** writes and times the lyrics. Whisper can't run inside Roblox,
  so it sends the song to Groq's Whisper, which is free: make a key at
  console.groq.com and paste it in when asked. It's kept in
  `coolui_assets/groq_api_key.txt` and only sent to Groq. Whisper sometimes
  skips a whole sung part (a voice under loud music), so every stretch of 6 s
  or more where it heard nothing is cut out of the MP3 and sent again on its
  own, and the words it hears there are added (whatever is still empty gets
  another listen, since Whisper often stops partway). That's usually what
  fills a "♪ instrumental" line that's really singing. Stretches of music it
  only guesses at ("Music", one "yeah" over 20 seconds) are left out.
- **✨ Clean Up** asks Claude Sonnet 5.5 to fix the line breaks and words, with
  your own note if you add one. It also marks the instrumental parts (a solo,
  the music between a verse and the chorus), where Music shows ••• instead of
  holding the last line on screen. An intro of 3 s or more before the first
  line always gets •••, after Auto-Sync too. It uses your Claude key from System
  Settings > Ask and is billed to your Anthropic account (a few cents a song).
  **Undo Clean Up** puts it back.
- Play the song and edit as it goes: click a time to jump there, type over a
  line, and use **Start Here**, **− 0.1 s** and **+ 0.1 s** to move the chosen
  line's start. **+ Line** adds one where the song is.
- Lyrics **save themselves** to `<song>.lyrics.json` next to the song a moment
  after each change, and before another song opens or the window closes, so
  Music shows them and nothing is lost (**Save** does it right away). Since
  Auto-Sync and Clean Up replace every line, the lyrics file as it was before
  the first change is copied to `coolui_assets/lyric_backups`, and **Revert**
  puts back the lyrics from when you opened the song.
- **Cover** (or click the cover) picks the song's picture. If it isn't square,
  drag it to choose the part that shows (or press Center). Save crops that
  square into `<song> cover-<id>.png` (512 × 512) next to the song and names it
  in the category's `info.json`. Each save is a new file because Roblox keeps
  showing a file's old picture, and the cover it replaces is deleted (only ones
  Lyric Studio made). Roblox can only crop pictures up to 1024 pixels a side:
  with the PC helper running, bigger ones (and WebP or GIF pictures) are shrunk
  for it first; without it, such a picture is saved as it is and shows from
  the middle.
- The **Listening Image** tab at the top of Cover picks the song's listening
  image the same way (any shape, saved as it is as `<song>
  listening-<id>.jpg`), and **Find Pictures…** searches the web for one.
- **Find Covers…** (in Cover) looks up album covers on iTunes and Deezer (no
  key needed) for the song's title and artist, or whatever you type, and shows
  them to choose from. The button next to the search box switches between
  **Albums**, **Web** and **YouTube**: Web searches pictures on the whole web
  (Bing's image search), for songs that aren't on an album, like ones from
  YouTube or Roblox; YouTube shows videos' thumbnails (paste a video's link,
  or search YouTube with the PC helper running). **YouTube…** in Cover goes
  straight there. The one you pick goes into the square like any picture (drag
  a wide thumbnail to pick the part that shows). Ask can look any of these
  ways ("find a cover for this on the web") and you choose, or, when you name
  the picture, it saves it itself ("use this video's thumbnail as the cover").
- Click a **category's name** in the sidebar to give the category a cover the
  same way. It's saved as `cover-<id>.png` in the category's folder and named
  in its `info.json`; songs without a cover of their own show it.
- **Ask** (Spotlight's Claude) can work in Lyric Studio too: tell it to clean up
  the open song's lyrics, save them, find covers (you still choose one), or
  publish the song. A rainbow ring goes round the window while Ask works in
  it. Publishing only opens the Upload panel: nothing goes to GitHub until you
  press Upload.

**Upload** (the music repo's owner only) puts the song, its lyrics and its
covers (its own, and the category's if Lyric Studio made it) in this repo's
`music/` folder and adds them to the category's `info.json`, in one commit. It only shows for the Roblox account in
`MUSIC_REPO_OWNER` (coolui.lua), and it needs a GitHub token that can write
to the repo (a fine-grained token with Contents: Read and write), kept in
`coolui_assets/github_token.txt` and only sent to GitHub. Without that token
nobody else can change the repo, whatever they edit in their copy of the
script.

## The PC helper

Roblox can't see the PC it runs on, play video (it won't load a video file a
script saves) or show web pages. A small program on your PC,
`macos_helper.py`, does those parts. Only your own PC can reach it (it
listens on `127.0.0.1:8765`). It used to be the YouTube helper
(`youtube_helper.py` still works: it starts `macos_helper.py`).

1. Install Python 3.9 or newer, and ffmpeg (it has to be on your PATH).
2. `pip install -U yt-dlp pillow` (Pillow makes Safari faster; without it
   pages are decoded with ffmpeg)
3. Download `macos_helper.py` from this repo and run
   `python macos_helper.py`. Leave it open while you use macOS.

What it does:

- **Battery and Wi-Fi**: the menu bar, the lock screen, the Wi-Fi and
  Battery menus and System Settings show your PC's real battery and network.
  It reads them every few seconds (Windows: the battery from Windows itself
  and the network from `netsh`; macOS and Linux work too). On Ethernet the
  menu bar shows the Ethernet icon. The Wi-Fi switch hides while it's on,
  since it can't turn your PC's Wi-Fi off. A banner says when macOS connects
  to the helper (with your network and battery, and the Breeze sound) and when
  it loses it.
- **Wireless devices**: the Batteries widget shows the charge of your
  headphones, mouse, keyboard or controller. Logitech devices (a headset on a
  LIGHTSPEED receiver, say) come from Logitech G HUB, which has to be running:
  the helper asks it on its local port (9010), with the hours left too.
  Bluetooth devices come from Windows itself (the charge Windows shows in
  Settings > Bluetooth), or `ioreg` on a Mac and `upower` on Linux. The helper
  reads them in the background (G HUB every 15 seconds, Bluetooth every
  minute) only while macOS keeps asking. Devices that don't report a charge
  to Windows or G HUB can't be shown.
- **Roblox sounds**: when Roblox won't hand a sound's audio to the game
  (error 401: it wants a signed-in account), Auto-Sync gets it from the copy
  the Roblox app keeps of every sound it plays (`rbx-storage` and
  `Temp\Roblox\sounds`): macOS loads the sound, and the helper finds the copy
  with the same length, most recently used first. Needs ffmpeg's ffprobe.
- **Pictures**: Lyric Studio sends it pictures that are too big for Roblox to
  crop (over 1024 pixels a side), or WebPs and GIFs, to shrink into a JPEG or
  PNG.
- **Safari**: it starts Microsoft Edge (or Google Chrome) hidden, with its own
  profile in a `Browser profile` folder next to the helper (your own browser,
  logins and history aren't touched), and sends the page to the game as
  pictures, only when something on it changes. Clicks, scrolling and typing go
  back to it. Pages that would open a new tab open in the same one, and pages
  are muted. Closing Safari closes the hidden browser (so does 3 minutes with
  nothing asking for it).
- **YouTube**, below.

### YouTube

The button left of Mute picks the picture size: **Auto** (the size the
picture is shown at: 576p in a big window or full screen, less in a small
one), or 576p (1024×576, about the biggest picture Roblox can paint), 432p,
360p or 270p. Shorts get the same, upright. Up to 30 frames a second, or the
video's own rate if that's lower. A video takes a few seconds to start; a
live stream plays about 7 seconds behind live. Thumbnails are saved in
`coolui_youtube/` in the executor's workspace.

**Download** saves the video (up to 1080p) as an `.mp4` in a `YouTube
downloads` folder next to `macos_helper.py`. If it's still playing when the
download finishes, it carries on from the file; from then on it plays from
the file, at its full quality, with instant seeking and no waiting on the
internet. The **Downloads** tab lists them.

When YouTube turns yt-dlp away ("Sign in to confirm you're not a bot"), the
helper tries YouTube's other apps (tv, mweb, Safari, embedded), then public
[Invidious](https://docs.invidious.io/api/) servers (it looks up which have
their API on), then public Piped servers. These fetch the video for it, so
watching and downloading keep working; only the video's id is sent to them.
They can't get videos that need a sign-in for everyone (age-restricted or
members-only ones). If videos stop playing altogether, update yt-dlp
(`pip install -U yt-dlp`).

## Using a different repo name

At the top of `coolui.lua`:

```lua
local ASSET_REPO = "DaniBoy2014/macosinroblox"
local ASSET_BRANCH = "main"
```

Change these to match your repo and branch, and update the `loadstring` link
above.

## What isn't downloaded

These are made at runtime, so they don't need to be in the repo:

- the soft glow image used for the wallpaper (generated as a PNG)
- every Liquid Glass shape and clock digit (rendered once against the
  wallpaper, then cached)
- the glass over the 3D scene (drawn live from the scene's skybox)
- the icons (Roblox asset ids from the Lucide icon set)

## Optional: your own lock screen wallpaper

Put an image in `assets/images/` and set `MACOS_WALLPAPER_URL` in `coolui.lua`
to its raw link. With a custom image the glass falls back to a frosted look,
because the glass is rendered against the built-in wallpaper.

## Credits

- Liquid Glass math (refraction, fresnel, glare) follows boatbomber's
  [GlassmorphicUI](https://github.com/boatbomber/GlassmorphicUI) (MPL-2.0);
  this script renders it once per shape instead of every frame.
- Clock font: [Inter](https://github.com/rsms/inter) by The Inter Project
  Authors, SIL Open Font License 1.1 (see `assets/fonts/OFL.txt`).
- Icons: [Lucide](https://lucide.dev) (ISC license), via their Roblox uploads.
- Weather data: [Open-Meteo](https://open-meteo.com) (CC BY 4.0), its
  forecast, geocoding and air-quality APIs; place names from GeoNames through
  Open-Meteo. Your rough location (only if you allow it): ipwho.is, with
  ipapi.co as a fallback.
