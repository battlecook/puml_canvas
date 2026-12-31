#!/usr/bin/env python3
"""Compare puml_canvas output with the official PlantUML SVGs.

  compare.py OURS_DIR OFFICIAL_DIR [--verbose]

OURS_DIR comes from render_corpus.dart. OFFICIAL_DIR holds the SVGs from
  java -jar plantuml.jar -Playout=smetana -tsvg -o OFFICIAL_DIR OURS_DIR/*.puml
Reports parse failures, words missing from our output and size ratios.
"""
import collections, glob, json, os, re, sys
import xml.etree.ElementTree as ET


def words(texts):
    return collections.Counter(re.findall(r"\w+", " ".join(texts).replace("\xa0", " ")))


def main():
    ours, official = sys.argv[1:3]
    verbose = "--verbose" in sys.argv
    stats = collections.defaultdict(lambda: collections.Counter())
    rows = []
    for path in sorted(glob.glob(os.path.join(ours, "*.json"))):
        ident = os.path.basename(path)[:-5]
        kind = ident.rsplit("-", 1)[0]
        info = json.load(open(path))
        st = stats[kind]
        st["n"] += 1
        svg = os.path.join(official, ident + ".svg")
        if not os.path.exists(svg):
            st["no_ref"] += 1
            rows.append((ident, "NO-REF", info["name"], ""))
            continue
        # PlantUML can emit control characters that XML forbids.
        raw = open(svg, encoding="utf-8").read()
        root = ET.fromstring(re.sub(r"[\x00-\x08\x0b\x0c\x0e-\x1f]", "", raw))
        texts = ["".join(e.itertext()) for e in root.iter() if e.tag.endswith("}text")]
        if any("Syntax Error" in t or "cannot be parsed" in t for t in texts):
            st["ref_err"] += 1
            rows.append((ident, "REF-ERR", info["name"], ""))
            continue
        if "error" in info:
            st["fail"] += 1
            rows.append((ident, "FAIL", info["name"], info["error"][:160]))
            continue
        ref, got = words(texts), words(info["texts"])
        # Compare per character run so differing word-splits do not count.
        blob = "".join(re.findall(r"\w+", " ".join(info["texts"])))
        missing = [w for w in ref if w not in got and w not in blob]
        extra = [w for w in got if w not in ref and w not in "".join(ref)
                 and w not in "".join(re.findall(r"\w+", " ".join(texts)))]
        _, _, w, h = map(float, root.get("viewBox").split())
        rw, rh = info["w"] / w, info["h"] / h
        if missing: st["missing"] += 1
        if extra: st["extra"] += 1
        off = not (0.75 <= rw <= 1.33 and 0.75 <= rh <= 1.33)
        if off: st["size_off"] += 1
        if not (missing or extra or off): st["ok"] += 1
        else:
            rows.append((ident, "DIFF", info["name"],
                         f"size x{rw:.2f} y{rh:.2f} missing={missing[:12]} extra={extra[:8]}"))
    cols = ["n", "ok", "fail", "missing", "extra", "size_off", "ref_err", "no_ref"]
    print("kind".ljust(12) + "".join(c.rjust(9) for c in cols))
    total = collections.Counter()
    for kind, st in stats.items():
        total.update(st)
        print(kind.ljust(12) + "".join(str(st[c]).rjust(9) for c in cols))
    print("TOTAL".ljust(12) + "".join(str(total[c]).rjust(9) for c in cols))
    if verbose:
        for r in rows: print(" | ".join(r))


main()
