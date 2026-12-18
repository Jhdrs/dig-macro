; ============================================================================
;  dig-macro, based on OpenMacro XTernal
;  SPDX-License-Identifier: AGPL-3.0-only
;  SPDX-FileCopyrightText: (c) 2026 OpenMacro XTernal (@anorexc)
;
;  Licensed under the GNU Affero General Public License, version 3.0 ONLY.
;  Full terms: see the LICENSE file in the project root, or
;  https://www.gnu.org/licenses/agpl-3.0.txt
; ============================================================================
#Requires AutoHotkey v2.0

; The bar's speed drifts while it travels (it is fastest right after a hit), so
; only the last few frames are used to measure it.
global DIG_VELOCITY_WINDOW_MS := 80

; The game's own bar physics (its Minigame module): each frame the bar moves by
; its speed, and the speed eases back towards 0.65 Holder widths a second at a
; rate of 1.8 a second. A hit raises the speed, so the bar keeps slowing down
; while it travels to the next zone. Both are per millisecond here. They are
; elapsed-time rules, so they hold at any frame rate.
global DIG_BAR_BASE_SPEED := 0.65 / 1000
global DIG_BAR_SPEED_RECOVERY := 1.8 / 1000

; A hit sets the speed to at most 0.65 + 1.9 = 2.55 Holder widths a second, so a
; faster reading is a bad one. Over 14,000 logged clicks on one PC, the sweet spot
; rate fell from 93% at 2.4-2.6 a second to 62% at 2.8-3.2 and 1% above 4. The
; 10% over the game's cap leaves room for frame timing noise.
global DIG_BAR_MAX_SPEED := 2.8 / 1000

; The game counts a click as inside a zone up to this far (Holder widths) past
; either edge of the zone it draws.
global DIG_ZONE_TOLERANCE := 0.0325

; Newton steps used to find when the slowing bar reaches a zone. The distance
; covered is smooth and monotonic, so it settles well within this.
global DIG_CROSSING_STEPS := 4

; Holder widths per millisecond. Below this the bar is paused (it stops for a
; frame or two after every click) and no crossing can be predicted.
global DIG_MIN_BAR_SPEED := 0.00005

; A click is planned when the sweet spot crossing is at most this far ahead, then
; timed with a busy wait. Roblox reads the GUI once per frame, so a plan made
; further ahead would act on a stale speed.
global DIG_LOOKAHEAD_MS := 30

; Clicks go out this much before the predicted crossing, because the game takes
; the click a little after it is sent. Calibrated on one PC over 223 clicks: a
; 0 ms lead landed the sweet spot 76% of the time, 8 to 24 ms 95-96%; 16 sits in
; the middle of that plateau.
global DIG_CLICK_LEAD_MS := 16

; Leads tried at random, one per aim, while calibrating (F2). The run log then
; shows which one lands the sweet spot most often at each bar speed. Since the
; aim follows the bar's slowing, 0 and 8 ms missed on a fast bar and 24 ms landed
; every click (46 clicks, one PC), so the range now tests above the default.
global DIG_CALIBRATION_LEADS := [16, 24, 32]

; Share of the time the game still counts the bar inside the sweet spot after
; its centre in which a late click is still sent rather than waiting for the
; next pass.
global DIG_LATE_ALLOWANCE := 0.6
; The game can take clicks later than that, so the allowance is learned per run.
; With the overlay drawn over the game (one PC, two runs), late first clicks past
; 0.3 of that time dug a Normal Spot drop 18 to 36% of the time against under 1%
; without it, and 4 of the 31 such digs in one run were lost. A late first click
; that digs a weak drop lowers the allowance under it; DIG_LATE_LANDED_TO_RAISE
; late first clicks near the allowance that dig a full drop raise it a step.
global DIG_LATE_ALLOWANCE_MIN := 0.2
global DIG_LATE_ALLOWANCE_STEP := 0.1
global DIG_LATE_ALLOWANCE_RAISE := 0.05
global DIG_LATE_LANDED_TO_RAISE := 20

; Endurance (a share of the full bar) below which the next pass through the
; normal spot is taken instead of waiting for the sweet spot. Endurance drains
; about 0.32 a second once digging starts, so this leaves roughly a second.
global DIG_LOW_HEALTH := 0.35

; Kept inside the edges the game judges the normal spot by, as a share of the
; Holder's width.
global DIG_HIT_MARGIN := 0.03

; A Normal Spot click digs less than a Sweet Spot one (25 and 80 percent with one
; shovel, 19 and 44 with another, in the logs of one PC), but the bar crosses the
; Sweet Spot once a pass. When the game first takes clicks the bar had often
; passed it, and the next pass came 1.5 s later (two of three digs in a 9 hour
; run), while a player clicks the Normal Spot at once. So a Normal Spot click is
; taken whenever the dig still needs no more clicks after it, counting the rest
; as Sweet Spot ones. How deep each spot digs is learned per shovel from its
; recent results: a drop under this share of the deepest is a Normal Spot one.
; Off unless chosen in Settings.
global g_QuickNormalClick := false
global DIG_NORMAL_DROP_SHARE := 0.75
global DIG_DROP_SAMPLES := 20
global DIG_CLICK_SWEET := "sweet"
global DIG_CLICK_LOW_ENDURANCE := "low_endurance"
global DIG_CLICK_NORMAL_FREE := "normal_free"
; One Normal Spot click per shovel, while its depth is not known yet.
global DIG_CLICK_NORMAL_LEARN := "normal_learn"

; One aim at the current zones: the bar readings since they appeared, the lead
; to click with and the share of DIG_LATE_ALLOWANCE the run has learned.
NewAim(lead := DIG_CLICK_LEAD_MS, lateAllowance := DIG_LATE_ALLOWANCE) {
    return { history: [], lead: lead, lateAllowance: lateAllowance }
}

; When to click and when the bar was predicted over the sweet spot centre
; (crossingAt, "" for a low Endurance click), or "" to keep waiting: on the next
; sweet spot pass, or now when Endurance is low and the bar is in the normal spot.
ChooseClick(state, aim, now) {
    crossing := PredictZoneCrossing(aim.history, state.strongX, state.strongW)
    if (crossing) {
        clickAt := crossing.at - aim.lead
        late := now - clickAt
        if (clickAt - now <= DIG_LOOKAHEAD_MS && late <= crossing.halfSpan * aim.lateAllowance)
            return { at: Max(clickAt, now), crossingAt: crossing.at, kind: DIG_CLICK_SWEET, lateShare: Max(late, 0) / crossing.halfSpan }
    }
    if (state.health < DIG_LOW_HEALTH && IsBarInNormalSpot(state))
        return { at: now, crossingAt: "", kind: DIG_CLICK_LOW_ENDURANCE }
    return ""
}

NewLateClicks() {
    return { allowance: DIG_LATE_ALLOWANCE, landedInARow: 0 }
}

; lateShare: how far past its planned time a first click went, as a share of the
; time the game counts the bar inside the sweet spot after its centre.
LearnLateAllowance(late, lateShare, weak) {
    if (weak && lateShare > DIG_LATE_ALLOWANCE_MIN) {
        late.landedInARow := 0
        SetLateAllowance(late, Max(Min(late.allowance, lateShare - DIG_LATE_ALLOWANCE_STEP), DIG_LATE_ALLOWANCE_MIN))
        return
    }
    if (weak || lateShare < late.allowance - DIG_LATE_ALLOWANCE_STEP)
        return
    late.landedInARow += 1
    if (late.landedInARow < DIG_LATE_LANDED_TO_RAISE)
        return
    late.landedInARow := 0
    SetLateAllowance(late, Min(late.allowance + DIG_LATE_ALLOWANCE_RAISE, DIG_LATE_ALLOWANCE))
}

SetLateAllowance(late, allowance) {
    if (allowance = late.allowance)
        return
    late.allowance := allowance
    LogDigEvent("late_allowance", "", [Round(allowance, 2)])
}

IsBarInNormalSpot(state) {
    return IsBarInZone(state.bar, state.hitX, state.hitW + 2 * (DIG_ZONE_TOLERANCE - DIG_HIT_MARGIN))
}

; A click now in the Normal Spot, or "" (see DIG_NORMAL_DROP_SHARE).
ChooseNormalClick(state, drops, now) {
    if (!IsNumber(state.depth) || !IsBarInNormalSpot(state))
        return ""
    kind := NormalClickKind(drops, state.depth)
    return kind ? { at: now, crossingAt: "", kind: kind } : ""
}

NormalClickKind(drops, depth) {
    learned := LearnedDrops(drops)
    if (!learned)
        return drops.explored ? "" : DIG_CLICK_NORMAL_LEARN
    if (ClicksToFinish(depth, learned.sweet) = 1 + ClicksToFinish(depth - learned.normal, learned.sweet))
        return DIG_CLICK_NORMAL_FREE
    return ""
}

ClicksToFinish(depth, sweetDrop) {
    return (depth <= 0) ? 0 : Ceil(depth / sweetDrop)
}

; The depth one shovel's clicks dug, for NormalClickKind.
NewDigDrops() {
    return { recent: [], explored: false }
}

; drop: the percent one click dug, from a click that left the dig unfinished.
NoteDigDrop(drops, drop) {
    drops.recent.Push(drop)
    if (drops.recent.Length > DIG_DROP_SAMPLES)
        drops.recent.RemoveAt(1)
}

; A Normal Spot hit, which makes the game ignore clicks for a while (see
; DIG_HIT_WAIT_REACH_MS). Judged against the drop most recent clicks dug: the
; deepest is no guide, as a Sweet Spot click now and then digs twice as deep.
IsWeakDrop(drops, drop) {
    commonest := CommonestDrop(drops)
    return commonest != "" && drop < commonest * DIG_NORMAL_DROP_SHARE
}

; The drop most recent clicks dug, or "" before any. On a tie the smaller, so a
; Sweet Spot drop is never taken for a weak one.
CommonestDrop(drops) {
    counts := Map()
    for drop in drops.recent
        counts[drop] := counts.Get(drop, 0) + 1
    commonest := ""
    for drop, count in counts {
        if (commonest = "" || count > counts[commonest] || (count = counts[commonest] && drop < commonest))
            commonest := drop
    }
    return commonest
}

; { sweet, normal } percent, or "" until both spots have been seen.
LearnedDrops(drops) {
    if (!drops.recent.Length)
        return ""
    sweet := Max(drops.recent*)
    normal := Min(drops.recent*)
    return (normal < sweet * DIG_NORMAL_DROP_SHARE) ? { sweet: sweet, normal: normal } : ""
}

IsBarInZone(barX, zoneX, zoneWidth) {
    return Abs(barX - zoneX) <= zoneWidth / 2
}

; Adds a reading to the bar history. Only changes are kept, stamped with when
; they were first seen: the GUI updates once per frame, and repeat reads of one
; frame would make the bar look stopped. A bounce off either end restarts it,
; and so does a speed the bar cannot reach.
AddBarSample(history, at, x) {
    if (history.Length && history[history.Length].x = x)
        return
    if (history.Length >= 2 && IsDirectionReversed(history, x))
        history.RemoveAt(1, history.Length - 1)
    history.Push({ at: at, x: x })
    while (history.Length > 2 && at - history[1].at > DIG_VELOCITY_WINDOW_MS)
        history.RemoveAt(1)
    if (IsSpeedImpossible(history))
        history.RemoveAt(1, history.Length - 1)
}

IsSpeedImpossible(history) {
    velocity := EstimateBarVelocity(history)
    return velocity != "" && Abs(velocity) > DIG_BAR_MAX_SPEED
}

IsDirectionReversed(history, x) {
    last := history[history.Length]
    previous := history[history.Length - 1]
    return (last.x - previous.x) * (x - last.x) < 0
}

; Signed Holder widths per millisecond, or "" with too little history.
EstimateBarVelocity(history) {
    if (history.Length < 2)
        return ""
    first := history[1]
    last := history[history.Length]
    elapsed := last.at - first.at
    return (elapsed > 0) ? (last.x - first.x) / elapsed : ""
}

; When the bar centre will be over the centre of a zone, slowing as the game
; slows it, and how long the game still counts it inside the zone either side of
; that moment. "" when the bar is paused or the history is too short. A crossing
; in the past means the bar is heading away from the zone.
PredictZoneCrossing(history, zoneX, zoneWidth) {
    velocity := EstimateBarVelocity(history)
    if (velocity = "" || Abs(velocity) < DIG_MIN_BAR_SPEED)
        return ""

    last := history[history.Length]
    speed := EstimateCurrentSpeed(history, Abs(velocity))
    direction := (velocity > 0) ? 1 : -1
    untilCentre := TimeToCover((zoneX - last.x) * direction, speed)
    return {
        at: last.at + untilCentre,
        halfSpan: (zoneWidth / 2 + DIG_ZONE_TOLERANCE) / SpeedAfter(speed, untilCentre)
    }
}

; The bar's speed at the last reading. The measured speed is an average over the
; history, which is the speed at its middle; the slowing since then is removed.
; A speed under the base means reads stalled, and is used as measured.
EstimateCurrentSpeed(history, measured) {
    if (measured <= DIG_BAR_BASE_SPEED)
        return measured
    sinceMiddle := (history[history.Length].at - history[1].at) / 2
    return SpeedAfter(measured, sinceMiddle)
}

; The speed after elapsedMs, easing towards the base speed.
SpeedAfter(speed, elapsedMs) {
    if (speed <= DIG_BAR_BASE_SPEED)
        return speed
    return DIG_BAR_BASE_SPEED + (speed - DIG_BAR_BASE_SPEED) * Exp(-DIG_BAR_SPEED_RECOVERY * elapsedMs)
}

; Milliseconds for a bar moving at speed to cover distance (negative: how long
; ago it was that far back), slowing as the game slows it.
TimeToCover(distance, speed) {
    if (speed <= DIG_BAR_BASE_SPEED)
        return distance / speed
    excess := speed - DIG_BAR_BASE_SPEED
    elapsed := distance / speed
    Loop DIG_CROSSING_STEPS {
        decay := Exp(-DIG_BAR_SPEED_RECOVERY * elapsed)
        covered := DIG_BAR_BASE_SPEED * elapsed + excess * (1 - decay) / DIG_BAR_SPEED_RECOVERY
        elapsed -= (covered - distance) / (DIG_BAR_BASE_SPEED + excess * decay)
    }
    return elapsed
}
