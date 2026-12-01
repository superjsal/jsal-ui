"""Blizzard's hotfixes to recipes and items that the sources the builds read don't carry yet.

The game's tables come from wago.tools at a build (data/professions, data/gear), and a hotfix pushed after it isn't
in them: fetching the same build again brings the old rows back. Wowhead's lists (data/gear/wowhead-items.json) can
lag too. data/hotfix_corrections.json names each such change, and tools/build_professions.py and
tools/build_gear.py put it over the rows they read, so a fresh fetch can't undo it.

Each entry names its source file and its row (`key`: the column, or Wowhead's field, and the value that finds it),
then either `change`, a {"from": the source's value, "to": the game's} for each column, put over the row only where
the source still says "from", or `add`, a row the source lacks (the key and these columns). Each entry also says
`hotfix` (the date Blizzard pushed it) and `source` (where the new value was read). Values are IDs and numbers.

What each entry did is printed, one line a column: "applied"; "no longer needed" where the source says "to" (or
already has the added row) itself, so the entry can be taken out; "NOT applied" where the source says something
else, to be checked. None of these stops a build. A missing or unreadable corrections file does: without it a
build would quietly put the old rows back (an empty "corrections" list is fine).
"""

import json
import pathlib

ROOT = pathlib.Path(__file__).resolve().parent.parent
FILE = ROOT / "data" / "hotfix_corrections.json"
_read = {}


def read(path=FILE):
    """The corrections, read once a run. A missing or unreadable file, or an entry that doesn't name its file, row,
    change, hotfix date and source, stops the build."""
    path = pathlib.Path(path)
    if path in _read:
        return _read[path]
    try:
        corrections = json.loads(path.read_text(encoding="utf-8"))["corrections"]
        if not isinstance(corrections, list):
            raise ValueError('"corrections" is not a list')
        for c in corrections:
            if not isinstance(c, dict) or not c.get("file") or not isinstance(c.get("key"), dict) \
                    or len(c["key"]) != 1:
                raise ValueError("an entry doesn't name its file and its row (one key column)")
            if not c.get("hotfix") or not c.get("source"):
                raise ValueError(f"the entry for {c['file']} {c['key']} doesn't say its hotfix date and source")
            if not (isinstance(c.get("change"), dict) and c["change"]) and not (isinstance(c.get("add"), dict)
                                                                                 and c["add"]):
                raise ValueError(f"the entry for {c['file']} {c['key']} has no change and nothing to add")
            for column, fix in (c.get("change") or {}).items():
                if not isinstance(fix, dict) or "from" not in fix or "to" not in fix:
                    raise ValueError(f"the entry for {c['file']} {c['key']} gives {column} no from and to")
    except FileNotFoundError:
        raise SystemExit(f"hotfixes: {path} is missing. It holds the hotfixes the game's tables and Wowhead's lists "
                         "don't carry; restore it (an empty \"corrections\" list if there are none).")
    except (OSError, ValueError, KeyError, TypeError) as e:
        raise SystemExit(f"hotfixes: {path} can't be read ({e.__class__.__name__}: {e}); fix it before building.")
    _read[path] = corrections
    return corrections


def _same(have, value):
    return have is not None and str(have) == str(value)


def fix(rows, file, fields=None, corrections=None, say=print):
    """Puts the corrections for `file` (as the entries name it, "data/professions/SpellReagents.csv") over `rows`,
    in place, and returns them. A row is a dict (csv.DictReader's, values as text) or, with `fields` (Wowhead's
    field names, in order), a list. A changed value keeps the row's kind: text in a CSV row, a number in a list.
    Says a line for each column of each entry; returns the rows whatever the entries found."""
    corrections = read() if corrections is None else corrections
    mine = [c for c in corrections if c["file"] == file]
    if not mine:
        return rows
    index = {name: i for i, name in enumerate(fields)} if fields else None

    def get(row, column):
        if index is None:
            return row.get(column)
        i = index.get(column)
        return row[i] if i is not None and i < len(row) else None

    def put(row, column, value):
        if index is None:
            row[column] = str(value)
        else:
            row[index[column]] = value

    name = file.rsplit("/", 1)[-1]
    for c in mine:
        (column, value), = c["key"].items()
        found = [r for r in rows if _same(get(r, column), value)]
        where = f"hotfix {c['hotfix']}, {name} {column} {value}"
        if "add" in c:
            if not found:
                if index is None:
                    row = {k: "" for k in (rows[0].keys() if rows else [])}
                    row.update({k: str(v) for k, v in c["add"].items()})
                    row[column] = str(value)
                else:
                    row = [None] * len(fields)
                    for k, v in list(c["add"].items()) + [(column, value)]:
                        row[index[k]] = v
                rows.append(row)
                say(f"{where}, added ({c['source']})")
            elif all(_same(get(found[0], k), v) for k, v in c["add"].items()):
                say(f"{where}: no longer needed, the source has this row now; take it out of {FILE.name}")
            else:
                say(f"{where}: NOT applied, the source has a row {column} {value} that differs; check it, then "
                    "change or remove the entry")
            continue
        for field, change in c.get("change", {}).items():
            said = f"{where}, {field} {change['from']} to {change['to']}"
            if not found:
                say(f"{said}: NOT applied, the source has no such row; check it, then change or remove the entry")
                continue
            have = get(found[0], field)
            if _same(have, change["to"]):
                say(f"{said}: no longer needed, the source says {change['to']} now; take it out of {FILE.name}")
            elif _same(have, change["from"]):
                for r in found:
                    put(r, field, change["to"])
                say(f"{said}: applied ({c['source']})")
            else:
                say(f"{said}: NOT applied, the source says {have}; check it, then change or remove the entry")
    return rows
