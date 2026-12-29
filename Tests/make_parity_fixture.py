"""Sinh kết quả chuẩn từ backend/scoring.py để ScoringTests đối chiếu bản Swift.
Chạy từ gốc repo: .venv/bin/python ios/Tests/make_parity_fixture.py"""

import json
import random
import sys
from datetime import datetime, timedelta
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
from backend import scoring as s  # noqa: E402

T0 = datetime(2026, 1, 1)
rng = random.Random(42)


def at(minute):
    return T0 + timedelta(minutes=minute)


def maybe(value, p=0.8):
    return value if rng.random() < p else None


out = {"regularity": [], "sleep": [], "recovery": [], "baseline": [], "strain": [], "energy": []}
for n in range(200):
    segs = []
    for _ in range(rng.randint(0, 14)):
        a = rng.randint(0, 540)
        segs.append([a, a + rng.randint(1, 150), rng.choice(s.STAGE_PRIORITY)])
    stages = s.stage_minutes([(at(a), at(b), st) for a, b, st in segs])
    sri = maybe(rng.uniform(-20, 100))
    out["sleep"].append({"regularity": sri, "segments": [{"start": a, "end": b, "stage": st} for a, b, st in segs],
                         "minutes": stages, "score": s.sleep_score(stages, sri)})

    values = [maybe(rng.uniform(40, 90), 0.5) for _ in range(rng.randint(0, 14))]
    out["baseline"].append({"values": values, "result": s.baseline(values)})

    args = [maybe(rng.uniform(10, 150)), maybe(rng.uniform(35, 90)), maybe(rng.uniform(0, 100)),
            maybe(rng.uniform(40, 90)), maybe(rng.uniform(45, 65))]
    out["recovery"].append({"args": args, "result": s.recovery_score(*args)})

for n in range(60):
    nights = []
    for day in range(8):
        segs, a = [], day * 1440 + rng.randint(-240, 120)
        for _ in range(rng.randint(3, 8) if rng.random() < 0.93 else 0):
            b = a + rng.randint(10, 120)
            segs.append([a, b, rng.choice(["core", "deep", "rem", "awake"])])
            a = b
        nights.append(segs)
    out["regularity"].append({"nights": nights, "result": s.sleep_regularity(
        [((T0 + timedelta(days=i)).date(), [(at(a), at(b), st) for a, b, st in segs]) for i, segs in enumerate(nights)])})

    minutes = sorted(rng.sample(range(1440), rng.choice([0, 1, 20, 300])))
    samples = [[m, rng.randint(45, 195)] for m in minutes]
    kcal = maybe(rng.randint(0, 1500))
    out["strain"].append({"samples": samples, "kcal": kcal, "maxHR": 197,
                          "result": s.strain_score([(at(m), b) for m, b in samples], kcal, 197)})

    hourly = [maybe(rng.uniform(50, 170)) if n else None for _ in range(24)]
    now, wake = rng.randint(0, 1440), maybe(rng.randint(240, 600))
    recovery, rhr = maybe(rng.uniform(0, 100)) if n else None, maybe(rng.uniform(45, 65))
    start = rng.randint(300, 1200)
    workouts = [[start, start + rng.randint(20, 120)]] if rng.random() < 0.7 else []
    series = s.energy_series(T0, at(now), None if wake is None else at(wake), recovery, hourly, rhr,
                             [(at(a), at(b)) for a, b in workouts])
    out["energy"].append({"now": now, "wake": wake, "recovery": recovery, "hourly": hourly, "rhr": rhr,
                          "workouts": workouts, "result": series})

path = Path(__file__).parent / "HelioHubTests" / "scoring_parity.json"
path.write_text(json.dumps(out, allow_nan=False))
print(path, path.stat().st_size)
