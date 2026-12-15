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

; The Keep walking style of Move like a player, as a player walked by hand for
; a minute (2026-12-15): the right button stays held and the camera swings back
; and forth, while the fingers roll round the eight key combinations, each held
; about 0.2 s and nearly always followed by its neighbour the same way round.
; That wanders the character over a small patch, which is steered towards a
; spot in the area that moves now and then, and kept inside it. Quick clicks go
; out while the ground ahead is free until the minigame opens, which stops the
; character on its own; once the dig closes it walks on at once, with a short
; stop now and then.

; Round the keyboard, each 45 degrees left of the one before, from the camera.
global WALKER_ROLL := [
    { keys: [KEY_FORWARD], angle: 0 },
    { keys: [KEY_FORWARD, KEY_LEFT], angle: 45 },
    { keys: [KEY_LEFT], angle: 90 },
    { keys: [KEY_LEFT, KEY_BACK], angle: 135 },
    { keys: [KEY_BACK], angle: 180 },
    { keys: [KEY_BACK, KEY_RIGHT], angle: -135 },
    { keys: [KEY_RIGHT], angle: -90 },
    { keys: [KEY_FORWARD, KEY_RIGHT], angle: -45 }
]
; Measured: holds of 47 to 484 ms (10th to 90th percentile, 188 ms middle);
; 205 of 214 changes went to a neighbour, 86 % of them the same way round.
global WALKER_HOLD_MIN_MS := 50
global WALKER_HOLD_MAX_MS := 480
global WALKER_SAME_WAY_CHANCE := 0.86
; A combination that walks towards the spot is held this many times longer.
global WALKER_TOWARDS_HOLD_TIMES := 2
global WALKER_TOWARDS_DEG := 45
; 19 short let-goes in 234 holds.
global WALKER_LET_GO_CHANCE := 0.08
; Measured swings: 54 to 216 degrees (114 middle), 1.4 s middle.
global WALKER_SWING_MIN_DEG := 50
global WALKER_SWING_MAX_DEG := 200
global WALKER_SWING_MIN_MS := 800
global WALKER_SWING_MAX_MS := 2400
global WALKER_SWING_REVERSE_CHANCE := 0.85
; A combination that would leave the area within this much travel, or half the
; area when that is shorter, is not taken.
global WALKER_LOOKAHEAD_S := 0.6
; The spot walked towards moves once reached or after this long.
global WALKER_SPOT_MIN_MS := 4000
global WALKER_SPOT_MAX_MS := 10000
global WALKER_SPOT_REACHED_STUDS := 4
global WALKER_CLICK_GAP_MIN_MS := 70
global WALKER_CLICK_GAP_MAX_MS := 150
; The dig opens a moment after the click, further along the walk.
global WALKER_CLICK_LEAD_S := 0.1
global WALKER_CHECK_MS := 50
global WALKER_ZONES_MS := 250
global WALKER_PAUSE_CHANCE := 0.05
global WALKER_PAUSE_MIN_MS := 1000
global WALKER_PAUSE_MAX_MS := 4000

NewWalker() {
    return { walking: false, roll: 1, way: 1, comboUntil: 0, held: "", swing: "", spot: "", spotUntil: 0
        , steppedAt: 0, pauseUntil: 0, clickAt: 0, zonesAt: 0, zones: "" }
}

; One tick of walking between digs.
StepWalkingDig(human) {
    walker := human.walker
    walker.steppedAt := QpcMs()
    if (!DigRun.planned)
        PlanWalkingDig(human)
    if (A_TickCount < walker.pauseUntil) {
        StopWalking(walker)
        UpdateDigStatus("Standing a moment...")
        return
    }
    if (!human.shiftLockOff)
        TurnShiftLockOff(human)
    root := ReadRootFrame()
    if (!IsInArea(ExpandArea(g_Area, DIG_AREA_LEASH_STUDS), root.position[1], root.position[3]))
        throw Error("The character left the dig area.")
    walker.walking := true
    StepWalkerSwing(human)
    StepWalkerKeys(walker, root)
    ClickWhenGroundIsFree(human, root)
    UpdateDigStatus("Walking to dig...")
}

PlanWalkingDig(human) {
    DigRun.planned := true
    PlanDigPace(human)
    human.walker.pauseUntil := 0
    if (Random(0.0, 1.0) >= WALKER_PAUSE_CHANCE)
        return
    pauseMs := Random(WALKER_PAUSE_MIN_MS, WALKER_PAUSE_MAX_MS)
    human.walker.pauseUntil := A_TickCount + pauseMs
    LogDigEvent("walker_pause", "", [pauseMs])
}

; The right button is held while walking and the camera swings one way, then
; mostly back the other, each swing speeding up and slowing down.
StepWalkerSwing(human) {
    walker := human.walker
    if (!GetKeyState("RButton"))
        Send("{RButton down}")
    swing := walker.swing
    if (!swing || QpcMs() >= swing.startedAt + swing.durationMs) {
        swing := NewWalkerSwing(swing, human.degPerPixel)
        walker.swing := swing
    }
    share := MinimumJerk(Min(1, (QpcMs() - swing.startedAt) / swing.durationMs) ** HUMAN_DRAG_SKEW)
    x := Round(swing.dx * share)
    y := Round(swing.dy * share)
    MoveMouseBy(x - swing.sentX, y - swing.sentY)
    swing.sentX := x
    swing.sentY := y
}

NewWalkerSwing(previous, degPerPixel) {
    direction := Random(0, 1) ? 1 : -1
    if (previous)
        direction := (previous.dx > 0 ? -1 : 1) * (Random(0.0, 1.0) < WALKER_SWING_REVERSE_CHANCE ? 1 : -1)
    degrees := direction * Random(WALKER_SWING_MIN_DEG, WALKER_SWING_MAX_DEG)
    pitchPixels := Round(Random(-HUMAN_DRAG_PITCH_MAX_DEG, HUMAN_DRAG_PITCH_MAX_DEG) / Abs(degPerPixel))
    LogDigEvent("walker_look", "", [Round(degrees)])
    return { dx: Round(degrees / degPerPixel), dy: pitchPixels, startedAt: QpcMs()
        , durationMs: Random(WALKER_SWING_MIN_MS, WALKER_SWING_MAX_MS), sentX: 0, sentY: 0 }
}

; Once a combination's hold is up, the next one round, or now and then a short
; let-go; a walk towards the spot is held longer.
StepWalkerKeys(walker, root) {
    now := A_TickCount
    if (now < walker.comboUntil)
        return
    if (walker.held && Random(0.0, 1.0) < WALKER_LET_GO_CHANCE) {
        ReleaseWalkKeys(walker)
        walker.comboUntil := now + Random(WALKER_HOLD_MIN_MS, WALKER_HOLD_MAX_MS)
        return
    }
    UpdateWalkerSpot(walker, root)
    cameraYaw := ReadCameraYaw()
    walker.roll := NextRoll(walker, root, cameraYaw)
    combo := WALKER_ROLL[walker.roll]
    holdMs := Random(WALKER_HOLD_MIN_MS, WALKER_HOLD_MAX_MS)
    if (Abs(AngleDelta(cameraYaw + combo.angle, BearingTo(root.position, walker.spot))) <= WALKER_TOWARDS_DEG)
        holdMs *= WALKER_TOWARDS_HOLD_TIMES
    HoldWalkKeys(walker, combo)
    walker.comboUntil := now + holdMs
}

; The neighbour the same way round, or mostly so; one that would leave the
; area gives way to the other neighbour, and when both would, to whichever
; combination walks most nearly towards the spot.
NextRoll(walker, root, cameraYaw) {
    if (Random(0.0, 1.0) >= WALKER_SAME_WAY_CHANCE)
        walker.way := -walker.way
    first := RollStep(walker.roll, walker.way)
    if (StaysInArea(root, cameraYaw + WALKER_ROLL[first].angle))
        return first
    walker.way := -walker.way
    second := RollStep(walker.roll, walker.way)
    if (StaysInArea(root, cameraYaw + WALKER_ROLL[second].angle))
        return second
    return RollTowards(cameraYaw, BearingTo(root.position, walker.spot))
}

RollStep(roll, way) {
    return Mod(roll - 1 + way + WALKER_ROLL.Length, WALKER_ROLL.Length) + 1
}

RollTowards(cameraYaw, bearing) {
    best := 1
    for combo in WALKER_ROLL {
        if (Abs(AngleDelta(cameraYaw + combo.angle, bearing)) < Abs(AngleDelta(cameraYaw + WALKER_ROLL[best].angle, bearing)))
            best := A_Index
    }
    return best
}

StaysInArea(root, yaw) {
    reach := Min(CurrentWalkSpeed() * WALKER_LOOKAHEAD_S, g_Area.halfWidth, g_Area.halfDepth)
    ahead := StepFrom([root.position[1], root.position[3]], yaw, reach)
    return IsInArea(g_Area, ahead[1], ahead[2])
}

; A random spot of the area, picked again once reached or after a while.
UpdateWalkerSpot(walker, root) {
    if (walker.spot && A_TickCount < walker.spotUntil
        && HorizontalDistanceTo(root.position, walker.spot) > WALKER_SPOT_REACHED_STUDS)
        return
    across := Random(-g_Area.halfWidth, g_Area.halfWidth)
    along := Random(-g_Area.halfDepth, g_Area.halfDepth)
    walker.spot := [g_Area.centreX + across * g_Area.rightX + along * g_Area.forwardX
        , g_Area.centreZ + across * g_Area.rightZ + along * g_Area.forwardZ]
    walker.spotUntil := A_TickCount + Random(WALKER_SPOT_MIN_MS, WALKER_SPOT_MAX_MS)
}

HoldWalkKeys(walker, combo) {
    if (walker.held = combo)
        return
    ReleaseWalkKeys(walker)
    for key in combo.keys
        Send("{" key " down}")
    walker.held := combo
}

ReleaseWalkKeys(walker) {
    if (walker.held) {
        for key in walker.held.keys
            Send("{" key " up}")
    }
    walker.held := ""
}

ClickWhenGroundIsFree(human, root) {
    walker := human.walker
    now := A_TickCount
    if (now < walker.clickAt || now < DigRun.reopenAt || now < human.openAt)
        return
    if (now >= walker.zonesAt) {
        walker.zones := ReadPlanZones()
        walker.zonesAt := now + WALKER_ZONES_MS
    }
    context := AreaPlanContext(root, walker.zones)
    stand := StepFrom([root.position[1], root.position[3]], context.yaw, context.speed * WALKER_CLICK_LEAD_S)
    if (!IsAreaSpotFree(context, StepFrom(stand, context.yaw, DIG_REACH_STUDS))) {
        walker.clickAt := now + WALKER_CHECK_MS
        return
    }
    ClickGame()
    LogDigEvent("open_click")
    walker.clickAt := now + Random(WALKER_CLICK_GAP_MIN_MS, WALKER_CLICK_GAP_MAX_MS)
}

StopWalking(walker) {
    ReleaseWalkKeys(walker)
    if (walker.walking && GetKeyState("RButton"))
        Send("{RButton up}")
    walker.walking := false
    walker.swing := ""
    walker.comboUntil := 0
}

; A tick that did not step the walk (a guard, a chore, the minigame, Roblox in
; the background) lets go of the keys, so the character never walks on unwatched.
StopWalkerIfIdle(human, tickStartedAt) {
    if (human.walker.walking && human.walker.steppedAt < tickStartedAt)
        StopWalking(human.walker)
}
