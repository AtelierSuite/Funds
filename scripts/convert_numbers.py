#!/usr/bin/env python3
"""Convert Apple Numbers Transactions.numbers into clean CSVs for Funds CSVImporter."""

from __future__ import annotations

import argparse
import csv
import re
from datetime import datetime
from pathlib import Path

from numbers_parser import Document

CATEGORY_ALIASES = {
    "交通": "交通出行",
}


def normalize_date(val) -> str:
    if isinstance(val, datetime):
        return val.strftime("%Y-%m-%d %H:%M:%S")
    if val is None:
        return ""
    s = str(val).strip()
    m = re.match(r"(\d{4})年(\d{1,2})月(\d{1,2})日\s*(\d{1,2}):(\d{2}):(\d{2})", s)
    if m:
        y, mo, d, h, mi, se = map(int, m.groups())
        return f"{y:04d}-{mo:02d}-{d:02d} {h:02d}:{mi:02d}:{se:02d}"
    s = s.replace("-9-31", "-9-30").replace("/9/31", "/9/30")
    return s


def convert_numbers(input_path: Path, out_dir: Path) -> None:
    doc = Document(str(input_path))
    out_dir.mkdir(parents=True, exist_ok=True)

    # 1. Budget sheet
    if "Budget" in [s.name for s in doc.sheets]:
        bt = doc.sheets["Budget"].tables[0]
        budget_csv = out_dir / "Budget_converted.csv"
        with budget_csv.open("w", newline="", encoding="utf-8") as f:
            writer = csv.writer(f)
            writer.writerow(["分类", "预算", "备注"])
            for r in range(1, bt.num_rows):
                cat = bt.cell(r, 0).value
                budget = bt.cell(r, 1).value
                note = bt.cell(r, 4).value if bt.num_cols > 4 else ""
                if not cat or str(cat).strip().lower() == "total":
                    continue
                writer.writerow([str(cat).strip(), budget or 0, str(note or "").strip()])
        print(f"Wrote {budget_csv}")

    # 2. Transactions + Backup sheets
    tx_csv = out_dir / "Transactions_converted.csv"
    seen: set[tuple] = set()
    written = 0
    with tx_csv.open("w", newline="", encoding="utf-8") as f:
        writer = csv.writer(f)
        writer.writerow(["日期", "类型", "金额", "分类", "备注"])
        for sname in ["Transactions", "Backup"]:
            if sname not in [s.name for s in doc.sheets]:
                continue
            t = doc.sheets[sname].tables[0]
            for r in range(1, t.num_rows):
                d_val, tp_val, amt_val, cat_val, note_val = [
                    t.cell(r, c).value if c < t.num_cols else None for c in range(5)
                ]
                if d_val is None or amt_val is None:
                    continue
                kind = str(tp_val or "支出").strip()
                if kind == "支付":
                    kind = "支出"
                if kind != "支出":
                    continue
                date_str = normalize_date(d_val)
                cat = CATEGORY_ALIASES.get(str(cat_val or "其他").strip(), str(cat_val or "其他").strip())
                note = str(note_val or "").strip()
                key = (date_str[:10], str(amt_val), cat, note)
                if key in seen:
                    continue
                seen.add(key)
                writer.writerow([date_str, kind, amt_val, cat, note])
                written += 1
    print(f"Wrote {tx_csv} ({written} expense rows)")


def main() -> int:
    parser = argparse.ArgumentParser(description="Convert Transactions.numbers to Funds CSVs")
    parser.add_argument(
        "--input",
        default="/Users/charles/Library/Mobile Documents/com~apple~Numbers/Documents/Transactions.numbers",
    )
    parser.add_argument("--out", default=str(Path(__file__).resolve().parent.parent / "Data"))
    args = parser.parse_args()
    convert_numbers(Path(args.input), Path(args.out))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
