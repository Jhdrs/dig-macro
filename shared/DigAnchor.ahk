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

; Dig in place (experimental, off unless chosen in Settings). The game checks
; that the spot is free in the direction the character faces at the click that
; opens the minigame, but the dig lands where it faces once the minigame opens
; (seen on 9 digs in a row on one PC, 54 ms ping). So the camera turns to free
; ground, the click goes out, and after a wait the camera turns back to the
; spot faced at Start, before the minigame opens. Every dig lands there and the
; character never moves. Turning back too early has the click refused; too late
; lands the dig on the free ground.
; The time from the click to the minigame opening follows the ping and the
; server (a median of 340 ms in one session and 190 in another, one PC), and
; both sessions dug cleanly turning back about 40 ms before the minigame opened.
; So the wait is the quick end of the recent opening times less that margin,
; nudged by refusals and early opens. The opening times trail a sudden lag spike
; by a dig, so the wait also moves by how far Roblox's ping now is from the ping
; when those openings were timed.

global g_DigInPlace := false
; Until enough openings are timed. The player turned back 56 to 195 ms after the
; click on one PC (54 ms ping).
global DIG_ANCHOR_HOLD_START_MS := 150
global DIG_ANCHOR_HOLD_STEP_MS := 25
global DIG_ANCHOR_HOLD_MIN_MS := 25
global DIG_ANCHOR_HOLD_MAX_MS := 600
global DIG_ANCHOR_BACK_MARGIN_MS := 40
; Refusals and early opens shift the wait by at most this much either way.
global DIG_ANCHOR_ADJUST_LIMIT_MS := 150
; Openings timed, the fewest that set the wait, and which of them stands for a
; quick one (the fifth of the way from the quickest).
global DIG_ANCHOR_OPEN_SAMPLES := 10
global DIG_ANCHOR_MIN_SAMPLES := 3
global DIG_ANCHOR_QUICK_SHARE := 0.2
; A lag spike moves the wait by at most this much.
global DIG_ANCHOR_PING_SHIFT_LIMIT_MS := 300
; The player turned 82 to 115 degrees to free ground; at 90 the two spots are
; 4.5 studs apart, clear of a hole about 3.7 across.
global DIG_ANCHOR_FREE_OFFSET_DEG := 90
; A click whose minigame has not opened by then counts as refused.
global DIG_ANCHOR_OPEN_TIMEOUT_MS := 1000
global DIG_ANCHOR_MAX_REFUSALS := 8
; The game refuses an open click that comes too soon after the last dig closed:
; at 54 ms ping, 55% of the first clicks after a dig were refused whatever the
; hold, and their retry 1.3 s later opened 98% of the time (one PC, 6 hours; at
; 141 ms ping almost none were refused). So the pause after a dig is learned: a
; refused first click lengthens it, a run of first clicks that open shortens it.
global DIG_ANCHOR_REOPEN_RAISE_MS := 100
global DIG_ANCHOR_REOPEN_LOWER_MS := 25
global DIG_ANCHOR_REOPEN_LOWER_AFTER := 5
global DIG_ANCHOR_REOPEN_MAX_MS := 1500
global DIG_ANCHOR_POLL_MS := 4

; facing: the character's yaw when Start was pressed, before the Shift Lock
; test turned the camera a little. That spot is the one dug over and over.
NewAnchor(facing, degPerPixel) {
    return { yaw: facing, degPerPixel: degPerPixel, pingReader: FindPingReader(), opens: [], adjustMs: 0, pending: 0, refusals: 0, reopenMs: DIG_REOPEN_DELAY_MS, opensInARow: 0, freeYaw: "" }
}

; How long to keep facing free ground after the click.
AnchorHoldMs(anchor) {
    if (anchor.opens.Length < DIG_ANCHOR_MIN_SAMPLES)
        return ClampHold(DIG_ANCHOR_HOLD_START_MS + anchor.adjustMs)
    base := QuickOpenMs(anchor.opens) - DIG_ANCHOR_BACK_MARGIN_MS
    return ClampHold(base + anchor.adjustMs + PingShiftMs(anchor))
}

ClampHold(holdMs) {
    return Min(DIG_ANCHOR_HOLD_MAX_MS, Max(DIG_ANCHOR_HOLD_MIN_MS, holdMs))
}

QuickOpenMs(opens) {
    times := []
    for open in opens
        times.Push(open.ms)
    return NthQuickest(times, DIG_ANCHOR_QUICK_SHARE)
}

; The value share of the way from the smallest, of numbers that are not "".
NthQuickest(values, share) {
    known := []
    for value in values {
        if (value != "")
            known.Push(value)
    }
    if (!known.Length)
        return ""
    SortNumbers(known)
    return known[Max(1, Ceil(known.Length * share))]
}

; How far the ping now is from the ping while the openings were timed, or 0
; when either cannot be read.
PingShiftMs(anchor) {
    pings := []
    for open in anchor.opens
        pings.Push(open.ping)
    timedPing := NthQuickest(pings, 0.5)
    nowPing := ReadPingMs(anchor.pingReader)
    if (timedPing = "" || nowPing = "")
        return 0
    return Min(DIG_ANCHOR_PING_SHIFT_LIMIT_MS, Max(-DIG_ANCHOR_PING_SHIFT_LIMIT_MS, Round(nowPing - timedPing)))
}

SortNumbers(numbers) {
    Loop numbers.Length - 1 {
        i := A_Index + 1
        value := numbers[i]
        while (i > 1 && numbers[i - 1] > value) {
            numbers[i] := numbers[i - 1]
            i -= 1
        }
        numbers[i] := value
    }
}

NoteOpenTime(anchor, clickToOpenMs) {
    ping := ReadPingMs(anchor.pingReader)
    anchor.opens.Push({ ms: Round(clickToOpenMs), ping: ping })
    if (anchor.opens.Length > DIG_ANCHOR_OPEN_SAMPLES)
        anchor.opens.RemoveAt(1)
    LogDigEvent("anchor_open", "", [Round(clickToOpenMs), (ping = "") ? "" : Round(ping)])
}

; Also which offset read the ping, and the ping then; both "" without one.
LogAnchor(anchor) {
    ping := ReadPingMs(anchor.pingReader)
    offset := anchor.pingReader ? Format("0x{:X}", anchor.pingReader.offset) : ""
    LogDigEvent("anchor", "", [Round(anchor.yaw, 1), Round(anchor.degPerPixel, 4), offset, (ping = "") ? "" : Round(ping)])
}

; Turns the camera to yaw with the mouse, to within a degree, then waits for the
; character to face it.
FlickCameraTo(anchor, yaw) {
    TurnCameraWithMouse(anchor.degPerPixel, yaw)
    if (Abs(AngleDelta(yaw, ReadCameraYaw())) > DIG_MOUSE_TURN_TOLERANCE_DEG)
        throw TurnError("Could not turn the camera with the mouse.", , Round(yaw, 1) ";" Round(ReadCameraYaw(), 1))
    if (!WaitForFacingCamera())
        throw TurnError("The character does not turn with the camera. Turn on Shift Lock and start again.", , Round(ReadCameraYaw(), 1) ";" Round(YawFromRotation(ReadRootFrame().rotation), 1))
}

; Opens the next dig; a click still unanswered from last time was refused
; first. A full inventory refuses every click, so the chores (Auto Sell first)
; run again after a refusal.
TryOpenAnchoredDig(anchor) {
    refused := anchor.pending != 0
    if (refused)
        NoteAnchorRefused(anchor)
    if (!DigRun)
        return
    if (refused || !DigRun.planned) {
        RunChoresIfDue()
        DigRun.planned := true
    }
    ground := ReadAnchorGround()
    if (!anchor.refusals && !IsDigSpotBlocked(ground.position, anchor.yaw, ground.zones)) {
        WaitForReopen()
        ClickAtAnchor(anchor)
        return
    }
    freeYaw := FindAnchorFreeYaw(anchor, ground)
    if (freeYaw = "") {
        UpdateDigStatus("Every spot around you has a hole. Waiting for one to clear...")
        DigRun.nextOpenAt := A_TickCount + DIG_WAIT_FOR_SPOT_MS
        return
    }
    WaitForReopen()
    ClickFromFreeGround(anchor, freeYaw)
}

; Where the character stands and the holes around it, the one just dug
; included before it shows in memory.
ReadAnchorGround() {
    zones := ReadNoDigZones()
    LogNewHoles(zones)
    AddPendingHole(zones)
    return { position: ReadRootFrame().position, zones: zones }
}

; The first free direction from DIG_ANCHOR_FREE_OFFSET_DEG beside the anchored
; one. Ground just past the edge of the anchored holes could be judged taken by
; the game, and a refusal for that would look like turning back too early.
FindAnchorFreeYaw(anchor, ground) {
    return FindFreeDigYaw(ground.position, anchor.yaw + DIG_ANCHOR_FREE_OFFSET_DEG * DIG_TURN_DIRECTION, ground.zones)
}

; With no hole on the anchored spot, as after a dig the rarity filter skipped
; or once the last hole there cleared, the game takes the click facing it, so
; there is no turn to free ground and back. A refused one is retried from free
; ground.
ClickAtAnchor(anchor) {
    anchor.freeYaw := ""
    FlickCameraTo(anchor, anchor.yaw)
    ClickGame()
    clickAt := QpcMs()
    openedAt := WaitForOpenUntil(clickAt + DIG_ANCHOR_HOLD_MAX_MS)
    LogDigEvent("anchor_straight_click", "", [Round(anchor.yaw, 1), openedAt ? 1 : 0])
    if (openedAt)
        NoteOpenTime(anchor, openedAt - clickAt)
    else
        AwaitAnchoredOpen(anchor, clickAt)
}

ClickFromFreeGround(anchor, freeYaw) {
    holdMs := AnchorHoldMs(anchor)
    anchor.freeYaw := freeYaw
    FlickCameraTo(anchor, freeYaw)
    ClickGame()
    clickAt := QpcMs()
    openedAt := WaitForOpenUntil(clickAt + holdMs)
    FlickCameraTo(anchor, anchor.yaw)
    LogDigEvent("anchor_click", "", [Round(freeYaw, 1), holdMs, openedAt ? 1 : 0])
    if (!openedAt) {
        AwaitAnchoredOpen(anchor, clickAt)
        return
    }
    NoteOpenTime(anchor, openedAt - clickAt)
    AdjustAnchorHold(anchor, -DIG_ANCHOR_HOLD_STEP_MS)
}

; The minigame may still open from the click; until DIG_ANCHOR_OPEN_TIMEOUT_MS
; passes, the next click waits, then counts this one as refused.
AwaitAnchoredOpen(anchor, clickAt) {
    anchor.pending := clickAt
    DigRun.nextOpenAt := A_TickCount + DIG_ANCHOR_OPEN_TIMEOUT_MS
    UpdateDigStatus("Opening the minigame...")
}

; When the minigame opened before untilMs, that moment; otherwise 0. A dig that
; opens then lands on the free ground.
WaitForOpenUntil(untilMs) {
    while (QpcMs() < untilMs) {
        if (ResolveDigParts(0))
            return QpcMs()
        WaitUntilQpc(Min(untilMs, QpcMs() + DIG_ANCHOR_POLL_MS))
    }
    return 0
}

AdjustAnchorHold(anchor, stepMs) {
    anchor.adjustMs := Min(DIG_ANCHOR_ADJUST_LIMIT_MS, Max(-DIG_ANCHOR_ADJUST_LIMIT_MS, anchor.adjustMs + stepMs))
}

; The first click after a dig came too soon; a retry was refused because the
; camera turned back before the game took the click as aimed at free ground.
NoteAnchorRefused(anchor) {
    if (anchor.refusals)
        AdjustAnchorHold(anchor, DIG_ANCHOR_HOLD_STEP_MS)
    else
        RaiseAnchorReopen(anchor)
    anchor.pending := 0
    anchor.refusals += 1
    LogDigEvent("anchor_refused", "", [anchor.refusals, AnchorHoldMs(anchor), anchor.reopenMs])
    if (anchor.refusals >= DIG_ANCHOR_MAX_REFUSALS)
        FailDigMacro("Stopped: the minigame did not open while digging in place.")
}

NoteAnchoredOpen(anchor) {
    if (anchor.pending)
        NoteOpenTime(anchor, QpcMs() - anchor.pending)
    if (!anchor.refusals)
        LowerAnchorReopen(anchor)
    anchor.pending := 0
    anchor.refusals := 0
}

RaiseAnchorReopen(anchor) {
    anchor.opensInARow := 0
    anchor.reopenMs := Min(DIG_ANCHOR_REOPEN_MAX_MS, anchor.reopenMs + DIG_ANCHOR_REOPEN_RAISE_MS)
}

LowerAnchorReopen(anchor) {
    anchor.opensInARow += 1
    if (anchor.opensInARow < DIG_ANCHOR_REOPEN_LOWER_AFTER)
        return
    anchor.opensInARow := 0
    anchor.reopenMs := Max(DIG_REOPEN_DELAY_MS, anchor.reopenMs - DIG_ANCHOR_REOPEN_LOWER_MS)
}
