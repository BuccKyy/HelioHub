#!/usr/bin/env python3
"""Báo chuỗi có trong mã mà Resources/Localizable.xcstrings chưa có. test.sh gọi sau mỗi lần build.

Thêm chữ mới: viết tiếng Việt trong mã (Text("…") hoặc String(localized: "…")), rồi thêm bản tiếng Anh vào bảng.
"""
import json, pathlib, re, sys

root = pathlib.Path(__file__).resolve().parent.parent
known = json.loads((root / "Resources/Localizable.xcstrings").read_text())["strings"]
found = {}
for path in pathlib.Path(sys.argv[1]).expanduser().glob("**/*.stringsdata"):
    data = json.loads(path.read_text())
    if not pathlib.Path(data["source"]).exists():
        continue
    for entries in data.get("tables", {}).values():
        found.update({e["key"]: data["source"] for e in entries})
if not found:
    sys.exit("Không tìm thấy chuỗi nào được trích; kiểm tra SWIFT_EMIT_LOC_STRINGS và thư mục build.")
missing = {k: v for k, v in found.items() if k not in known and re.search(r"[^\W\d_]", re.sub(r"%(\d\$)?(lld|@|u)", "", k))}
for key, source in sorted(missing.items()):
    print(f"thiếu bản dịch: {key}  ({pathlib.Path(source).name})")
print(f"{len(found)} chuỗi, thiếu {len(missing)}")
sys.exit(bool(missing))
