"""The items dungeon quests ask for, for tools/wowhead/quest_drops.js, and folding its read in.

With no argument: prints the window.__questDropIds line, every item a dungeon quest asks for (EG Link's
objectives in data/quests/eglink.json, else pfQuest's items in data/quests/pfquest.json) that
data/dungeons/quest-drops.json hasn't read yet. --all prints them all, to read every one afresh.

With --merge <file>: folds a batch the receiver wrote (tools/wowhead/receive.py) into
data/dungeons/quest-drops.json and says how many are still to read. Then run tools/build_dungeons.py.

Run: python -I tools/wowhead/quest_drops.py [--all | --merge <file>]
"""
import json
import pathlib
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent.parent
OUT = ROOT / "data" / "dungeons" / "quest-drops.json"


def dungeon_quests():
    """Every quest the Dungeon guide lists: each dungeon's quests in Wowhead's zone read, and the class
    quests filed under their class (data/dungeons/class-quests.json)."""
    zones = json.loads((ROOT / "data" / "dungeons" / "wowhead.json").read_text(encoding="utf-8"))["zones"]
    ids = {q[0] for z in zones.values() for q in z.get("quests", [])}
    extra = ROOT / "data" / "dungeons" / "class-quests.json"
    if extra.exists():
        ids |= {q["row"][0] for q in json.loads(extra.read_text(encoding="utf-8"))["quests"].values()}
    return ids


def quest_items(qid):
    """The items quest `qid` asks for, in its objectives' order: EG Link's, else pfQuest's."""
    eg = quest_items.eg.get(str(qid)) or {}
    items = [o[1] for o in eg.get("obj") or [] if o[0] == "i"]
    if items:
        return items
    return [int(i) for i in (quest_items.pf.get(str(qid)) or {}).get("items", {})]


quest_items.eg = json.loads((ROOT / "data" / "quests" / "eglink.json").read_text(encoding="utf-8"))["quests"]
quest_items.pf = json.loads((ROOT / "data" / "quests" / "pfquest.json").read_text(encoding="utf-8"))["quests"]


def main():
    have = json.loads(OUT.read_text(encoding="utf-8")) if OUT.exists() else {"fetched": None, "items": {}}
    wanted = sorted({i for q in dungeon_quests() for i in quest_items(q)})
    if "--merge" in sys.argv:
        batch = json.loads(pathlib.Path(sys.argv[sys.argv.index("--merge") + 1]).read_text(encoding="utf-8"))
        have["items"].update(batch["items"])
        have["fetched"] = batch.get("fetched") or have["fetched"]
        OUT.write_text(json.dumps(have, indent=1, sort_keys=True) + "\n", encoding="utf-8")
        left = [i for i in wanted if str(i) not in have["items"]]
        print(f"{len(batch['items'])} read in this batch; {len(have['items'])} kept, {len(left)} still to read"
              + (f" (stopped: {batch['stopped']})" if batch.get("stopped") else ""))
        return
    ids = wanted if "--all" in sys.argv else [i for i in wanted if str(i) not in have["items"]]
    print(f"// {len(ids)} items, about {len(ids) * 10 // 60 + 1} minutes")
    print(f"window.__questDropIds = {json.dumps(ids)};")


if __name__ == "__main__":
    main()
