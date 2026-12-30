# rekordbox tagging and collection structure

| | |
|---|---|
| **Slug** | `rekordbox-tagging` |
| **Status** | active |
| **Started / last update** | 2026-11-14 / 2026-12-28 |
| **Budget** | 4 evenings, then end-of-budget review; €0 (rekordbox Creative plan, upgrade only if really necessary) |
| **Roadmap** | #66 |

## Brief

- **Purpose** — tags and a clear playlist structure are elementary building blocks for
  building sets (together with [`track-prep`](track-prep.md); set planning itself is
  [`dj-prep-workflow`](dj-prep-workflow.md)). Today the collection has no tags, a grown
  playlist tree with housekeeping lists, and few smart playlists.
- **Goal** — my own tag scheme v1 that serves two use cases, plus a simpler playlist
  structure with automated prep playlists and a few smart playlists:
  1. **Set building** — set position (warm-up, peak, closing), vibe, key.
  2. **At the decks** — a proven next track for the one playing; a fitting next track by
     energy and venue.
- **Non-goals / scope** — adopting the friend's scheme (compare only after v1); track prep (beat
  grid, cues: `track-prep`); tags written into audio files; changes to the music files
  while the storage migration runs (it verifies them by sha256; afterwards see
  `track-prep` → *Decisions*).
- **Context** — after the cleanup ([`music-collection-quality`](music-collection-quality.md),
  storage-migration, 2026-11-17): rekordbox 7.2.x, 5,627 entries, all on serenity under
  `~/Music/Library`; date playlists `<shop>/<YYYY>/<YYYYMMDD>` (`beatport`, `bandcamp`,
  `various`, `juno`, `itunes`), `Friends/<Name>/<YYYYMMDD>`; `Past gigs/…`,
  `Setlists/…`, `Sessions/…`, `Setlists 2023 (restored)/…` (28 set lists from June 2023
  exports, 2017–2023; many `Past gigs` lists had lost tracks since); intelligent
  playlists `By Key/…`, `Downtempo (80-105)`; housekeeping lists (`old storage`,
  `new storage`, `beatport dups`, `beatport/all main folder`, `beatport/_…`).
  **Update 2026-12-28** (storage-migration task 14, housekeeping done): streaming
  leftovers, helper lists and doubles removed; Purchased date playlists complete
  (`<shop>/<YYYY>/<YYYYMMDD>`, `<shop>/undated`; 11 shop folders at the top level);
  68 Beatport + 6 SoundCloud streaming entries stay on purpose. 1,168 Library tracks are
  in no playlist (mostly `Unknown_source` albums). Every Library file now carries an
  origin tag (`TXXX:ORIGIN`). A BPM check found ~95 Beatport tracks where rekordbox and
  Beatport disagree. Set-like lists: 121 in `Past gigs` (27), `Setlists` (68),
  `Sessions` (8), `Setlists 2023 (restored)` (17) and one stray top-level list; 32 pairs
  share ≥ 60 % of the smaller list; several `Past gigs` lists hold 0–2 tracks where the
  restored list of the same gig is full.
  A friend shared the handbook of their downtempo project (tag schema, set dramaturgy,
  craft notes); strongly tailored to downtempo, it covers only part of my styles. Analysis and
  collaboration live in the private repo `juliusblank/spannungsbogen` (created via
  `juliusblank/infra`, roadmap #20).
- **Constraints / risk tolerance** — tags only in rekordbox's library (My Tag); rekordbox
  changed only by rekordbox itself (UI, XML import), never by writing `master.db`;
  reading a `master.db` copy is fine. Mixed In Key writes analysis into files (see
  `hosts/serenity/configuration.nix`), so it is not a tagging tool here.
  **"Add My Tag to the Comments"** (Preferences → Advanced → Browse) stays **off**: it
  rewrites every file with My Tags on each change — on 2026-11-16 it rewrote 4,830
  library files in one go (restored from restic). So My Tags stay in the library only,
  and Comments cannot carry them for intelligent playlists.
- **Prior knowledge / research** — rekordbox 7.2.18 manual (verified 2026-11-14,
  [PDF](https://cdn.rekordbox.com/files/20260807093645/rekordbox7.2.18_manual_EN.pdf)):
  - **My Tag** (p. 30): own tags in categories, several per track, track filter with
    AND / OR; can be copied into the Comments column (Preferences → Advanced → Browse).
  - **Matching** (p. 32, 75 and the 2-player section): "set 2 tracks as a good match
    combination", stored in the library; the button lights up blue when both are loaded.
    Not in the XML export (checked) — readable only from a `master.db` copy.
  - **Related Tracks** (p. 32): ranks tracks for the loaded track by conditions such as
    BPM, key, [Matching], genre, rating, My Tag.
  - **Track Suggestion** (p. 35): Collection Radar, Mood, Era, Association (needs
    Radar analysis).
  - **Intelligent playlists** (p. 58): filters with =, contains, range, "in the last" …;
    which fields (My Tag, Comments, color) are available is not verified yet.
- **References** — the friend's handbook (analysis 2026-11-14 in `juliusblank/spannungsbogen`,
  private);
  storage-migration `tools/rb_compare.py`, `tools/rb_merge_xml.py` (playlist changes via
  XML import, proven 2026-11-14: rekordbox reuses existing entries).

## Scrutiny and verdict

- **Exists already?** — not in own docs (`music-collection-quality` excludes "a new tagging
  scheme"). rekordbox has the building blocks (My Tag, Matching, Related Tracks,
  intelligent playlists); the friend's handbook is a starting point for downtempo.
- **Makes sense?** — yes: both use cases need data rekordbox can hold and query.
- **Knowledge level** — medium (rekordbox features known from the manual; tag design open).
- **Greenfield or researched before?** — greenfield for my scheme; the friend's handbook as prior art.
- **Verdict** — **pursue**.

## Goal and definition of done

- **Goal** — as in the brief.
- **Non-goals** — as in the brief.
- **Done when**
  - tag scheme v1 written down: ~20–30 My Tags in a few categories, with a definition per tag;
  - applied to a defined track set (first: tracks in `Setlists/…` and `Past gigs/…`);
  - "proven next track" works at the decks via Related Tracks (Matching = my manual mark,
    highest; played-after-each-other pairs from gigs/setlists next);
  - 3–5 smart playlists built and used;
  - target playlist structure decided and migrated (housekeeping lists gone, automated
    prep playlists defined); playlists consolidated: similar / overlapping lists merged,
    one naming scheme, a clear folder tree;
  - comparison with the friend's scheme done, with a decision what to adopt.

## Approach backlog

Scores 1–3: L = learning per effort, V = value toward the goal, T = time to first signal,
R = risk / reversibility (3 = safe), C = cost (3 = cheap), F = fit.

| Approach | L | V | T | R | C | F | Status |
|---|---|---|---|---|---|---|---|
| Draft tag categories from the two use cases (set position, vibe, energy, venue, …), test on 20 tracks | 3 | 3 | 3 | 3 | 3 | 3 | open |
| Mine "played after each other" pairs from `Past gigs` / `[as played]` playlists and `Setlists 2023 (restored)` (fuller than today's `Past gigs`) → candidates for Matching | 3 | 3 | 3 | 3 | 3 | 3 | open |
| Read Matching pairs from a `master.db` copy (how many exist, which tracks) | 2 | 2 | 2 | 3 | 3 | 2 | open |
| Verify intelligent-playlist fields (My Tag? Comments? color? rating?) in rekordbox | 3 | 2 | 3 | 3 | 3 | 3 | open |
| Target playlist structure (`Purchased` · `Friends` · `Sets` · `Sessions` · `Selections` · `Unsorted` · `Prep` · `Smart`), migrate via XML import | 2 | 3 | 2 | 3 | 3 | 3 | I1 |
| Playlist consolidation: (a) find similar / overlapping lists by track overlap (e.g. `Setlists 2023 (restored)` vs `Past gigs` / `Setlists` / `Sessions`, `old storage` / `new storage`); (b) one naming scheme (e.g. `YYYYMMDD - <event>`); (c) a clear folder tree — script on the XML export proposes, XML import applies | 3 | 3 | 3 | 3 | 3 | 3 | I1 — (a) helper lists done in housekeeping 2026-12-28; set lists on the review page |
| Automated prep playlists generated as XML (e.g. "proven after X", "new and untagged", "BPM check" from the ~95 Beatport mismatches) | 2 | 3 | 2 | 3 | 3 | 2 | next (I2) |
| XML import test on one folder (move `free` + `label-store` under `Purchased`): does an import move / rename lists, or only add them? | 3 | 3 | 3 | 3 | 3 | 3 | I1 |
| Analyse the friend's handbook (research agent): summary, comparison, interview, collaboration repo | 3 | 2 | 3 | 3 | 3 | 3 | done (2026-11-14) |
| Shared private repo with the friend (taxonomy core + genre extensions + dramaturgy) | 2 | 2 | 1 | 3 | 3 | 2 | done — `spannungsbogen` (2026-11-15) |
| Genre families + mapping of the 112 rekordbox genres; fill the 589 empty genres (Beatport IDs, Bandcamp tags, by hand) | 3 | 2 | 2 | 3 | 3 | 3 | open |

## Iterations

Research on the friend's handbook done 2026-11-14 (report in `spannungsbogen`); it feeds
the tag-scheme iteration.

### I1 — What is the target playlist tree, and where does each existing list go? (2026-12-28)

- **Selected approaches** (with success criteria and budget; budget: not set, Julius
  2026-12-28):
  1. **Review page for set lists** — a generator reads a `master.db` copy (read-only)
     and groups the 121 set-like lists per event (Setlists event folder, then date, then
     same name or ≥ 60 % overlap); per group: kind and name, per list keep / merge / drop
     / move with a role (`set`, `as played`, `recording`, `pantry`, `alt`, `part`),
     collapsible track lists, a side-by-side diff of two lists, the recording (dropped
     file name and / or SoundCloud link), a live target-tree preview. Decisions live in
     the page's database. Done when every group is decided.
  2. **XML import test on one folder** — done when we know whether an import only adds
     lists (old ones deleted by hand) and how many manual steps the full migration takes.
- **Results** — page built (artifact *Set list review*, snapshot
  `rekordbox-db-2026-12-28-0550`): 56 groups, 28 with several lists. Review open.
  Added on the way (2026-12-28): one tab per list plus highlighted target tabs; one list
  per target = kept, several = merged (base order wins, sources and result reorderable by
  drag and drop); a three-column merge view with curved arrows and keys; Spotify per
  list (compare, use as a merge source, two-way sync, create a playlist, suggestions
  from your own playlists by name and date, hand-pasted links for tracks the search
  misses). Spotify exposes no playlist folders to apps, so matching is by name only.
  Playlist edits need the connector's `playlist-modify-*` scopes (reconnect it once).
  **Recordings as evidence (2026-12-28):** storage-migration `tools/set_tracklist.py`
  rebuilds a set's tracklist from the recording, locally, against Chromaprint fingerprints
  of the whole library (window votes, verification by bit error rate with a tempo search
  of ±8 %, gap pass). Test gig: the live MP3 gives 36 of 38 tracks of the as-played list,
  in order; a FLAC of the same name turned out to be a later studio re-recording and gives
  all 37 tracks of the recording list, in order. 62 own recordings, picked by a name
  match, then checked by content: most reproduce one list almost exactly (e.g. 42/44,
  20/20, 22/22, 26/26, 16/16; year-in-keys months 10/10, 13/13, 18/23); six have no list
  at all (2016–2023); other DJs' sets find little (their tracks are not in the library).
  **Recordings on the page (2026-12-28):** the 64 tracklists join their events (by shared
  tracks, else name and date within 21 days, else 6 new events); each recording is a source
  with a proposed role, the recording is the base of its playlist, and every difference to
  the lists is a checkbox. The page was redesigned after the Linear DESIGN.md: event list
  with status, one row per playlist and per source, details on demand.
- **Conclusions** — A recording is the best evidence of what was played; lists drift.
  The same file name can hold different sets, so every recording is matched by content,
  never by name alone.
- **Consequences applied** — Context updated with the housekeeping result; backlog
  re-scored (consolidation (a) for helper lists done; import test added; prep playlists
  next); decisions and open questions below.
- **Goal check** —


## Decisions

- 2026-11-14 — Tagging and track prep are separate explorations: elementary building blocks for set building.
- 2026-11-14 — Start with my own tag group (simple), compare with the friend's afterwards.
- 2026-11-14 — "Proven next track": one transition relation with a single score (my manual Matching mark highest, then pairs played in gigs/setlists), evidence kept separately so the weighting can change.
- 2026-11-14 — Collaboration with the friend preferably in a private GitHub repo in my account (to be proposed by the research).
- 2026-11-15 — Repo `juliusblank/spannungsbogen` (private, via OpenTofu in `juliusblank/infra`): the shared parts only (taxonomy, genres, dramaturgy, craft, prompts); my tools stay in `scripts/dj`.
- 2026-11-15 — Energy: no star rating; candidate is a My Tag category with ~5 levels, calibrated against reference tracks (as the friend does with a 1–10 scale).
- 2026-11-15 — Start my own genre families with a mapping from the raw genres; cover the tracks without genre.
- 2026-11-17 — "Add My Tag to the Comments" stays off (it rewrote 4,830 library files on 2026-11-16); the planned My Tag → Comments test is settled.
- 2026-11-17 — Playlist consolidation (similar lists, naming scheme, folder tree) belongs to this exploration's playlist structure goal.
- 2026-12-28 — Sets: one folder per event, `Sets/<YYYY>/<YYYYMMDD> - <event>/`, holding its lists by role (`[set]`, `[as played]`, `[recording]`, …); `Past gigs`, `Setlists` and `Setlists 2023 (restored)` merge into it. Every group is reviewed on a page (compare, side-by-side diff, recording link) before anything changes.
- 2026-12-28 — The 1,168 tracks in no playlist go to `Unsorted/<origin>`.
- 2026-12-28 — Thematic lists (`deep tracks`, `main tracks`, …) stay, in `Selections/`; the name `crates` is kept free for crate digging later.
- 2026-12-28 — Priorities, highest first: `[as played]` (what happened on the floor) ·
  studio sets get a `[recording]` instead · one scheme for all sets · rekordbox, Spotify
  and recordings consistent · one naming scheme everywhere · tracklists stored with the
  recordings · a simpler review page.
- 2026-12-28 — Kinds and roles: **gig** → `[set]`, `[as played]`, optional `[pantry]`;
  **studio set** (podcast, monthly series, studio takes) → `[set]`, `[recording]`;
  **session** (at home, b2b) → own kind in `Sessions/`; its recording fills `[as played]`,
  which is often only half in the library (the other DJ's tracks). A studio re-recording
  of a gig is that gig's `[recording]`.
- 2026-12-28 — Sources: a gig's live recording proposes `[as played]` (high-confidence
  tracks, parts joined in order); every difference to an existing list is confirmed by
  hand. A studio set's `[recording]` is its recording's tracklist. `[set]` / `[pantry]`
  stay as listed.
- 2026-12-28 — One name everywhere: `<YYYYMMDD> - <event> [role]`; rekordbox
  `Sets/<YYYY>/<YYYYMMDD> - <event>/`, Spotify playlist of the same name (folder by hand),
  recording folder as in storage-migration `structure.md`
  (`Recordings/<Series>/<YYYYMMDD> <event>/`) with `tracklist.txt` / `tracklist.csv` and the
  role in `recording.yaml`.
- 2026-12-28 — Recordings without any list become new events with an `[as played]` from
  the recording.
- 2026-12-28 — The review page is redesigned for reading: an event list with status,
  per event one row per role (rekordbox · Spotify · recording), details on demand;
  style after the Linear DESIGN.md in VoltAgent/awesome-design-md (style only, no
  brand).
- 2026-12-28 — Series: events that belong together (a cycle such as a twelve-month studio
  series, or a recurring event) get a series; one event per set, grouped by the series.
  rekordbox `Sets/<Series>/<YYYYMMDD> - <event>/` (one-offs stay in `Sets/<YYYY>/`),
  Spotify one folder per series, recordings `Recordings/<Series>/…` as in `structure.md`.
  A monthly cycle's events are dated the 1st of their month. The review page groups the
  event list by series.
- 2026-12-28 — Events and series carry an optional description / backstory and artwork
  (per set, per series or both; an event without its own shows the series artwork). On
  the review page for now; later written next to the recordings.
- 2026-12-28 — Other DJs' tracks in sessions and b2b sets: unmatched stretches of a
  recording get identified by a recognition service (AudD, gap snippets only, with an
  API token Julius provides via 1Password); results carry "played by".
  Tested 2026-12-29 on one b2b recording: 25 clips of 15 s and 41 clips of 25 s gave 5
  answers each, none matching between the runs and most implausible. AudD's standard
  recognition does not work on mix gaps; not pursued further (66 of 300 free requests
  used). Better sources: the other DJ's rekordbox history, Shazam for single spots.
- 2026-12-29 — Library entries over 20 minutes (own recordings imported into rekordbox) are
  never matched as a track; a recording that is a playlist's only source is checked
  against all lists of its event (false "to check" items went away for 6 events).
- 2026-12-28 — SoundCloud: the uploads are matched to events after a listing with
  Julius's login (`yt-dlp --cookies-from-browser`, listing only). Some uploads are his
  own productions, not sets: they stay out of the events.
  Done 2026-12-29: 75 uploads (36 public, 39 private); uploads under 20 minutes are
  productions; sets join an event by the length of a matched recording (4 s), else by
  name and date, else become a new event (dated by the title or, provisionally, the
  upload). Two uploads with similar names stay separate events when Julius says they are
  different gigs or sessions.
- 2026-12-29 — Tracklists from set79.com (a DJ set analyzer for SoundCloud links; Julius
  has a subscription): each analysed upload is a source on its event, like a recording.
  It complements the local fingerprint match: on one 3.5 h set 38 of 45 rows agreed, set79
  named tracks outside the library (other DJs' tracks), the local match found 5 confident
  tracks set79 missed. Tracks outside the library are flagged and never go to rekordbox;
  they can go to Spotify and the tracklist.
- 2026-12-29 — Versions of one set (takes, re-recordings at another time) are separate
  events in a series named after the set; the published version gets the plain name,
  others a suffix (` - take 1`). A recording of the same performance in another format,
  or a later studio re-recording of a gig, stays a role (`[recording]`) of the gig.
- 2026-12-29 — Artwork sources, in this order: originals found in Dropbox (via the disk
  inventory), then the SoundCloud cover (the account's default avatar does not count).
  The longest SoundCloud description proposes the event description.
- 2026-12-29 — Tracks played without key lock change pitch, which the fingerprint match does not
  survive. The matcher has a pitch pass (re-speeds the set by -8 … +8 %): on a 2011 set it finds
  9 of 9 known tracks instead of 1. All recordings are matched again with it.
- 2026-12-29 — The review page is also a desktop app with a player: whole set with track marks,
  single library tracks, 30 s previews. Audio is read from disk, never uploaded.
- 2026-12-29 — One recording in several library files (found by sound, not by name) counts as one
  track. The file is chosen per event in a dropdown; by default, a track bought as a
  single beats the same track from an album or compilation, whatever the shop (order editable
  in the page's settings). Files whose titles name different
  versions are offered, not swapped. Rules: storage-migration `tools/setlist_review/README.md`.
- 2026-12-29 — Pilot before the full migration: three sets go the full circle (page → rekordbox
  XML → check against a fresh database copy → delete old lists → Spotify → recording folder):
  one with only a recording, one gig with two playlists, one month of a series. New page
  features and the separate analysis tool wait until the pilot is done.
- 2026-12-29 — A library copy added after the event is not chosen for it automatically.
- 2026-12-29 — Pitch pass corrected and checked against the lists of 38 recordings: 30 more right
  tracks, no additional wrong ones. A match found only at another speed counts as sure from two
  minutes (or one very clean minute); shorter ones were wrong in 174 of 181 cases.
- 2026-12-30 — An event also has a venue (gigs, sessions), the people played with (name, optional
  SoundCloud profile), a description and a separate backstory. The description gets the checked
  tracklist appended (can be switched off), so it is never typed or kept twice.
- 2026-12-30 — Pilot, first set: the XML import into the new tree works. A fresh database copy
  matches the decisions (tracks and order); tracks, cue counts and other playlists are unchanged.
- 2026-12-30 — Recordings follow the same names: `Recordings/<YYYY>/<YYYYMMDD> - <event>/` for
  one-offs, `Recordings/<Series>/…` for a series, with tracklist, description and cover inside.
- 2026-12-30 — Pilot, second set (two playlists, old lists replaced): import, clean-up and Spotify
  names are done and checked against fresh database copies; nothing else changed. Its recording
  folder holds both recordings, each file name with its role.
- 2026-12-30 — Every found track is followed through the recording; it counts only when it has at
  least 45 s that no better track covers. Checked against the lists of 43 recordings: right tracks
  638 → 648, none lost, tracks in no list 102 → 37 (limits set on the same lists, so slightly
  flattering). Unclear short finds are offered as "please listen", unticked.
- 2026-12-30 — Spotify hides some tracks from the connector for licensing reasons. The page links to
  the search instead, and a pasted link is remembered.
- 2026-12-30 — Pilot, third set (one month of a series): import, clean-up and recording folder are
  done and checked. All three sets went the full circle; every import matched the decisions and
  changed nothing else. Open: one track is still missing in its Spotify playlist.
- 2026-12-30 — Studio sets: `[pantry]` = tracks collected beforehand, `[set]` = planned order,
  `[recording]` = what is in the recording. `[alt]` only for a real second version.

## Open questions

- [ ] Which tag categories and values (v1)?
- [ ] Which fields can intelligent playlists filter on (My Tag, Comments, color, rating)?
- [ ] How many Matching pairs exist today; can they be read reliably from a `master.db` copy?
- [ ] Venue and energy: My Tag, rating, color — which field for what?
- [ ] Which prep playlists can be generated automatically, and how often refreshed?
- [ ] What to adopt from the friend's handbook, what to extend for techno / house / psy?
- [ ] Which genre families (v1), and does rekordbox write a changed Genre into the file?
      Likely yes: rekordbox already wrote the key into 30 files on Analyze Track / Reload
      Tag (2026-11-16) — test on a copy before editing tag columns.
- [ ] Which playlists overlap or duplicate each other, and which naming scheme / folder
      tree do they get? Tree and naming decided 2026-12-28 (I1); per-list decisions on the
      review page.
- [x] Does an XML import move or rename existing playlists, or only add new ones? It adds lists
      and reuses the existing track entries; dragging a folder onto a same-named one asks to
      replace it (tested 2026-11-15, storage-migration `docs/progress.md`). Old lists are
      deleted by hand after a check.
- [ ] Can intelligent playlists filter on the origin tag (`TXXX:ORIGIN`)?
- [ ] Where do descriptions and artwork live outside the page (recording folder:
      `cover.jpg` + `recording.yaml`; Spotify playlist description and image; SoundCloud)?
- [x] Where do the generator and page live? storage-migration `tools/`
      (`setlist_review_page.py`, `setlist_review.html`), next to `rb_db.py`: the generator
      reads `master.db` through pyrekordbox, which `scripts/dj` rules out (stdlib only, XML
      export only, no personal data). The page's `data.json` stays local (2026-12-28).

## Summary (when closed)

Outcome · decisions · learnings · artifacts · follow-ups.
