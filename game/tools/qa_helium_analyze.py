#!/usr/bin/env python3
"""Analyze 60 Hz & 120 Hz qa_helium_suite.gd JSON reports.

Computes cross-rate parity, ranks failing/divergent cases by distance from
reference dojo footage (honoring PLAYBOOK.md fidelity tags), and emits a compact
ranked JSON summary plus Markdown tables ready for docs/qa/helium_findings.md.
"""

import argparse
import json
from collections import Counter, defaultdict
from pathlib import Path

FIDELITY_WEIGHT = {
    "REFERENCE": 1.00,
    "PROTOTYPE": 0.85,
    "BORROWED-FITS": 0.80,
    "UNKNOWN-MEASURE": 0.0,
    "BORROWED-DROP": 0.0,
}
SEVERITY_BONUS = {
    "CRITICAL": 12.0,
    "DIFF": 0.0,
    "PASS": 0.0,
    "OBSERVE": 0.0,
}


def load_report(path: Path) -> dict:
    return json.loads(path.read_text(encoding="utf-8"))


def rank_key(case: dict) -> float:
    tag = case.get("fidelity_tag", "REFERENCE")
    status = case.get("status", "PASS")
    if status in ("PASS", "OBSERVE") or tag in ("UNKNOWN-MEASURE", "BORROWED-DROP"):
        return -1.0
    base = float(case.get("deviation_score", 0.0))
    return round(base * FIDELITY_WEIGHT.get(tag, 0.75) + SEVERITY_BONUS.get(status, 0.0), 2)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--hz60", type=Path, required=True)
    parser.add_argument("--hz120", type=Path, required=True)
    parser.add_argument("--out-json", type=Path, required=True)
    parser.add_argument("--out-md", type=Path, help="Optional raw markdown tables output")
    args = parser.parse_args()

    r60 = load_report(args.hz60)
    r120 = load_report(args.hz120)
    map60 = {c["id"]: c for c in r60["cases"]}
    map120 = {c["id"]: c for c in r120["cases"]}

    all_ids = list(map120.keys())
    for cid in map60:
        if cid not in map120:
            all_ids.append(cid)

    cross_flips = []
    ranked = []
    observe_cases = []
    by_playbook = defaultdict(list)
    pillar_stats = defaultdict(lambda: Counter())

    for cid in all_ids:
        c120 = map120.get(cid)
        c60 = map60.get(cid)
        primary = c120 or c60
        p = primary["pillar"]
        st120 = c120["status"] if c120 else "MISSING"
        st60 = c60["status"] if c60 else "MISSING"
        pillar_stats[p]["total"] += 1
        pillar_stats[p][st120] += 1
        if c60 and c120 and st60 != st120:
            cross_flips.append({
                "id": cid,
                "pillar": p,
                "title": primary["title"],
                "status_60": st60,
                "status_120": st120,
                "ours_60": c60["ours_value"],
                "ours_120": c120["ours_value"],
            })
        if primary["fidelity_tag"] == "UNKNOWN-MEASURE" or primary["status"] == "OBSERVE":
            observe_cases.append({
                "id": cid,
                "pillar": p,
                "title": primary["title"],
                "fidelity_tag": primary["fidelity_tag"],
                "retail_value": primary["retail_value"],
                "ours_60": c60["ours_value"] if c60 else None,
                "ours_120": c120["ours_value"] if c120 else None,
                "notes": primary.get("notes", ""),
            })
            continue
        if primary["status"] == "PASS":
            continue
        rk = rank_key(primary)
        row = {
            "id": cid,
            "pillar": p,
            "title": primary["title"],
            "playbook_id": primary.get("playbook_id", ""),
            "fidelity_tag": primary["fidelity_tag"],
            "status_120": st120,
            "status_60": st60,
            "stage": primary.get("stage", ""),
            "retail_ref": primary.get("retail_ref", ""),
            "retail_value": primary.get("retail_value"),
            "ours_120": c120["ours_value"] if c120 else None,
            "ours_60": c60["ours_value"] if c60 else None,
            "delta_120": c120["delta"] if c120 else None,
            "delta_60": c60["delta"] if c60 else None,
            "deviation_score": primary["deviation_score"],
            "rank_score": rk,
            "notes": primary.get("notes", ""),
        }
        ranked.append(row)
        pb = row["playbook_id"] or "OTHER"
        by_playbook[pb].append(row)

    ranked.sort(key=lambda r: (-r["rank_score"], -r["deviation_score"], r["id"]))

    # Pick top 10 distinct defect themes (max 1 representative per playbook_id
    # unless needed to reach 10, so the SBS pack covers 10 distinct bugs!).
    top10_distinct = []
    seen_pb = set()
    for row in ranked:
        key = row["playbook_id"] or row["id"]
        if key in seen_pb:
            continue
        seen_pb.add(key)
        top10_distinct.append(row)
        if len(top10_distinct) == 10:
            break
    if len(top10_distinct) < 10:
        used_ids = {r["id"] for r in top10_distinct}
        for row in ranked:
            if row["id"] in used_ids:
                continue
            top10_distinct.append(row)
            if len(top10_distinct) == 10:
                break

    playbook_summary = []
    for pb, rows in by_playbook.items():
        rows_sorted = sorted(rows, key=lambda r: -r["rank_score"])
        playbook_summary.append({
            "playbook_id": pb,
            "count": len(rows),
            "critical": sum(1 for r in rows if r["status_120"] == "CRITICAL"),
            "diff": sum(1 for r in rows if r["status_120"] == "DIFF"),
            "max_rank_score": rows_sorted[0]["rank_score"],
            "top_case_id": rows_sorted[0]["id"],
            "top_title": rows_sorted[0]["title"],
        })
    playbook_summary.sort(key=lambda d: (-d["max_rank_score"], -d["count"], d["playbook_id"]))

    out = {
        "summary_60": r60["summary"],
        "summary_120": r120["summary"],
        "total_cases": len(all_ids),
        "pillar_stats_120": {k: dict(v) for k, v in pillar_stats.items()},
        "cross_rate_flips": cross_flips,
        "failing_total": len(ranked),
        "playbook_summary": playbook_summary,
        "top10_distinct": top10_distinct,
        "top40_cases": ranked[:40],
        "all_failing_cases": ranked,
        "observe_cases": observe_cases,
    }
    args.out_json.parent.mkdir(parents=True, exist_ok=True)
    args.out_json.write_text(json.dumps(out, indent=2) + "\n", encoding="utf-8")

    print(f"TOTAL={len(all_ids)} FAILING={len(ranked)} OBSERVE={len(observe_cases)} CROSS_FLIPS={len(cross_flips)}")
    print("60Hz:", r60["summary"]["pass_count"], "PASS /", r60["summary"]["diff_count"], "DIFF /",
          r60["summary"]["critical_count"], "CRIT /", r60["summary"]["observe_count"], "OBS")
    print("120Hz:", r120["summary"]["pass_count"], "PASS /", r120["summary"]["diff_count"], "DIFF /",
          r120["summary"]["critical_count"], "CRIT /", r120["summary"]["observe_count"], "OBS")
    print("\n=== PLAYBOOK GROUPED ===")
    for d in playbook_summary:
        print(f"  {d['playbook_id']:6s}  score={d['max_rank_score']:5.1f}  n={d['count']:3d} "
              f"(crit={d['critical']:2d}, diff={d['diff']:2d})  {d['top_title']}")
    print("\n=== TOP 10 DISTINCT ===")
    for i, r in enumerate(top10_distinct, 1):
        print(f"  {i:2d}. [{r['status_120']:8s}] {r['playbook_id']:5s} {r['rank_score']:5.1f} "
              f"{r['fidelity_tag']:13s} {r['id']} :: {r['title']}")

    if args.out_md:
        lines = []
        lines.append("## Summary by Pillar (120 Hz)")
        lines.append("| Pillar | Total | PASS | DIFF | CRITICAL | OBSERVE |")
        lines.append("|---|---:|---:|---:|---:|---:|")
        for p in sorted(pillar_stats.keys()):
            c = pillar_stats[p]
            lines.append(f"| `{p}` | {c['total']} | {c['PASS']} | {c['DIFF']} | {c['CRITICAL']} | {c['OBSERVE']} |")
        lines.append("")
        lines.append("## Grouped by PLAYBOOK ID")
        lines.append("| Playbook ID | Max Score | Failing Cases | CRITICAL | DIFF | Worst Representative |")
        lines.append("|---|---:|---:|---:|---:|---|")
        for d in playbook_summary:
            lines.append(
                f"| `{d['playbook_id']}` | {d['max_rank_score']:.1f} | {d['count']} | "
                f"{d['critical']} | {d['diff']} | `{d['top_case_id']}` — {d['top_title']} |"
            )
        args.out_md.write_text("\n".join(lines) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
