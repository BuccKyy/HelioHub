"""Chấm điểm 0–100. Hàm thuần, không đụng DB; thiếu dữ liệu thì trả None."""

import math
from datetime import date, datetime, time, timedelta
from statistics import median

SLEEP_TARGET_H = (7.5, 8.5)
SESSION_GAP_H = 2
# Không chấm tỷ lệ Deep/REM: thiết bị đeo nhận giai đoạn ngủ kém (Schyvens 2025, kappa 0,21–0,53).
AWAKE_LIMIT_MIN = (30, 120)  # thức tới 30 phút vẫn trọn điểm, từ 120 phút thì 0
REGULARITY_RANGE = (50, 87)  # SRI ứng với 0 và 100 điểm; 87 là mốc nhóm đều nhất trong Windred 2024
REGULARITY_DAYS = 7
MIN_NIGHT_PAIRS = 5

MIN_BASELINE_DAYS = 3
RECOVERY_WEIGHTS = {"hrv": 0.5, "rhr": 0.3, "sleep": 0.2}
AT_BASELINE = 70  # điểm khi HRV/RHR đúng bằng đường cơ sở

ZONES = [(0.9, 5), (0.8, 4), (0.7, 3), (0.6, 2), (0.5, 1)]  # (% max HR tối thiểu, trọng số)
STRAIN_K = 250  # tải tại đó strain ≈ 63
MAX_SAMPLE_MIN = 10  # một mẫu HR đại diện tối đa bấy nhiêu phút
FULL_COVERAGE_MIN = 16 * 60
KCAL_LOAD = 0.1

ENERGY_FALLBACK = 75
ENERGY_RANGE = (5, 100)
DRAIN_PER_HOUR = 1.0
DRAIN_PER_BPM = 0.07
DRAIN_PER_WORKOUT_MIN = 0.05

STAGE_PRIORITY = ["deep", "rem", "core", "awake", "inbed"]


def clamp(x: float, lo: float = 0, hi: float = 100) -> float:
    return max(lo, min(hi, x))


def main_sleep(segments: list[tuple[datetime, datetime, str]]) -> list[tuple[datetime, datetime, str]]:
    """Giấc chính: các đoạn cách nhau không quá 2 giờ gộp làm một, lấy giấc có nhiều phút ngủ nhất."""
    groups: list[list[tuple[datetime, datetime, str]]] = []
    last_end = None
    for seg in sorted(segments):
        if last_end is None or seg[0] - last_end > timedelta(hours=SESSION_GAP_H):
            groups.append([])
        groups[-1].append(seg)
        last_end = max(last_end or seg[1], seg[1])
    return max(groups, key=lambda g: asleep_minutes(stage_minutes(g)), default=[])


def stage_minutes(segments: list[tuple[datetime, datetime, str]]) -> dict[str, float]:
    """Số phút từng giai đoạn. Mỗi thời điểm chỉ tính một lần, vì Apple Health có thể
    trả segment chồng nhau (inbed phủ cả đêm, hoặc Zepp hiệu chỉnh lại sau khi sync)."""
    totals = dict.fromkeys(STAGE_PRIORITY, 0.0)
    edges = sorted({t for start, end, _ in segments for t in (start, end)})
    for a, b in zip(edges, edges[1:]):
        active = {stage for start, end, stage in segments if start <= a and end >= b}
        stage = next((s for s in STAGE_PRIORITY if s in active), None)
        if stage:
            totals[stage] += (b - a).total_seconds() / 60
    return totals


def asleep_minutes(stages: dict[str, float]) -> float:
    return stages["core"] + stages["deep"] + stages["rem"]


def _asleep_grid(segments: list[tuple[datetime, datetime, str]], noon: datetime) -> list[bool]:
    grid = [False] * 1440
    edges = sorted({t for start, end, _ in segments for t in (start, end)})
    for a, b in zip(edges, edges[1:]):
        active = {stage for start, end, stage in segments if start <= a and end >= b}
        if next((s for s in STAGE_PRIORITY if s in active), None) in ("deep", "rem", "core"):
            lo, hi = (int((t - noon).total_seconds() / 60) for t in (a, b))
            for m in range(max(0, lo), min(1440, hi)):
                grid[m] = True
    return grid


def sleep_regularity(nights: list[tuple[date, list[tuple[datetime, datetime, str]]]], tz=None) -> float | None:
    """Sleep Regularity Index (Phillips 2017) của các giấc chính, sắp theo ngày thức dậy; đêm trống thì bỏ qua."""
    grids = [(day, _asleep_grid(segs, datetime.combine(day, time(), tz) - timedelta(hours=12)))
             for day, segs in nights if asleep_minutes(stage_minutes(segs)) > 0]
    pairs = [(a, b) for (d1, a), (d2, b) in zip(grids, grids[1:]) if d2 - d1 == timedelta(days=1)]
    if len(pairs) < MIN_NIGHT_PAIRS:
        return None
    same = sum(x == y for a, b in pairs for x, y in zip(a, b))
    return -100 + 200 * same / (len(pairs) * 1440)


def sleep_score(stages: dict[str, float], regularity: float | None = None) -> float | None:
    """65% thời lượng, 35% chất lượng. Chất lượng là trung bình của độ liền giấc và độ đều; chưa có SRI thì chỉ độ liền giấc."""
    asleep = asleep_minutes(stages)
    if asleep <= 0:
        return None

    hours, (lo, hi) = asleep / 60, SLEEP_TARGET_H
    if hours < lo:
        duration = hours / lo * 100
    else:
        duration = clamp(100 - max(0, hours - hi) * 15, 60)

    lo, hi = AWAKE_LIMIT_MIN
    quality = clamp((hi - stages["awake"]) / (hi - lo) * 100)
    if regularity is not None:
        lo, hi = REGULARITY_RANGE
        quality = (quality + clamp((regularity - lo) / (hi - lo) * 100)) / 2

    return clamp(0.65 * duration + 0.35 * quality)


def baseline(values: list[float | None]) -> float | None:
    known = [v for v in values if v is not None]
    return median(known) if len(known) >= MIN_BASELINE_DAYS else None


def recovery_score(
    hrv: float | None,
    rhr: float | None,
    sleep: float | None,
    hrv_base: float | None,
    rhr_base: float | None,
) -> float | None:
    """Thành phần thiếu thì chia lại trọng số; chỉ có giấc ngủ thì chưa đủ để kết luận."""
    parts: dict[str, float] = {}
    if hrv is not None and hrv_base:
        parts["hrv"] = clamp(AT_BASELINE + (hrv / hrv_base - 1) * 150)
    if rhr is not None and rhr_base:
        parts["rhr"] = clamp(AT_BASELINE + (1 - rhr / rhr_base) * 400)
    if not parts:
        return None
    if sleep is not None:
        parts["sleep"] = sleep
    weight = sum(RECOVERY_WEIGHTS[k] for k in parts)
    return sum(RECOVERY_WEIGHTS[k] * v for k, v in parts.items()) / weight


def sample_minutes(samples: list[tuple[datetime, int]]) -> list[float]:
    """Số phút mỗi mẫu đại diện: tới mẫu kế tiếp, tối đa MAX_SAMPLE_MIN."""
    gaps = [(b[0] - a[0]).total_seconds() / 60 for a, b in zip(samples, samples[1:])]
    return [min(g, MAX_SAMPLE_MIN) for g in gaps] + [1] * bool(samples)


def hourly_means(samples: list[tuple[datetime, int]], day_start: datetime) -> list[float | None]:
    """Trung bình từng giờ theo thời gian, vì lúc tập vòng đo dày hơn lúc nghỉ."""
    total, weight = [0.0] * 24, [0.0] * 24
    for (ts, bpm), minutes in zip(samples, sample_minutes(samples)):
        hour = int((ts - day_start).total_seconds() // 3600)
        if 0 <= hour < 24:
            total[hour] += bpm * minutes
            weight[hour] += minutes
    return [t / w if w else None for t, w in zip(total, weight)]


def strain_score(
    samples: list[tuple[datetime, int]], active_calories: int | None, max_hr: int,
    elapsed: float = 1440,
) -> float | None:
    """samples phải sắp theo thời gian. elapsed: số phút của ngày đã trôi qua, để calo không bù cho giờ chưa tới."""
    if not samples and active_calories is None:
        return None
    load = covered = 0.0
    for (_, bpm), minutes in zip(samples, sample_minutes(samples)):
        covered += minutes
        load += minutes * next((w for pct, w in ZONES if bpm >= pct * max_hr), 0)
    sparse = 1 - min(1, covered / max(1, min(FULL_COVERAGE_MIN, elapsed)))
    load += (active_calories or 0) * KCAL_LOAD * sparse
    return clamp(100 * (1 - math.exp(-load / STRAIN_K)))


def energy_series(
    day_start: datetime,
    now: datetime,
    wake: datetime | None,
    recovery: float | None,
    hourly_hr: list[float | None],
    resting_hr: float | None,
    workouts: list[tuple[datetime, datetime]],
) -> list[float | None]:
    """Năng lượng cuối mỗi giờ (24 phần tử); None trước khi thức dậy và ở tương lai."""
    series: list[float | None] = [None] * 24
    if recovery is None and not any(v is not None for v in hourly_hr):
        return series
    level = clamp(recovery if recovery is not None else ENERGY_FALLBACK, *ENERGY_RANGE)
    begin = wake or day_start + timedelta(hours=6)
    for hour in range(24):
        a = max(day_start + timedelta(hours=hour), begin)
        b = min(day_start + timedelta(hours=hour + 1), now)
        if b <= a:
            continue
        drain = DRAIN_PER_HOUR
        hr = hourly_hr[hour]
        if hr is not None and resting_hr is not None:
            drain += max(0, hr - resting_hr) * DRAIN_PER_BPM
        level -= drain * (b - a).total_seconds() / 3600
        for start, end in workouts:
            overlap = (min(b, end) - max(a, start)).total_seconds() / 60
            level -= max(0, overlap) * DRAIN_PER_WORKOUT_MIN
        level = clamp(level, *ENERGY_RANGE)
        series[hour] = level
    return series
