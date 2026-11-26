"""Prints the window.__soldIds line for tools/wowhead/sold.js, and folds what it read into data/gear/wowhead-sold.json.

The pieces to read: those in data/gear/wowhead-items.json bought from a vendor first (source 5 first) whose lists
name no vendor (an empty sourcemore), above item level LOW, leaving out the ones wowhead-sold.json has. Their pages
say only which cities sell them ("This item can be purchased in Ironforge (6) and Orgrimmar (2)").

Run: python -I tools/wowhead/sold.py [--all]
     python -I tools/wowhead/sold.py --merge <the batch file receive.py wrote>
"""
import json
import pathlib
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent.parent
ITEMS = ROOT / "data" / "gear" / "wowhead-items.json"
SOLD = ROOT / "data" / "gear" / "wowhead-sold.json"
LOW = 25


def wanted(items, have):
    """The item IDs to read, in order."""
    return sorted(x[0] for x in items
                  if x[10] and x[10][0] == 5 and not x[11] and x[4] > LOW and str(x[0]) not in have)


def save(data):
    lines = ",\n".join(f"{json.dumps(i)}:{json.dumps(v, sort_keys=True)}"
                       for i, v in sorted(data["items"].items(), key=lambda kv: int(kv[0])))
    head = {k: v for k, v in data.items() if k != "items"}
    text = "{" + "".join(f"{json.dumps(k)}:{json.dumps(v)},\n" for k, v in head.items()) + "\"items\":{\n" + lines + "\n}}\n"
    SOLD.write_text(text, encoding="utf-8", newline="\n")


def merge(path):
    batch = json.loads(pathlib.Path(path).read_text(encoding="utf-8"))
    data = json.loads(SOLD.read_text(encoding="utf-8")) if SOLD.exists() else {"items": {}}
    for item_id, read in batch["items"].items():
        entry = {"fetched": batch["fetched"]}
        if read.get("missing"):
            entry["missing"] = True
        elif read.get("zones"):
            entry["zones"] = {str(z): {"n": v["n"], "side": v.get("side", 0)} for z, v in read["zones"].items()}
        data["items"][str(item_id)] = entry
    data["fetched"] = batch["fetched"]
    if batch.get("stopped"):
        data["stopped"] = batch["stopped"]
    else:
        data.pop("stopped", None)
    save(data)
    items = json.loads(ITEMS.read_text(encoding="utf-8"))["items"]
    left = wanted(items, data["items"])
    print(f"{len(batch['items'])} read, {len(data['items'])} in all; stopped: {data.get('stopped')}; still to read: {len(left)}")


def main():
    args = sys.argv[1:]
    if "--merge" in args:
        return merge(args[args.index("--merge") + 1])
    have = {}
    if SOLD.exists() and "--all" not in args:
        have = json.loads(SOLD.read_text(encoding="utf-8"))["items"]
    ids = wanted(json.loads(ITEMS.read_text(encoding="utf-8"))["items"], have)
    print(f"// {len(ids)} items")
    print(f"window.__soldIds = {json.dumps(ids)};")


if __name__ == "__main__":
    main()
