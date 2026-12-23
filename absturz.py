"""Kurzfassung eines Absturzberichts: Grund und oberste Aufrufe."""
import json, sys
j = json.loads(open(sys.argv[1]).read().split("\n", 1)[1])
print(j.get("exception"), j.get("termination", {}).get("indicator"), j.get("asi"))
bilder = j["usedImages"]
for name, liste in (("Ausnahme", j.get("lastExceptionBacktrace", [])), ("Faden", next(t for t in j["threads"] if t.get("triggered"))["frames"])):
    print(name)
    for f in liste[:28]:
        print("  ", bilder[f["imageIndex"]].get("name"), f.get("symbol"))
