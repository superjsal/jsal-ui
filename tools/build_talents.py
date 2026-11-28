"""Builds jsalUI/Talents/TalentData.lua: every class's three Forever talent trees.

The tables come from the game's files for the Forever build jsal.ui targets,
as CSV (https://wago.tools/db2/<Table>/csv?build=<version>), in data/talents/.

Forever runs its talents on the newer talent system (TraitNode and friends),
so that's the source of truth: which talents exist, their ranks, spells,
positions, the three trees (groups) and the arrows (edges). Forever's files
still carry the classic Talent and TalentTab tables, but some of their
talents were replaced; they're used only to name and order each tree and to
line up the columns.

A talent Blizzard changed by hotfix, which no build's tables carry yet, is
corrected from data/talents/hotfix_corrections.json: each entry names the
node, the value the tables have and the one the game has now, and how that
was confirmed. Where the tables already say the new value, the build says
the entry can be removed.

Run: python -I tools/build_talents.py 1.60.1.70790
"""

import csv
import json
import pathlib
import statistics
import sys
from collections import Counter, defaultdict

ROOT = pathlib.Path(__file__).resolve().parent.parent
SRC = ROOT / "data" / "talents"
OUT = ROOT / "jsalUI" / "Talents" / "TalentData.lua"
CORRECTIONS = SRC / "hotfix_corrections.json"
REQUIRED_EDGE = "2"   # an arrow: the left talent is needed for the right one


def rows(name, src=SRC):
    with open(pathlib.Path(src) / f"{name}.csv", newline="", encoding="utf-8") as f:
        return list(csv.DictReader(f))


def grid_step(position_sets):
    """The grid's spacing: the most common gap between neighbouring positions."""
    gaps = Counter()
    for values in position_sets:
        values = sorted(set(values))
        gaps.update(round(b - a, -1) for a, b in zip(values, values[1:]))
    return gaps.most_common(1)[0][0]


def on_grid(members, nodes, step, top, bottom):
    """Talents placed far off their tree's grid are parked there out of sight
    (taken out of the game). This keeps the ones inside the rows every tree
    shares (top to bottom) and within two and a half columns of the tree's
    middle."""
    xs = statistics.median(float(nodes[n]["PosX"]) for n in members)
    return [n for n in members
            if abs(float(nodes[n]["PosX"]) - xs) <= 2.5 * step
            and top - step / 2 <= float(nodes[n]["PosY"]) <= bottom + step / 2]


def read_corrections(path=CORRECTIONS):
    """The confirmed hotfix corrections (hotfix_corrections.json). The file must be there and read: without it the
    build would quietly put the hotfixed talents back as the tables have them, so a missing or unreadable file
    stops the build. A file whose list is empty is fine."""
    path = pathlib.Path(path)
    try:
        corrections = json.loads(path.read_text(encoding="utf-8"))["corrections"]
        if not isinstance(corrections, list):
            raise ValueError('"corrections" is not a list')
        for c in corrections:
            if not isinstance(c, dict) or "node" not in c or not c.get("confirmed"):
                raise ValueError("an entry has no node or doesn't say how it was confirmed")
    except FileNotFoundError:
        raise SystemExit(f"build_talents: {path} is missing. It holds the talent hotfixes the tables don't carry; "
                         "restore it (an empty \"corrections\" list if there are none).")
    except (OSError, ValueError, KeyError, TypeError) as e:
        raise SystemExit(f"build_talents: {path} can't be read ({e.__class__.__name__}: {e}); fix it before building.")
    return corrections


def correct(corrections, tables):
    """Per node, the values the corrections put over the tables' (`tables[field](node)`, ranks or spell), and a
    line per correction saying what it did. A correction is applied only where the tables still say its "from":
    where they say its "to" they carry it now, and anything else is a change it wasn't written for, so the
    tables' value stands and the line says to check it."""
    fixed, notes = defaultdict(dict), []
    for c in corrections:
        node = int(c["node"])
        for field in ("ranks", "spell"):
            if field not in c:
                continue
            was, now = int(c[field]["from"]), int(c[field]["to"])
            have = tables[field](node)
            said = f"correction, node {node} {field} {was} to {now}"
            if have == now:
                notes.append(f"{said}: now in the tables, remove it from {CORRECTIONS.name}")
            elif have == was:
                fixed[node][field] = now
                notes.append(f"{said}: applied ({c['confirmed']})")
            else:
                notes.append(f"{said}: NOT applied, the tables say {have if have is not None else 'no such node'}; "
                             f"check it, then change or remove the entry")
    return fixed, notes


def first_entries(src=SRC):
    """Each node's first entry (its TraitNodeEntry row: ranks and definition), and each definition's spell."""
    definition_spell = {int(r["ID"]): int(r["SpellID"]) for r in rows("TraitDefinition", src)}
    entries = {int(r["ID"]): r for r in rows("TraitNodeEntry", src)}
    node_entry = {}
    for r in sorted(rows("TraitNodeXTraitNodeEntry", src), key=lambda r: int(r["_Index"])):
        node_entry.setdefault(int(r["TraitNodeID"]), entries.get(int(r["TraitNodeEntryID"])))
    return node_entry, definition_spell


def entry_ids(trees, src=SRC):
    """Per talent in `trees` (read_trees()), its first entry's ID: the game says a talent's text at a rank by it
    (C_Traits.GetTraitDescription), and for a class you aren't it has no live entry to give. 0 where the entry's
    spell isn't the one the talent shows (a hotfix put another spell in its place), so the text never names the
    talent that was there."""
    node_entry, definition_spell = first_entries(src)
    out = {}
    for class_trees in trees.values():
        for _, _, talents in class_trees:
            for _, _, node, _, spell, _, _ in talents:
                e = node_entry.get(node)
                same = e and definition_spell.get(int(e["TraitDefinitionID"])) == spell
                out[node] = int(e["ID"]) if same else 0
    return out


def read_trees(src=SRC, corrections=None):
    """Every class's trees from the talent tables in `src`: per class ID, (order, name, talents) per tree, each
    talent (row, column, node, ranks, spell, needed node, its ranks); and a line per tree saying how it was laid
    out, then a line per hotfix correction. The corrections (read_corrections() unless given) are put over the
    tables where they still say the old value. tools/what_changed.py reads a newer build's tables with it, to
    compare them talent by talent: with the corrections on both sides, a build that now carries one isn't a
    change."""
    def table(name):
        return rows(name, src)

    nodes = {int(r["ID"]): r for r in table("TraitNode")}

    # Each node's first entry: its ranks and its spell.
    node_entry, definition_spell = first_entries(src)

    def spell_of(node):
        e = node_entry.get(node)
        return definition_spell.get(int(e["TraitDefinitionID"]), 0) if e else 0

    def table_ranks(node):
        e = node_entry.get(node)
        return int(e["MaxRanks"]) if e else None

    fixed, notes = correct(read_corrections() if corrections is None else corrections,
                           {"ranks": table_ranks, "spell": lambda n: spell_of(n) if n in node_entry else None})

    # The ranks and spell a talent shows: the tables', or a correction's. The layout keeps to the tables'
    # spells, which are the ones the classic tables match.
    def ranks_now(node):
        return fixed[node].get("ranks", table_ranks(node)) if node in fixed else table_ranks(node)

    def spell_now(node):
        return fixed[node].get("spell", spell_of(node)) if node in fixed else spell_of(node)

    # The classic tables, matched by spell, for names, order and columns.
    tabs = {int(r["ID"]): r for r in table("TalentTab")}
    classic_by_spell = {}
    for t in table("Talent"):
        for i in range(9):
            s = int(t[f"SpellRank_{i}"])
            if s:
                classic_by_spell[s] = t

    # Groups: a tree's three talent trees are its largest groups that sit
    # inside no other group.
    group_tree = {int(r["ID"]): int(r["TraitTreeID"]) for r in table("TraitNodeGroup")}
    group_nodes = defaultdict(set)
    for r in table("TraitNodeGroupXTraitNode"):
        group_nodes[int(r["TraitNodeGroupID"])].add(int(r["TraitNodeID"]))

    edges = [(int(e["LeftTraitNodeID"]), int(e["RightTraitNodeID"])) for e in table("TraitEdge") if e["Type"] == REQUIRED_EDGE]
    pairs = set(edges)
    needs = {}
    for a, b in edges:
        if (b, a) not in pairs:   # two-way arrows aren't a requirement
            needs[b] = a

    class_trees = sorted({int(r["TraitTreeID"]) for r in table("SkillLineXTraitTree")})
    step = grid_step(
        [float(r["PosY"]) for r in nodes.values() if int(r["TraitTreeID"]) == t] for t in class_trees
    )
    # The rows: positions that most class trees use.
    row_use = Counter()
    for t in class_trees:
        row_use.update({float(r["PosY"]) for r in nodes.values() if int(r["TraitTreeID"]) == t})
    shared = [y for y, count in row_use.items() if count > len(class_trees) / 2]
    row_top, row_bottom = min(shared), max(shared)
    out, report = {}, []
    for tree in class_trees:
        tree_nodes = {n for n, r in nodes.items() if int(r["TraitTreeID"]) == tree and spell_of(n)}
        groups = [g for g, t in group_tree.items() if t == tree and group_nodes[g] & tree_nodes]
        top = [g for g in groups if not any(g != h and group_nodes[g] < group_nodes[h] for h in groups)]
        top = sorted(top, key=lambda g: -len(group_nodes[g]))[:3]
        trees = []
        for g in top:
            everything = sorted(group_nodes[g] & tree_nodes)
            members = on_grid(everything, nodes, step, row_top, row_bottom)
            parked = len(everything) - len(members)
            classic = [classic_by_spell[spell_of(n)] for n in members if spell_of(n) in classic_by_spell]
            tab = tabs[Counter(int(c["TabID"]) for c in classic).most_common(1)[0][0]]
            mask = int(tab["ClassMask"])
            y0 = row_top
            x0 = min(float(nodes[n]["PosX"]) for n in members)
            def cell(n):
                return (round((float(nodes[n]["PosY"]) - y0) / step), round((float(nodes[n]["PosX"]) - x0) / step))
            # Line the columns up with the classic layout where talents match,
            # in case a tree leaves its first column empty.
            shift = [int(classic_by_spell[spell_of(n)]["ColumnIndex"]) - cell(n)[1]
                     for n in members if spell_of(n) in classic_by_spell]
            offset = round(statistics.median(shift)) if shift else 0
            talents = []
            for n in members:
                row, col = cell(n)
                col += offset
                need = needs.get(n, 0) if needs.get(n, 0) in members else 0
                need_ranks = ranks_now(need) if need else 0
                talents.append((row, col, n, ranks_now(n), spell_now(n), need, need_ranks))
            talents.sort()
            trees.append((int(tab["OrderIndex"]), tab["Name_lang"], talents))
            rows_used = max(t[0] for t in talents) + 1
            cols_used = max(t[1] for t in talents) + 1
            report.append(f"{tab['Name_lang']:>14}: {len(members)} talents ({parked} parked), "
                          f"{rows_used} rows, {cols_used} columns (shift {offset})")
        trees.sort()
        out[mask.bit_length()] = trees
    return out, report + notes


def main():
    build = sys.argv[1] if len(sys.argv) > 1 else "unknown"
    out, report = read_trees()
    entry = entry_ids(out)

    lines = [
        "-- Every class's three Forever talent trees, from the game's own talent",
        f"-- tables (build {build}); regenerated by the build, not by hand. Per",
        "-- class ID, the trees in order; per talent: node, row, column, ranks,",
        "-- spell, the talent it needs (node) at how many ranks, or 0, and its",
        "-- entry, which the game says its text at a rank by, or 0.",
        "local _, ns = ...",
        "",
        "ns.TalentData = {",
    ]
    for class_id in sorted(out):
        lines.append(f"    [{class_id}] = {{")
        for _, name, talents in out[class_id]:
            lines.append(f'        {{ name = "{name}", talents = {{')
            for row, col, n, ranks, spell, need, need_ranks in talents:
                lines.append(f"            {{ {n}, {row}, {col}, {ranks}, {spell}, {need}, {need_ranks}, {entry[n]} }},")
            lines.append("        } },")
        lines.append("    },")
    lines += ["}", ""]
    OUT.write_text("\n".join(lines), encoding="utf-8", newline="\n")
    print(f"{len(out)} classes -> {OUT.relative_to(ROOT)}")
    for line in report:
        print("  " + line)


if __name__ == "__main__":
    main()
