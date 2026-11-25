"""What changed upstream since jsal.ui's data was last built: one report for keeping up with Forever.

It compares each source the data comes from with what jsal.ui ships, and reads nothing it runs:
  - The game's own tables (wago.tools, product "wowf"): the newest Forever build against the build
    named at the top of each generated file (SpellData, TalentData, DungeonData, FlightData). When
    one is behind, the newest build's tables are downloaded (as data, into a temporary folder) and
    compared with data/: new dungeons, new bosses, new trainer spells.
  - The talent trees, every run: the newest build's talent tables, laid out the way build_talents.py
    lays them, against data/talents talent by talent (removed, added, ranks, row or column, arrow,
    spell), with every ready-made build in SuggestedBuilds.lua that spends a point on one that moved.
  - Hotfixes (wago.tools/hotfixes, which lists every product's; only its Forever regions are read):
    the newest rows for the talent tables and the spell and item tables jsal.ui ships rows of, each
    compared with the shipped row; only the ones that differ are named.
  - Wowhead's Forever news (its RSS feed, which holds about four days): the stories since the last
    run, flagged when a title has a word that means the game's data may have moved (NEWS_WORDS in
    tools/forever_watch.py, which does the comparing for these three).
  - Blizzard's UI code (github.com/Gethe/wow-ui-source, branch forever), which the private tests'
    lists of game functions are built from: its newest commit against data/sources.json.
  - EG Link (github.com/JIVESCORP/eg-link-output-wowf): its newest commit against the revision
    data/trainers/eglink-trainers.json was refreshed from (tools/refresh_eglink.py).
  - WoWSims Forever (github.com/wowsims/forever): its newest commit against
    data/gear/wowsims-forever/COMMIT, which the stat weights were worked out from, and which the
    Endgame page's consumables (data/gear/wowsims-forever/consumables, tools/build_consumables.py)
    were read at; and against the commit in data/talents/wowsims_raid.json, which the builds for 60
    were read at, for the files that carry talents.
And what's still missing in what ships (not a change, a to-do): bosses with no loot, gear with no
known source. Those come from Wowhead Forever, which is read by hand in the browser.

Run: python -I tools/what_changed.py              the report, as text
     python -I tools/what_changed.py --markdown   the same, for a GitHub issue
     python -I tools/what_changed.py --accept-ui  after rebuilding the private tests' function lists
                                                  (forever_names_build.lua): records Gethe's commit
     python -I tools/what_changed.py --accept     after looking at the flagged news stories and the
                                                  hotfixed rows: records them as dealt with
     python -I tools/what_changed.py --markdown --unattended   (the daily workflow) flagged stories and
                                                  hotfixed rows are dropped 8 days after their date
Exit code: 0 when nothing has changed, 10 when something has (the daily job opens an issue then). A
news story counts as a change only when it is flagged. A flagged story and a hotfixed row that differs
from what ships are kept and listed on every run until --accept (a talent change in the tables, and
the other sources, are listed until the data is rebuilt or --accept-ui). A hotfix page or feed that
can't be read or isn't shaped as expected is said in the report and never fails the check, and a
hotfix read that failed doesn't move "since the last run" on.
"Since the last run" is kept in a small file: WHAT_CHANGED_STATE if set, or else
.jsal-ui-what-changed.json in the home folder (one for every copy of the repo on a computer). With no
file it reaches back FALLBACK_DAYS (8) days, which is more than the feed holds.
In --markdown (the issue), lines that say what to run are left out: the issue says what changed.
A token in GITHUB_TOKEN or GH_TOKEN is used for GitHub's API when there is one (more requests).
"""

import csv
import io
import json
import os
import pathlib
import re
import sys
import tempfile
import time
import urllib.request

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import forever_watch as watch  # noqa: E402

ROOT = pathlib.Path(__file__).resolve().parent.parent
SOURCES = ROOT / "data" / "sources.json"
AGENT = "jsal.ui data check (github.com/superjsal/jsal-ui)"
NEWS_AGENT = "feedcheck/1.0"   # a generic client name, for Wowhead
NEWS_FEED = "https://www.wowhead.com/news/rss/forever"
STATE = pathlib.Path(os.environ.get("WHAT_CHANGED_STATE") or pathlib.Path.home() / ".jsal-ui-what-changed.json")
HOW = "-> "   # a line that says what to run: in the text report, not in the issue

# What each generated file was built from: the build number at its top.
GENERATED = {
    "Spells and trainers": "jsalUI/Training/SpellData.lua",
    "Talents": "jsalUI/Talents/TalentData.lua",
    "Dungeons and bosses": "jsalUI/Dungeons/DungeonData.lua",
    "Flight paths": "jsalUI/Games/FlightData.lua",
}


_last_request = [0.0]


def fetch(url, token=None, agent=AGENT):
    """One download, a second at least after the one before it."""
    wait = _last_request[0] + 1.0 - time.monotonic()
    if wait > 0:
        time.sleep(wait)
    request = urllib.request.Request(url, headers={"User-Agent": agent})
    if token:
        request.add_header("Authorization", "Bearer " + token)
    try:
        with urllib.request.urlopen(request, timeout=60) as response:
            return response.read()
    finally:
        _last_request[0] = time.monotonic()


def github(path):
    token = os.environ.get("GITHUB_TOKEN") or os.environ.get("GH_TOKEN")
    return json.loads(fetch("https://api.github.com/" + path, token))


def build_of(path):
    head = (ROOT / path).read_text(encoding="utf-8", errors="replace")[:2000]
    m = re.search(r"build (\d+\.\d+\.\d+\.\d+)", head)
    return m.group(1) if m else None


def number(build):
    return tuple(int(x) for x in build.split("."))


def forever_builds():
    builds = json.loads(fetch("https://wago.tools/api/builds")).get("wowf") or []
    return [b["version"] for b in builds if re.fullmatch(r"\d+\.\d+\.\d+\.\d+", b.get("version", ""))]


def latest_forever_build(versions=None):
    versions = forever_builds() if versions is None else versions
    return max(versions, key=number) if versions else None


def table(name, build, folder):
    """A game table of a build, from wago.tools, saved as data in `folder` and read as CSV rows."""
    path = pathlib.Path(folder) / (name + ".csv")
    if not path.exists():
        path.write_bytes(fetch(f"https://wago.tools/db2/{name}/csv?build={build}"))
    return list(csv.DictReader(io.StringIO(path.read_text(encoding="utf-8", errors="replace"))))


def shipped(rel):
    with open(ROOT / rel, encoding="utf-8", errors="replace", newline="") as f:
        return list(csv.DictReader(f))


def new_in_build(build, folder):
    """What the newest build's tables have that data/ doesn't: dungeons, bosses, trainer spells."""
    lines = []
    have = {r["ID"] for r in shipped("data/dungeons/LFGDungeons.csv")}
    added = [r for r in table("LFGDungeons", build, folder) if r["ID"] not in have]
    if added:
        names = ", ".join(sorted({r["Name_lang"] for r in added if r.get("Name_lang")})[:12])
        lines.append(f"{len(added)} new dungeon entries: {names}")
    have = {r["ID"] for r in shipped("data/dungeons/DungeonEncounter.csv")}
    added = [r for r in table("DungeonEncounter", build, folder) if r["ID"] not in have]
    if added:
        names = ", ".join(r["Name_lang"] for r in added[:12])
        lines.append(f"{len(added)} new bosses: {names}{' ...' if len(added) > 12 else ''}")
    have = {(r["SkillLine"], r["Spell"]) for r in shipped("data/spells/SkillLineAbility.csv")}
    added = [r for r in table("SkillLineAbility", build, folder)
             if (r["SkillLine"], r["Spell"]) not in have and r.get("AcquireMethod") == "0"]
    if added:
        lines.append(f"{len(added)} new spell{'' if len(added) == 1 else 's'} taught by trainers")
    return lines


def gaps():
    """What ships without what Wowhead would give: bosses with no loot, gear with no source."""
    data = (ROOT / "jsalUI/Dungeons/DungeonData.lua").read_text(encoding="utf-8")
    loot = (ROOT / "jsalUI/Dungeons/DungeonLoot.lua").read_text(encoding="utf-8")
    with_loot = {int(m.group(1)) for m in re.finditer(r"\[(\d+)\] = \{ \{", loot)}
    bosses = re.findall(r"\{ (\d+), \"([^\"]+)\"", data)
    empty = [name for eid, name in bosses if int(eid) not in with_loot]
    gear = (ROOT / "jsalUI/Gear/GearData.lua").read_text(encoding="utf-8")
    items = re.findall(r"(?:^|[;\"])\d+,\d+,\d+,\d+,-?\d+,\d+,\d+,\d+,(\d+),\d+", gear)
    unknown = sum(1 for kind in items if kind == "0")
    lines = [f"{len(empty)} of {len(bosses)} bosses have no loot listed"
             + (f": {', '.join(empty[:8])}{' ...' if len(empty) > 8 else ''}" if empty else "")]
    lines.append(f"{unknown} of {len(items)} gear items have no known source")
    return lines


def talent_section(latest, builds):
    """The newest build's talent trees against what ships, talent by talent: ([lines], changed)."""
    shipped_build = build_of(GENERATED["Talents"]) or "unknown"
    with tempfile.TemporaryDirectory() as folder:
        for name in watch.TALENT_TABLES:
            table(name, latest, folder)
        old = watch.talents_of(watch.build_talents.read_trees()[0])
        new_trees, new_notes = watch.build_talents.read_trees(folder)
        new = watch.talents_of(new_trees)
        lines, changed = watch.talent_lines(old, new, builds, watch.spell_names(), shipped_build, latest)
        # A hotfix correction the newest build carries, or one it changes some other way.
        lines += [note for note in new_notes if note.startswith("correction,") and ": applied (" not in note]
        if not changed:
            differ = watch.tables_differ(watch.build_talents.SRC, folder)
            if differ:
                lines.append(f"(its {', '.join(differ)} rows differ from data/talents, but not in any talent "
                             "jsal.ui's trees show)")
    if changed:
        lines.append(f"{HOW}Run tools/fetch_tables.py {latest} (the tables and TalentData), then "
                     "tools/build_suggested.py: it says which ready-made builds no longer fit")
    return lines, changed


def hotfix_section(state, versions, builds, unattended=False):
    """wago.tools' hotfix rows for Forever first seen since the last run, against what ships, with the ones
    kept from before until accepted: ([lines], changed). A page that can't be read or isn't understood is said,
    never raised, and leaves "since" where it was."""
    since = state.get("hotfix_seen") or watch.fallback_since().strftime("%Y-%m-%d %H:%M:%S")
    rows, notes, newest, capped, failed = [], [], since, [], False
    for search, pages in watch.HOTFIX_SEARCHES:
        for page in range(1, pages + 1):
            try:
                text = fetch(f"https://wago.tools/hotfixes?search={search}&page={page}").decode("utf-8", "replace")
                got, total = watch.parse_hotfix_page(text)
            except watch.NotUnderstood as e:
                notes.append(f"hotfix page not understood ({search}: {e})")
                failed = True
                break
            except Exception as e:  # a download that fails is said, not hidden
                notes.append(f"hotfix page couldn't be read ({search}: {e})")
                failed = True
                break
            rows += got
            newest = max([newest] + [str(r["created_at"]) for r in got if r.get("region_id") in watch.FOREVER_REGIONS])
            if not got or min(str(r["created_at"]) for r in got) <= since:
                break
            if page == pages and total and total > pages * 25:
                capped.append(f"{search} {pages * 25}")
    try:
        talents = watch.talents_of(watch.build_talents.read_trees()[0])
        found, counts = watch.hotfix_findings(rows, since, watch.Shipped(ROOT),
                                              watch.talent_index(watch.build_talents.SRC), talents)
        entries = watch.hotfix_entries(found, talents, builds, watch.spell_names())
        tail = [watch.hotfix_tail(counts)]
    except Exception as e:  # rows shaped some other way: said, not raised
        entries, tail, failed = [], [f"hotfix page not understood ({e})"], True
    lines, changed = watch.keep_hotfixes(state, entries, unattended)
    lines += tail
    lines.insert(0, f"Rows first seen since {since[:16]} (wago's time), Forever regions only:")
    if capped:
        notes.append(f"Read the newest rows only ({', '.join(capped)}); older rows since {since[:16]} weren't read, "
                     "and wago lists the same row again for each region and language")
    wowf = {int(v.split(".")[-1]) for v in versions}
    odd = sorted({r["build"] for r in rows if r.get("region_id") in watch.FOREVER_REGIONS and r["build"] not in wowf})
    if odd:
        notes.append(f"Forever rows on builds wago doesn't list for wowf: {', '.join(str(b) for b in odd[:5])}")
    if changed:
        lines.append(f"{HOW}A hotfixed row is the live game's: the build's tables (fetch_tables.py) don't carry it. "
                     "Check it in game or on Wowhead before changing the data or a build")
    if changed:
        lines.append(f"{HOW}Then: what_changed.py --accept (with the news), so they stop being listed")
    if not failed:
        state["hotfix_seen"] = newest
    return lines + notes, changed


def news_section(state, unattended=False):
    """Wowhead's Forever stories since the last run, with the flagged ones kept until accepted: ([lines],
    changed). A feed that can't be read is said, and the flagged ones kept from before are still listed."""
    try:
        items = watch.parse_feed(fetch(NEWS_FEED, agent=NEWS_AGENT))
    except Exception as e:  # a download that fails, or a feed not understood: said, not hidden
        said = "not understood" if isinstance(e, watch.NotUnderstood) else "couldn't be read"
        lines, changed = watch.news_watch([], state, unattended)
        return [f"news feed {said} ({e})"] + [x for x in lines if x != "No new story"], changed
    lines, changed = watch.news_watch(items, state, unattended)
    if changed:
        lines.append(f"{HOW}Read the flagged stories, then: what_changed.py --accept")
    return lines, changed


def wowsims_files(have, head):
    """The files that differ between two WoWSims commits, and how many commits apart they are."""
    compare = github(f"repos/wowsims/forever/compare/{have}...{head}")
    files = [f["filename"] for f in compare.get("files", [])]
    if len(files) >= 300:
        # A compare lists at most 300 files: past that, the two commits' whole trees are compared.
        trees = [{t["path"]: t["sha"] for t in github(f"repos/wowsims/forever/git/trees/{sha}?recursive=1")["tree"]
                  if t["type"] == "blob"} for sha in (have, head)]
        files = sorted(p for p in set(trees[0]) | set(trees[1]) if trees[0].get(p) != trees[1].get(p))
    return files, compare.get("ahead_by", "?")


def main():
    markdown = "--markdown" in sys.argv
    unattended = "--unattended" in sys.argv
    known = json.loads(SOURCES.read_text(encoding="utf-8")) if SOURCES.exists() else {}
    state = watch.load_state(STATE)
    changed, sections = [], []
    builds = watch.read_builds((ROOT / "jsalUI/Talents/SuggestedBuilds.lua").read_text(encoding="utf-8"))

    # The game's tables.
    game = []
    versions = forever_builds()
    latest = latest_forever_build(versions)
    if not latest:
        game.append("wago.tools listed no Forever build (product wowf): check it by hand")
    behind = []
    for label, path in GENERATED.items():
        built = build_of(path)
        if built and latest and number(built) < number(latest):
            behind.append(f"{label}: built from {built}")
    if behind:
        game.append(f"Newest Forever build is {latest}; behind it:")
        game += ["  " + b for b in behind]
        with tempfile.TemporaryDirectory() as folder:
            try:
                found = new_in_build(latest, folder)
            except Exception as e:  # a download that fails is said, not hidden
                found = [f"couldn't compare the new build's tables: {e}"]
        game += ["  " + f for f in found] or ["  (no new dungeons, bosses or trainer spells in its tables)"]
        game.append(f"{HOW}Run tools/fetch_tables.py {latest}: the tables, then the four builds; then the tests")
        changed.append("game build")
    elif latest:
        game.append(f"Up to date with the newest Forever build, {latest}")
    sections.append(("The game's own tables", game))

    # The talent trees, talent by talent.
    if latest:
        try:
            talents, moved = talent_section(latest, builds)
        except Exception as e:  # a download that fails is said, not hidden
            talents, moved = [f"couldn't compare the talent tables: {e}"], False
        if moved:
            changed.append("talents")
        sections.append(("Talent trees", talents))

    # Hotfixes.
    hotfixes, hotfixed = hotfix_section(state, versions, builds, unattended)
    if hotfixed:
        changed.append("hotfixes")
    sections.append(("Hotfixes (wago.tools)", hotfixes))

    # Wowhead's Forever news.
    news, flagged = news_section(state, unattended)
    if flagged:
        changed.append("Forever news")
    sections.append(("Forever news (Wowhead)", news))

    # Blizzard's UI code.
    ui = []
    head = github("repos/Gethe/wow-ui-source/commits/forever")
    sha, title = head["sha"], head["commit"]["message"].splitlines()[0]
    if known.get("gethe") != sha:
        ui.append(f"New commit on Gethe/wow-ui-source forever: {title} ({sha[:7]})")
        ui.append(f"{HOW}Rebuild the private tests' function lists (forever_names_build.lua, forever_bare_build.lua, "
                  "forever_api_build.lua), run the tests, then: what_changed.py --accept-ui")
        changed.append("UI code")
    else:
        ui.append(f"No change since {title} ({sha[:7]})")
    sections.append(("Blizzard's UI code", ui))

    # EG Link.
    eg = []
    trainers = json.loads((ROOT / "data/trainers/eglink-trainers.json").read_text(encoding="utf-8"))
    have = trainers.get("revision")
    commits = github("repos/JIVESCORP/eg-link-output-wowf/commits?per_page=1")
    sha = commits[0]["sha"] if commits else None
    if sha and sha != have:
        eg.append(f"New EG Link data ({sha[:7]}, {commits[0]['commit']['committer']['date'][:10]}); "
                  f"jsal.ui has {str(have)[:7]}")
        eg.append(f"{HOW}Run tools/refresh_eglink.py: quest drops, trainers, vendors")
        changed.append("EG Link")
    else:
        eg.append("No change")
    sections.append(("EG Link (players' quest drops, trainers, vendors)", eg))

    # WoWSims Forever: the weights and consumables at one commit, the talents for 60 at another.
    sims = []
    have = (ROOT / "data/gear/wowsims-forever/COMMIT").read_text(encoding="utf-8").strip()
    raid_at = json.loads((ROOT / "data/talents/wowsims_raid.json").read_text(encoding="utf-8")).get("commit") or have
    head = github("repos/wowsims/forever/commits?per_page=1")[0]
    if head["sha"] != have:
        files, ahead = wowsims_files(have, head["sha"])
        # The presets (talents, gear, rotations) the weights were worked out on.
        weighty = [f for f in files if re.search(r"/presets/|/apls?/|preset", f, re.I)]
        sims.append(f"{ahead} new commits since the weights were worked out "
                    f"({have[:7]} to {head['sha'][:7]}), {len(files)} files changed"
                    + (f", {len(weighty)} of them presets or rotations: {', '.join(weighty[:5])}"
                       if weighty else ", none of them presets or rotations"))
        if weighty:
            sims.append(f"{HOW}Worth re-running its Stat Weights tool for the trees whose presets changed")
            changed.append("WoWSims")
        # Each spec's consumables, which the Endgame page's RAID NIGHT lists.
        consumed = [f for f in files if re.search(r"defaults\.siml$|presets\.ts$|consumables_auto_gen\.ts$|/builds/default\.build\.json$", f)]
        if consumed:
            sims.append(f"{len(consumed)} files that name consumables changed: {', '.join(consumed[:5])}")
            sims.append(f"{HOW}Fetch them into data/gear/wowsims-forever/consumables and run tools/build_consumables.py")
            if "WoWSims" not in changed:
                changed.append("WoWSims")
    else:
        sims.append("No change since the weights were worked out")
    if head["sha"] != raid_at:
        if raid_at != have or head["sha"] == have:
            files = wowsims_files(raid_at, head["sha"])[0]
        # The files a build for 60's talents are read from (data/talents/wowsims_raid.json's "source").
        talented = [f for f in files if re.search(r"/presets\.ts$|/builds/[^/]*\.build\.json$", f)]
        if talented:
            sims.append(f"{len(talented)} files that carry the builds for 60's talents changed since they were read "
                        f"({raid_at[:7]} to {head['sha'][:7]}): {', '.join(talented[:5])}")
            sims.append(f"{HOW}Compare their talent strings with data/talents/wowsims_raid.json, then run "
                        "tools/build_suggested.py")
            if "WoWSims" not in changed:
                changed.append("WoWSims")
        else:
            sims.append(f"No file with the builds for 60's talents changed since they were read ({raid_at[:7]})")
    sections.append(("WoWSims Forever (stat weights, builds for 60)", sims))

    sections.append(("Still missing in what ships", gaps()))
    if not watch.save_state(STATE, state):
        sections.append(("Since when", [f"couldn't keep the last run in {STATE}"]))

    out = []
    if markdown:
        out.append("Forever data has changed: " + ", ".join(changed) + "." if changed else "Nothing has changed.")
        for title, lines in sections:
            out.append("")
            out.append("### " + title)
            out += ["- " + line.strip() if not line.startswith("  ") else "  - " + line.strip()
                    for line in lines if not line.startswith(HOW)]
    else:
        out.append("Changed: " + (", ".join(changed) if changed else "nothing"))
        for title, lines in sections:
            out.append("")
            out.append(title)
            out += ["  " + line for line in lines]
    print("\n".join(out))
    return 10 if changed else 0


def accept_ui():
    known = json.loads(SOURCES.read_text(encoding="utf-8")) if SOURCES.exists() else {}
    head = github("repos/Gethe/wow-ui-source/commits/forever")
    known["gethe"] = head["sha"]
    known["gethe_title"] = head["commit"]["message"].splitlines()[0]
    SOURCES.write_text(json.dumps(known, indent=2) + "\n", encoding="utf-8")
    print(f"Recorded Gethe/wow-ui-source forever at {known['gethe'][:7]} ({known['gethe_title']})")
    return 0


def accept_watch():
    state = watch.load_state(STATE)
    news, hotfixes = watch.accept_pending(state)
    if not watch.save_state(STATE, state):
        print(f"Couldn't write {STATE}")
        return 1
    print(f"Recorded as dealt with: {news} flagged stor{'y' if news == 1 else 'ies'}, {hotfixes} hotfixed "
          f"row{'' if hotfixes == 1 else 's'} ({STATE})")
    return 0


if __name__ == "__main__":
    sys.exit(accept_ui() if "--accept-ui" in sys.argv else accept_watch() if "--accept" in sys.argv else main())
