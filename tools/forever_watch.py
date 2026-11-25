"""The parts of tools/what_changed.py that read more than build numbers: the talent trees compared talent by
talent, wago.tools' hotfixes, and Wowhead's Forever news. Each part is given what was downloaded (a folder of
tables, a page, a feed) and gives back lines to print, so it can be tried on made-up tables and pages with no
network; what_changed.py does the downloading.
"""

import csv
import datetime
import html
import json
import pathlib
import re
import sys
import xml.etree.ElementTree as ET
from email.utils import parsedate_to_datetime

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import build_talents  # noqa: E402

ROOT = pathlib.Path(__file__).resolve().parent.parent

# The game tables build_talents.py lays the trees out from.
TALENT_TABLES = ["TraitNode", "TraitNodeEntry", "TraitNodeXTraitNodeEntry", "TraitDefinition", "TraitEdge",
                 "TraitNodeGroup", "TraitNodeGroupXTraitNode", "SkillLineXTraitTree", "Talent", "TalentTab"]
CLASS_NAMES = {1: "Warrior", 2: "Paladin", 3: "Hunter", 4: "Rogue", 5: "Priest", 7: "Shaman", 8: "Mage",
               9: "Warlock", 11: "Druid"}

# Words in a news title that mean the game's data may have moved: a title is flagged when one of its words
# starts with one of these (so "blueprint" also flags "Blueprints", "drop" also "Drops").
NEWS_WORDS = ["blueprint", "recipe", "pattern", "talent", "hotfix", "tuning", "vendor", "drop", "loot",
              "reputation", "quest", "profession", "class change"]

# wago.tools' own names for the hotfix page's region numbers: the Forever ones. The page lists every product's
# hotfixes, so only these rows are read.
FOREVER_REGIONS = {90: "Forever PTR", 91: "Forever US", 92: "Forever KR", 93: "Forever EU", 94: "Forever TW",
                   95: "Forever CN"}
# What the hotfix page is searched for (its search is one piece of text in each row's table name), and how many
# pages of 25 rows, newest first, are read for each at most. The Trait tables are the talents; SpellName,
# SkillLineAbility and ItemSparse are the spell and item tables jsal.ui ships rows of.
HOTFIX_SEARCHES = [("traitnode", 4), ("traitedge", 1), ("traitdefinition", 1), ("talent", 1),
                   ("spellname", 1), ("skilllineability", 1), ("itemsparse", 1)]
TALENT_HOTFIX_TABLES = {"TraitNode", "TraitNodeEntry", "TraitNodeXTraitNodeEntry", "TraitDefinition", "TraitEdge",
                        "TraitNodeGroup", "TraitNodeGroupXTraitNode", "Talent", "TalentTab"}
FALLBACK_DAYS = 8   # how far back "since the last run" reaches when there was none


class NotUnderstood(ValueError):
    """A page or feed whose shape isn't the one expected."""


# ---- the talent trees ----

def talents_of(trees):
    """build_talents.read_trees()' trees as one dict per node: class, tree, row, column, ranks, spell, arrow."""
    out = {}
    for class_id, class_trees in trees.items():
        for _, tree, talents in class_trees:
            for row, col, node, ranks, spell, need, need_ranks in talents:
                out[node] = {"class": class_id, "tree": tree, "row": row, "col": col, "ranks": ranks,
                             "spell": spell, "need": need, "needRanks": need_ranks}
    return out


def read_builds(text):
    """The ready-made builds in SuggestedBuilds.lua: id, class, name, for 60 or not, and the point order."""
    builds = []
    for m in re.finditer(r'id = "([^"]+)", class = (\d+),\s*name = "((?:[^"\\]|\\.)*)"(.*?)order = \{([^}]*)\}',
                         text, re.S):
        builds.append({"id": m.group(1), "class": int(m.group(2)), "name": m.group(3).replace('\\"', '"'),
                       "raid": "raid = true" in m.group(4),
                       "order": [int(x) for x in re.findall(r"\d+", m.group(5))]})
    return builds


def spell_names(path=ROOT / "data" / "spells" / "SpellName.csv"):
    try:
        with open(path, newline="", encoding="utf-8") as f:
            return {int(r["ID"]): r["Name_lang"] for r in csv.DictReader(f)}
    except (OSError, KeyError, ValueError):
        return {}


def _place(t):
    return f"row {t['row'] + 1}, column {t['col'] + 1}"


def compare_talents(old, new):
    """What changed per node between two talents_of() dicts: (node, old or None, new or None, what changed)."""
    changes = []
    for node in sorted(set(old) | set(new)):
        a, b = old.get(node), new.get(node)
        if a == b:
            continue
        if b is None:
            changes.append((node, a, b, ["removed"]))
            continue
        if a is None:
            changes.append((node, a, b, [f"added ({b['tree']}, {_place(b)}, {b['ranks']} "
                                         f"rank{'' if b['ranks'] == 1 else 's'})"]))
            continue
        what = []
        if a["ranks"] != b["ranks"]:
            what.append(f"ranks {a['ranks']} to {b['ranks']}")
        if a["tree"] != b["tree"] or a["class"] != b["class"]:
            what.append(f"moved from {a['tree']} to {b['tree']}")
        if (a["row"], a["col"]) != (b["row"], b["col"]):
            what.append(f"moved from {_place(a)} to {_place(b)}")
        if (a["need"], a["needRanks"]) != (b["need"], b["needRanks"]):
            if not b["need"]:
                what.append(f"no longer needs node {a['need']} (arrow removed)")
            elif not a["need"]:
                what.append(f"now needs node {b['need']} at {b['needRanks']} ranks (new arrow)")
            else:
                what.append(f"arrow changed: needed node {a['need']} at {a['needRanks']}, "
                            f"now node {b['need']} at {b['needRanks']}")
        if a["spell"] != b["spell"]:
            what.append(f"spell {a['spell']} to {b['spell']}")
        changes.append((node, a, b, what))
    return changes


def talent_name(node, t, names):
    spell = names.get(t["spell"]) or f"spell {t['spell']}"
    return f"{CLASS_NAMES.get(t['class'], 'class ' + str(t['class']))}, {t['tree']}: {spell} (node {node})"


def builds_using(node, builds, ranks=None):
    """The lines naming every ready-made build that spends a point on `node`, by class and name."""
    used = []
    for b in builds:
        points = b["order"].count(node)
        if points:
            kind = "for 60" if b["raid"] else "leveling"
            over = f", more than its {ranks} now" if ranks is not None and points > ranks else ""
            used.append(f"{CLASS_NAMES.get(b['class'], b['class'])} {b['name']} ({kind}, {points} "
                        f"point{'' if points == 1 else 's'}{over})")
    return ["used by: " + "; ".join(used)] if used else ["used by no ready-made build"]


def talent_lines(old, new, builds, names, old_build, new_build):
    """The report on two sets of trees: ([lines], changed)."""
    changes = compare_talents(old, new)
    if not changes:
        return [f"No talent changed between build {old_build} (what ships) and {new_build}"], False
    lines = [f"{len(changes)} talent{'' if len(changes) == 1 else 's'} changed between build {old_build} "
             f"(what ships) and {new_build}:"]
    for node, a, b, what in changes:
        lines.append(f"  {talent_name(node, a or b, names)}: {'; '.join(what)}")
        lines += ["    " + line for line in builds_using(node, builds, b["ranks"] if b else None)]
    return lines, True


def tables_differ(folder_a, folder_b, tables=TALENT_TABLES):
    """The tables whose rows differ between two folders (line endings aside)."""
    out = []
    for name in tables:
        texts = []
        for folder in (folder_a, folder_b):
            try:
                texts.append((pathlib.Path(folder) / (name + ".csv")).read_text(encoding="utf-8").replace("\r\n", "\n"))
            except OSError:
                texts.append(None)
        if texts[0] != texts[1]:
            out.append(name)
    return out


# ---- wago.tools' hotfixes ----

def parse_hotfix_page(text):
    """The rows on one hotfix page, and how many rows the search has in all. NotUnderstood if it isn't shaped
    as expected: the page's data is JSON in its `data-page` attribute."""
    m = re.search(r'data-page="([^"]*)"', text)
    if not m:
        raise NotUnderstood("no data-page")
    try:
        page = json.loads(html.unescape(m.group(1)))
        hotfixes = page["props"]["hotfixes"]
        rows, total = hotfixes["data"], hotfixes.get("total")
    except (ValueError, KeyError, TypeError) as e:
        raise NotUnderstood(f"no hotfix rows ({e})")
    need = {"push_id", "record_id", "status", "build", "table_name", "data", "created_at", "region_id"}
    if not isinstance(rows, list) or any(not isinstance(r, dict) or not need <= set(r) for r in rows):
        raise NotUnderstood("rows without the expected fields")
    return rows, total


def _flat(values):
    out = []
    for v in values:
        if isinstance(v, list):
            out += _flat(v)
        else:
            out.append(v)
    return out


def _lined_up(values, header, record):
    """A hotfix row's values in the shipped file's column order, or None if they can't be lined up: the ID is
    where the file has it, or first (a table whose ID isn't one of its stored columns)."""
    if len(values) != len(header):
        return None
    at = header.index("ID") if "ID" in header else 0
    if str(values[at]) == record:
        return values
    if str(values[0]) == record:
        return values[1:at + 1] + [values[0]] + values[at + 1:]
    return None


def _same(a, b):
    a, b = str(a), str(b)
    if a == b:
        return True
    try:
        return float(a) == float(b)
    except ValueError:
        return False


class Shipped:
    """The shipped CSV rows of each game table, by ID, read when first asked for."""

    def __init__(self, root=ROOT):
        self.root = pathlib.Path(root)
        self.tables = {}

    def get(self, name):
        if name not in self.tables:
            found = sorted(self.root.glob(f"data/*/{name}.csv"))
            # The talent folder first: it is what TalentData is built from.
            found.sort(key=lambda p: p.parent.name != "talents")
            table = None
            if found:
                with open(found[0], newline="", encoding="utf-8", errors="replace") as f:
                    reader = csv.reader(f)
                    header = next(reader, [])
                    at = header.index("ID") if "ID" in header else 0
                    table = (header, {row[at]: row for row in reader if len(row) > at})
            self.tables[name] = table
        return self.tables[name]


def talent_index(folder):
    """Which talent nodes each Trait table's row is about, from the tables in `folder`: (table, ID) -> nodes."""
    def rows(name):
        try:
            return build_talents.rows(name, folder)
        except OSError:
            return []
    index = {}
    for r in rows("TraitNode"):
        index[("TraitNode", r["ID"])] = {int(r["ID"])}
    entry_nodes = {}
    for r in rows("TraitNodeXTraitNodeEntry"):
        index[("TraitNodeXTraitNodeEntry", r["ID"])] = {int(r["TraitNodeID"])}
        entry_nodes.setdefault(r["TraitNodeEntryID"], set()).add(int(r["TraitNodeID"]))
    for entry, nodes in entry_nodes.items():
        index[("TraitNodeEntry", entry)] = nodes
    for r in rows("TraitNodeEntry"):
        index.setdefault(("TraitDefinition", r["TraitDefinitionID"]), set()).update(entry_nodes.get(r["ID"], ()))
    for r in rows("TraitEdge"):
        index[("TraitEdge", r["ID"])] = {int(r["LeftTraitNodeID"]), int(r["RightTraitNodeID"])}
    return index


def hotfix_findings(rows, since, shipped, index, talents):
    """What the Forever rows first seen after `since` (wago's "YYYY-MM-DD HH:MM:SS") change against what ships.
    Gives (findings, counts): per (table, record) that differs, the columns that do, each with every new value
    and where it was seen last, and whether other rows of the record still match; and counts of the rows read,
    the Forever ones, the ones that match what ships and the ones left aside."""
    counts = {"rows": 0, "forever": 0, "same": 0, "not shipped": 0, "other talents": 0, "not compared": 0}
    found, seen = {}, set()
    for r in rows:
        counts["rows"] += 1
        region = r.get("region_id")
        if region not in FOREVER_REGIONS or str(r.get("created_at") or "") <= since:
            continue
        counts["forever"] += 1
        table, record = str(r["table_name"]), str(r["record_id"])
        key = (table, record, json.dumps(r.get("data")), r.get("status"))
        if key in seen:   # the same row again, for another locale
            continue
        seen.add(key)
        talent = table in TALENT_HOTFIX_TABLES
        nodes = {n for n in index.get((table, record), ()) if n in talents}
        if talent and index.get((table, record)) and not nodes:
            counts["other talents"] += 1   # a talent jsal.ui's trees leave out
            continue
        have = shipped.get(table)
        if have is None:
            counts["not compared"] += 1
            continue
        header, by_id = have
        old = by_id.get(record)
        where = (str(r["created_at"]), FOREVER_REGIONS[region], str(r.get("locale") or ""))
        entry = found.setdefault((table, record), {"talent": talent, "nodes": nodes, "columns": {}, "same": False})
        data = r.get("data")
        if old is None:
            if talent and (r.get("status") == 1 and isinstance(data, list)):
                _note(entry["columns"], "(the whole row)", "absent", "added", where)
            else:
                counts["not shipped"] += 1
        elif r.get("status") == 2:
            _note(entry["columns"], "(the whole row)", "present", "removed", where)
        elif isinstance(data, list):
            values = _lined_up(_flat(data), header, record)
            if values is None or len(old) != len(header):
                counts["not compared"] += 1
                continue
            # A text column ships in English: another locale's row says it in its own words.
            english = str(r.get("locale") or "enUS") == "enUS"
            differ = [(header[i], old[i], values[i]) for i in range(len(old))
                      if not _same(old[i], values[i]) and (english or not header[i].endswith("_lang"))]
            if not differ:
                counts["same"] += 1
                entry["same"] = True
            for column, was, now in differ:
                _note(entry["columns"], column, was, now, where)
    return {k: v for k, v in found.items() if v["columns"]}, counts


def _note(columns, column, was, now, where):
    c = columns.setdefault(column, {"was": str(was), "now": {}})
    now = str(now)
    if now not in c["now"] or c["now"][now] < where:
        c["now"][now] = where


def hotfix_entries(found, talents, builds, names):
    """Each hotfix_findings() row as ((table, record), its lines, when it was seen last, about a talent or not),
    talents first."""
    out = []
    for (table, record), f in sorted(found.items(), key=lambda kv: (not kv[1]["talent"], kv[0])):
        what, last = [], ""
        for column, c in f["columns"].items():
            news = ", ".join(f"{now} ({w[1]}, {w[2]}, {w[0][:16]})" for now, w in
                             sorted(c["now"].items(), key=lambda kv: kv[1], reverse=True))
            what.append(f"{column} {c['was']} to {news}")
            last = max([last] + [w[0] for w in c["now"].values()])
        about = ""
        if f["nodes"]:
            node = sorted(f["nodes"])[0]
            about = ", " + talent_name(node, talents[node], names)
        elif table == "SpellName" and record.isdigit() and int(record) in names:
            about = f" ({names[int(record)]})"
        lines = [f"{table} {record}{about}: " + "; ".join(what)
                 + ("; other rows of it still match what ships" if f["same"] else "")]
        ranks = f["columns"].get("MaxRanks", {}).get("now", {}) if table == "TraitNodeEntry" else {}
        lowest = min((int(x) for x in ranks if x.isdigit()), default=None)
        for node in sorted(f["nodes"]):
            lines += ["  " + line for line in builds_using(node, builds, lowest)]
        out.append(((table, record), lines, last, f["talent"]))
    return out


def hotfix_tail(counts):
    tail = (f"{counts['forever']} Forever rows first seen since then ({counts['rows']} read): "
            f"{counts['same']} the same as what ships")
    words = {"other talents": "for talents jsal.ui's trees leave out", "not shipped": "for rows jsal.ui doesn't ship",
             "not compared": "not compared (columns don't line up)"}
    for label, said in words.items():
        if counts[label]:
            tail += f", {counts[label]} {said}"
    return tail


def _listed(groups, limit, more):
    lines = []
    for group in groups[:limit]:
        lines += group
    if len(groups) > limit:
        lines.append(f"... and {len(groups) - limit} more {more}")
    return lines


def hotfix_lines(found, counts, talents, builds, names, limit=12):
    """The report on hotfix_findings() alone, with nothing kept from before: ([lines], changed)."""
    groups = [lines for _, lines, _, _ in hotfix_entries(found, talents, builds, names)]
    return _listed(groups, limit, "rows that differ") + [hotfix_tail(counts)], bool(found)


def _cutoff(now, days=FALLBACK_DAYS):
    return (now or datetime.datetime.now(datetime.timezone.utc)) - datetime.timedelta(days=days)


def keep_hotfixes(state, entries, unattended=False, now=None, limit=12):
    """Adds this run's differing hotfix rows to the ones kept in `state` until accepted (what_changed.py
    --accept), and gives every kept one's lines: ([lines], changed). Unattended (the daily workflow, where no one
    accepts), a row is kept FALLBACK_DAYS days after it was seen last, then dropped."""
    kept = state.get("hotfix_pending")
    kept = kept if isinstance(kept, dict) else {}
    for (table, record), lines, last, talent in entries:
        kept[f"{table} {record}"] = {"lines": lines, "seen": last, "talent": talent}
    if unattended:
        cutoff = _cutoff(now).strftime("%Y-%m-%d %H:%M:%S")
        kept = {k: v for k, v in kept.items() if str(v.get("seen") or "") >= cutoff}
    state["hotfix_pending"] = kept
    order = sorted(kept.items(), key=lambda kv: (not kv[1].get("talent"), kv[0]))
    groups = [list(v.get("lines") or [k]) for k, v in order]
    lines = _listed(groups, limit, "rows that differ")
    if lines:
        lines.insert(0, f"{len(kept)} hotfixed row{'' if len(kept) == 1 else 's'} differ from what ships, "
                        "kept until accepted:")
    return lines, bool(kept)


# ---- Wowhead's Forever news ----

def parse_feed(data):
    """The feed's stories, newest first: number (from the guid), title, link, date. NotUnderstood if it isn't."""
    try:
        root = ET.fromstring(data)
    except ET.ParseError as e:
        raise NotUnderstood(f"not XML ({e})")
    items = []
    for item in root.iter("item"):
        title = (item.findtext("title") or "").strip()
        guid = item.findtext("guid") or item.findtext("link") or ""
        m = re.search(r"news=(\d+)", guid)
        try:
            when = parsedate_to_datetime(item.findtext("pubDate") or "")
        except (TypeError, ValueError):
            when = None
        if title and m:
            items.append({"id": int(m.group(1)), "title": title, "link": (item.findtext("link") or "").strip(),
                          "date": when})
    if not items:
        raise NotUnderstood("no stories")
    return sorted(items, key=lambda i: (i["date"].timestamp() if i["date"] else 0, i["id"]), reverse=True)


def flags_of(title):
    words = re.findall(r"[a-z]+", title.lower())
    text = " ".join(words)
    return [w for w in NEWS_WORDS
            if (" " in w and re.search(r"\b" + w, text)) or (" " not in w and any(x.startswith(w) for x in words))]


def news_lines(items, since_id, since_time):
    """The report on the stories after the last run (the highest story number then, or failing that a date):
    ([lines], newest story number, flagged count)."""
    new = [i for i in items if (i["id"] > since_id if since_id else (i["date"] is None or i["date"] >= since_time))]
    newest = max([i["id"] for i in items] + [since_id or 0])
    if not new:
        return ["No new story"], newest, 0
    lines, flagged = [], 0
    for i in new:
        flags = flags_of(i["title"])
        day = i["date"].strftime("%d %b") if i["date"] else "?"
        if flags:
            flagged += 1
            lines.append(f"[{', '.join(flags)}] {i['title']} ({day}) {i['link']}")
        else:
            lines.append(f"{i['title']} ({day})")
    lines.insert(0, f"{len(new)} new stor{'y' if len(new) == 1 else 'ies'}, {flagged} flagged as data that may "
                    "have moved:")
    return lines, newest, flagged


def news_watch(items, state, unattended=False, now=None):
    """The stories since the last run, with the flagged ones kept in `state` and listed on every run until
    accepted (what_changed.py --accept); unflagged ones are listed once. Unattended (the daily workflow), a
    flagged story is kept FALLBACK_DAYS days from its date, then dropped. Gives ([lines], changed)."""
    now = now or datetime.datetime.now(datetime.timezone.utc)
    since_id = state.get("news_seen")
    new = [i for i in items if (i["id"] > since_id if since_id else (i["date"] is None or i["date"] >= _cutoff(now)))]
    kept = state.get("news_pending")
    kept = kept if isinstance(kept, dict) else {}
    others = []
    for i in new:
        flags = flags_of(i["title"])
        if flags:
            kept[str(i["id"])] = {"title": i["title"], "link": i["link"], "flags": flags,
                                  "date": (i["date"] or now).isoformat()}
        else:
            others.append(i)
    if unattended:
        kept = {k: v for k, v in kept.items() if _when(v.get("date"), now) >= _cutoff(now)}
    state["news_pending"] = kept
    if items:
        state["news_seen"] = max([i["id"] for i in items] + [since_id or 0])
    lines = []
    if kept:
        lines.append(f"{len(kept)} flagged stor{'y' if len(kept) == 1 else 'ies'} (data may have moved), kept until "
                     "accepted:")
        for k, v in sorted(kept.items(), key=lambda kv: (_when(kv[1].get("date"), now), int(kv[0])), reverse=True):
            lines.append(f"[{', '.join(v.get('flags') or [])}] {v.get('title')} "
                         f"({_when(v.get('date'), now).strftime('%d %b')}) {v.get('link')}")
    if others:
        lines.append(f"{len(others)} other new stor{'y' if len(others) == 1 else 'ies'}:")
        lines += [f"  {i['title']} ({i['date'].strftime('%d %b') if i['date'] else '?'})" for i in others]
    return lines or ["No new story"], bool(kept)


def _when(text, now):
    try:
        when = datetime.datetime.fromisoformat(str(text))
        return when if when.tzinfo else when.replace(tzinfo=datetime.timezone.utc)
    except ValueError:
        return now


def accept_pending(state):
    """Records the kept flagged stories and hotfix rows as dealt with: how many of each there were."""
    news, hotfixes = len(state.get("news_pending") or {}), len(state.get("hotfix_pending") or {})
    state["news_pending"], state["hotfix_pending"] = {}, {}
    return news, hotfixes


# ---- the last run ----

def load_state(path):
    try:
        state = json.loads(pathlib.Path(path).read_text(encoding="utf-8"))
        return state if isinstance(state, dict) else {}
    except (OSError, ValueError):
        return {}


def save_state(path, state):
    try:
        pathlib.Path(path).write_text(json.dumps(state, indent=2) + "\n", encoding="utf-8")
        return True
    except OSError:
        return False


def fallback_since(now=None):
    now = now or datetime.datetime.now(datetime.timezone.utc)
    return now - datetime.timedelta(days=FALLBACK_DAYS)
