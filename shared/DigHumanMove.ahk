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

; Move like a player (experimental, Dig tab). Players do not aim at set spots:
; after a dig they take one short walk, mostly forwards, and dig where they
; stop if the ground there looks free. Shift Lock stays off, so the character
; turns by itself to where it walks and the dig lands that way. Only where a
; free spot needs precision is Shift Lock turned on and the planned walk used.
; The camera is turned while the minigame is open, with a right-button drag of
; 0.15 to 0.4 s whose speed rises and falls (minimum jerk), drifting a few
; degrees up or down, as two recordings of hand play showed (2026-12-14).

global g_HumanMove := false
global HUMAN_MOVE_TEXT := "Move like a player: walk with WASD and look around without Shift Lock (needs a dig area)"
global KEY_LEFT := "sc01E"
global KEY_RIGHT := "sc020"
; Each combination of keys and where it walks, in degrees left of the camera.
; The recorded player never walked back with S.
global HUMAN_COMBOS := [
    { keys: [KEY_FORWARD], angle: 0 },
    { keys: [KEY_FORWARD, KEY_LEFT], angle: 45 },
    { keys: [KEY_LEFT], angle: 90 },
    { keys: [KEY_RIGHT], angle: -90 },
    { keys: [KEY_FORWARD, KEY_RIGHT], angle: -45 }
]
; How long a short walk holds its keys: the shortest, longest and the step
; between the lengths tried.
global HUMAN_WALK_MIN_MS := 150
global HUMAN_WALK_MAX_MS := 600
global HUMAN_WALK_STEP_MS := 75
; A walk sideways is worth this many ms of a walk forwards, per 45 degrees:
; players mostly hold W.
global HUMAN_SIDEWAYS_MS_PER_45 := 120
; The cheapest walk is picked after each cost is scaled by up to this much.
global HUMAN_WALK_CHOICE_SPREAD := 0.3
; Now and then a player walks on a few steps before the next dig instead of
; digging beside the last hole (seen in other players, 2026-12-15): the walk then
; holds its keys at least this long, when such a walk lands free.
global HUMAN_STEP_AWAY_CHANCE := 0.25
global HUMAN_STEP_AWAY_MIN_MS := 375
global HUMAN_STEP_AWAY_MAX_MS := 525
global HUMAN_OPEN_DELAY_MIN_MS := 100
global HUMAN_OPEN_DELAY_MAX_MS := 400
; While another player is close enough to see the run, it digs at a player's
; pace: a longer wait before each dig and, on some digs, one click in the Normal
; Spot instead of waiting for the Sweet Spot.
global HUMAN_WATCHED_EXTRA_MIN_MS := 300
global HUMAN_WATCHED_EXTRA_MAX_MS := 1500
global HUMAN_WATCHED_SLIP_CHANCE := 0.3
global DIG_CLICK_SLIP := "slip"
; The camera is dragged when the next spot is farther than this to one side.
global HUMAN_DRAG_FROM_DEG := 60
; The drag lands 85 to 100 % of the way: players fall a little short.
global HUMAN_DRAG_REACH_MIN := 0.85
global HUMAN_DRAG_BASE_MS := 140
global HUMAN_DRAG_MS_PER_DEG := 2
global HUMAN_DRAG_TIME_SPREAD := 0.2
; Walking by hand (2026-12-15) the camera stayed below the horizon: 16 to 28
; degrees down half the time, 35 to 45 down now and then, never above. Each
; drag goes to such a height, so small random tilts cannot add up.
global HUMAN_LOOK_PITCH_MIN_DEG := -28
global HUMAN_LOOK_PITCH_MAX_DEG := -12
global HUMAN_LOOK_GROUND_CHANCE := 0.2
global HUMAN_LOOK_GROUND_MIN_DEG := -45
global HUMAN_LOOK_GROUND_MAX_DEG := -35
; Raising time to this power moves the peak speed past the middle, as measured.
global HUMAN_DRAG_SKEW := 1.2
; Between steps of a drag run on its own; a dig tick steps it otherwise.
global HUMAN_DRAG_STEP_MS := 8

; Chosen for this run: not when digging in place, nor in the background session.
IsHumanMoveChosen() {
    return g_HumanMove && !g_DigInPlace && !DIG_IS_AGENT
}

; The run's state, or "" when the option is off. Throws without a dig area.
NewHumanMove(degPerPixel) {
    if (!IsHumanMoveChosen())
        return ""
    if (!g_Area)
        throw Error("Move like a player needs a dig area. Draw one with the Overlay, or turn the option off.")
    return { degPerPixel: degPerPixel, shiftLockOff: false, openAt: 0, slipLeft: false
        , watchStuds: ReadMaxZoomStuds().studs + PLAYER_GUARD_VIEW_MARGIN_STUDS
        , style: FirstHumanStyle(), styleUntil: FirstStyleUntil(), walker: NewWalker() }
}

; Every other part of the run turns Shift Lock on through EnsureShiftLock,
; which ends here, so the human walk knows to turn it off again.
NoteShiftLockOn() {
    if (DigRun && DigRun.HasOwnProp("human") && DigRun.human)
        DigRun.human.shiftLockOff := false
}

; Shift Lock is known to be on here, so one press turns it off. The cursor then
; moves freely, so it is put over the game world, where clicks land.
TurnShiftLockOff(human) {
    Send("{LShift}")
    WaitUntilQpc(QpcMs() + DIG_TURN_SETTLE_MS)
    MoveCursorToRobloxCentre()
    human.shiftLockOff := true
    LogDigEvent("shift_lock_off")
}

; Chores (selling, favourites, gear, totems) expect Shift Lock on, as the rest
; of the run keeps it, so it is turned back on before them.
TurnShiftLockBackOn() {
    if (!DigRun || !DigRun.human || !DigRun.human.shiftLockOff)
        return
    Send("{LShift}")
    WaitUntilQpc(QpcMs() + DIG_TURN_SETTLE_MS)
    DigRun.human.shiftLockOff := false
    LogDigEvent("shift_lock_on")
}

; One short walk to where the dig lands free; when none does, the precise way.
; False while there is no spot yet.
GoToFreeSpot(human, zones) {
    context := AreaPlanContext(ReadRootFrame(), zones)
    walk := ChooseShortWalk(context, ReadCameraYaw(), ChooseShortestHold(human.style))
    if (!walk)
        walk := ChooseShortWalk(context, ReadCameraYaw(), HUMAN_WALK_MIN_MS)
    if (!walk) {
        LogDigEvent("precise_spot")
        EnsureShiftLock()
        return GoToAreaSpot(zones)
    }
    if (!human.shiftLockOff)
        TurnShiftLockOff(human)
    UpdateDigStatus("Walking to the next spot...")
    ShowDigTarget(walk)
    TakeShortWalk(walk)
    LogDigEvent("short_walk", "", [walk.combo.angle, walk.holdMs])
    if (IsSpotBlocked(CurrentDigSpot(), zones, DIG_LANDING_MARGIN)) {
        MarkBadSpot(DigRun.badSpots, walk.spot, A_TickCount)
        LogDigEvent("landing_blocked", "", [Round(walk.spot[1], 2), Round(walk.spot[2], 2)])
        return false
    }
    PlanDigPace(human)
    DigRun.planned := true
    return true
}

; When the next dig opens and whether it slips a click, by whether anyone is
; close enough to see.
PlanDigPace(human) {
    openDelay := Random(HUMAN_OPEN_DELAY_MIN_MS, HUMAN_OPEN_DELAY_MAX_MS)
    nearest := NearestPlayer(NewPlayerFilter())
    watched := nearest && nearest.studs <= human.watchStuds
    human.slipLeft := watched && Random(0.0, 1.0) < HUMAN_WATCHED_SLIP_CHANCE
    if (watched) {
        openDelay += Random(HUMAN_WATCHED_EXTRA_MIN_MS, HUMAN_WATCHED_EXTRA_MAX_MS)
        LogDigEvent("watched", "", [Round(nearest.studs, 1), human.slipLeft ? 1 : 0])
    }
    human.openAt := A_TickCount + openDelay
}

; A click now in the Normal Spot, once on a dig planned to slip, or "".
ChooseSlipClick(state, human, now) {
    if (!human.slipLeft || !IsNumber(state.depth) || !IsBarInNormalSpot(state))
        return ""
    human.slipLeft := false
    return { at: now, crossingAt: "", kind: DIG_CLICK_SLIP }
}

; The shortest a walk may hold its keys for this dig: always a step away in
; that style, now and then otherwise.
ChooseShortestHold(style) {
    if (style != HUMAN_STYLE_AWAY && Random(0.0, 1.0) >= HUMAN_STEP_AWAY_CHANCE)
        return HUMAN_WALK_MIN_MS
    return Random(HUMAN_STEP_AWAY_MIN_MS, HUMAN_STEP_AWAY_MAX_MS)
}

; Of every combination held for every length from minHoldMs, the walks whose
; dig lands free, and of those the cheapest after a random scale. "" when none
; lands free.
ChooseShortWalk(context, cameraYaw, minHoldMs) {
    standArea := ExpandArea(context.area, DIG_AREA_STAND_MARGIN)
    best := ""
    for combo in HUMAN_COMBOS {
        yaw := AngleDelta(cameraYaw + combo.angle, 0)
        holdMs := minHoldMs
        while (holdMs <= HUMAN_WALK_MAX_MS) {
            walk := ShortWalkLanding(context, combo, yaw, holdMs)
            if (IsInArea(standArea, walk.stand[1], walk.stand[2]) && IsAreaSpotFree(context, walk.spot)
                && (!best || walk.cost < best.cost))
                best := walk
            holdMs += HUMAN_WALK_STEP_MS
        }
    }
    return best
}

; Where the character stops after holding combo for holdMs, facing yaw, and
; where its dig lands.
ShortWalkLanding(context, combo, yaw, holdMs) {
    studs := context.speed * (holdMs / 1000 + DIG_WALK_STOP_LEAD_S)
    stand := StepFrom([context.position[1], context.position[3]], yaw, studs)
    spot := StepFrom(stand, yaw, DIG_REACH_STUDS)
    cost := (holdMs + HUMAN_SIDEWAYS_MS_PER_45 * Abs(combo.angle) / 45) * Random(1.0, 1.0 + HUMAN_WALK_CHOICE_SPREAD)
    return { combo: combo, holdMs: holdMs, stand: stand, spot: spot, walk: true, cost: cost }
}

; The point studs along yaw from point ([x, z]).
StepFrom(point, yaw, studs) {
    radians := yaw / 57.29577951308232
    return [point[1] + studs * Sin(radians), point[2] + studs * Cos(radians)]
}

TakeShortWalk(walk) {
    try {
        for key in walk.combo.keys
            Send("{" key " down}")
        WaitUntilQpc(QpcMs() + walk.holdMs)
    } finally {
        for key in walk.combo.keys
            Send("{" key " up}")
    }
    WaitUntilQpc(QpcMs() + DIG_WALK_SETTLE_MS)
    position := ReadRootFrame().position
    if (!IsInArea(ExpandArea(g_Area, DIG_AREA_LEASH_STUDS), position[1], position[3]))
        throw Error("The character left the dig area.")
}

; Planned once per dig, then a step per tick, kept in run.turnAhead.
LookAheadDuringDig(run) {
    if (!run.turnAhead)
        run.turnAhead := PlanLookAhead(run.human)
    StepCameraDrag(run.turnAhead)
}

; While the minigame is open: when the next spot lies well to one side, the
; camera is dragged most of the way towards it; otherwise it stays put.
PlanLookAhead(human) {
    yaw := PlanNextYaw()
    relative := (yaw = "") ? 0 : AngleDelta(yaw, ReadCameraYaw())
    drag := NewCameraDrag(relative * Random(HUMAN_DRAG_REACH_MIN, 1.0), human.degPerPixel)
    drag.done := Abs(relative) < HUMAN_DRAG_FROM_DEG
    LogDigEvent("look_ahead", "", [Round(relative, 1), drag.done ? 0 : drag.dx])
    return drag
}

; Mouse pixels down (positive) or up that take the camera to a height a player
; looks at.
PixelsToPlayerPitch(degPerPixel) {
    target := Random(HUMAN_LOOK_PITCH_MIN_DEG, HUMAN_LOOK_PITCH_MAX_DEG)
    if (Random(0.0, 1.0) < HUMAN_LOOK_GROUND_CHANCE)
        target := Random(HUMAN_LOOK_GROUND_MIN_DEG, HUMAN_LOOK_GROUND_MAX_DEG)
    return Round((ReadCameraPitch() - target) / Abs(degPerPixel))
}

NewCameraDrag(degrees, degPerPixel) {
    durationMs := (HUMAN_DRAG_BASE_MS + HUMAN_DRAG_MS_PER_DEG * Abs(degrees)) * Random(1 - HUMAN_DRAG_TIME_SPREAD, 1 + HUMAN_DRAG_TIME_SPREAD)
    return { dx: Round(degrees / degPerPixel), dy: PixelsToPlayerPitch(degPerPixel), durationMs: durationMs, sentX: 0, sentY: 0, startedAt: 0, done: false }
}

; A step per tick: the right button goes down on the first, and each later one
; moves the mouse to where the minimum jerk path is by now.
StepCameraDrag(drag) {
    if (drag.done)
        return
    if (!drag.startedAt) {
        Send("{RButton down}")
        drag.startedAt := QpcMs()
        return
    }
    progress := Min(1, (QpcMs() - drag.startedAt) / drag.durationMs)
    share := MinimumJerk(progress ** HUMAN_DRAG_SKEW)
    x := Round(drag.dx * share)
    y := Round(drag.dy * share)
    MoveMouseBy(x - drag.sentX, y - drag.sentY)
    drag.sentX := x
    drag.sentY := y
    if (progress >= 1)
        EndCameraDrag(drag)
}

; The whole drag at once, for when nothing else has to run meanwhile.
DragCameraNow(drag) {
    try {
        while (!drag.done) {
            StepCameraDrag(drag)
            WaitUntilQpc(QpcMs() + HUMAN_DRAG_STEP_MS)
        }
    } finally {
        EndCameraDrag(drag)
    }
}

EndCameraDrag(drag) {
    if (drag.startedAt && !drag.done)
        Send("{RButton up}")
    drag.done := true
}

; The share of the way covered at progress (0 to 1) along a minimum jerk path.
MinimumJerk(progress) {
    return 10 * progress ** 3 - 15 * progress ** 4 + 6 * progress ** 5
}

LoadHumanMoveSettings(saved) {
    global g_HumanMove

    g_HumanMove := saved.HasOwnProp("humanMove") && saved.humanMove = 1
}

OnHumanMoveClicked(control) {
    global g_HumanMove

    g_HumanMove := control.Value = 1
    SaveDigSettings()
}
