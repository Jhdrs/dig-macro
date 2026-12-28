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

; Asked for every 10 ms; with the system timer at 1 ms (timeBeginPeriod) that is
; what AutoHotkey delivers, instead of the default ~15.6 ms.
global DIG_TICK_MS := 10
global DIG_CLICK_HOLD_MS := 25
; A click that has not moved the zones by then did not register (usually sent
; during a Haste wait). Registered clicks showed their result within 36 ms.
global DIG_RESULT_TIMEOUT_MS := 150
; Clicks 41 to 75 ms after a sweet spot result were ignored, though a sweet spot
; hit carries no Haste wait; from 97 ms on all registered (measured on one PC).
global DIG_RESULT_SETTLE_MS := 100
; After a Normal Spot hit that leaves the dig open the game ignores clicks for a
; while; after a Sweet Spot hit it does not. In a 7 hour run on one PC all 85
; clicks under 600 ms after a hit that dug 19 or 20 were ignored, and none of
; 6,900 after one that dug 44 or 88. An ignored click cost the dig its next pass,
; and 14 of the run's 18 lost digs. The wait is learned during a run: an ignored
; click sent less than DIG_HIT_WAIT_REACH_MS past it raises it past that click,
; and DIG_HIT_WAIT_LANDED_TO_LOWER clicks landing in a row lower it a step.
; Later ignored clicks are misses. A click with no Endurance left teaches
; nothing: the game ignores it anyway.
global DIG_HIT_WAIT_REACH_MS := 300
global DIG_HIT_WAIT_LANDED_TO_LOWER := 5
; The game ignores clicks for a while after the minigame opens: over 3,775 digs
; on one PC, every first click under 500 ms after the macro saw it open was
; lost, and every one from 700 ms on landed. Played by hand (one PC, 43 digs),
; no click in the zone before 440 ms landed and clicks from 609 ms did. A wait
; of 700 ms let the bar pass a sweet spot left of centre in 28% of digs, and
; waiting for its way back cost 1.6 s.
global DIG_OPEN_LOCKOUT_MS := 600
; The wait is learned during a run and never goes under DIG_OPEN_LOCKOUT_MS.
; Where the game's clock can be read (IsClockShowing), its end cuts this wait
; and the hit wait short.
; With three totems placed the game ignored every first click until ~1.15 s
; (one PC). A lost first click raises the wait past it; after enough first
; clicks in a row land, it is lowered a step to find out whether it still has
; to be that long. Until a first click lands at the new wait, the run is
; adapting.
global DIG_LOCKOUT_RAISE_MARGIN_MS := 100
; Only a first click lost less than this past the wait raises it. A click lost
; long after it was ignored for another reason: in one passive run, single lost
; clicks at 1.2 and 2.7 s raised the wait to 2.75 s and the bar passed the
; sweet spot again and again before the first click.
global DIG_LOCKOUT_REACH_MS := 300
global DIG_LOCKOUT_LOWER_STEP_MS := 50
global DIG_LOCKOUT_LANDED_TO_LOWER := 30
global DIG_LOCKOUT_MAX_MS := 3000
; Pause between a dig closing and the click that opens the next one. Digging in
; place learns a longer one when it needs to (DigAnchor.ahk). The next spot is
; planned, turned to and walked to meanwhile: the character stays put while the
; minigame is open, even with W held, and walks within 30 ms of it closing
; (measured on one PC).
global DIG_REOPEN_DELAY_MS := 300
global DIG_OPEN_RETRY_MS := 1500
; After any close the shovel is still coming out: on one PC the game took the
; open click only 600 to 860 ms after the minigame closed, and a single click
; at 300 ms was refused in 21% of 8,095 digs, then waited DIG_OPEN_RETRY_MS. For
; a while the click is repeated often and not counted against the spot, as a
; player does; a click that lands as the minigame opens falls in its lockout
; and does nothing.
global DIG_FAST_REOPEN_MS := 3000
global DIG_FAST_OPEN_RETRY_MS := 100
; A spot that refuses this many clicks is blocked by something the plan missed,
; so the camera turns a little further. After DIG_MAX_NUDGES the shovel is the
; likelier problem.
global DIG_OPEN_ATTEMPTS_PER_SPOT := 2
global DIG_BLOCKED_NUDGE_DEG := 12
global DIG_MAX_NUDGES := 6
; How often a full circle of holes is checked again for one that has expired.
global DIG_WAIT_FOR_SPOT_MS := 1000
; With an area, the character must start within, and never end a walk beyond,
; this many studs of it.
global DIG_AREA_LEASH_STUDS := 6
global DIG_RETRY_AFTER_FAILED_WALK_MS := 300
; Width assumed for the hole just dug until its hitbox shows up in memory, in
; studs; replaced by the real size once one has been read. Holes measured 2 to
; 5.9 studs, by shovel, over 36,186 logged holes, so the largest is assumed: a
; smaller guess planned the second dig of a run inside the first hole.
global DIG_ASSUMED_HOLE_STUDS := 6
global DIG_SAME_HOLE_STUDS := 0.5
; The Dig GUI is torn down over a few frames when it closes, so one unreadable
; read is not yet a broken offset.
global DIG_MAX_UNREADABLE_TICKS := 20
; A finished minigame closes about a second after the last click. Now and then
; the game leaves it open with the shovel stuck. Taking the shovel out again
; closed 11 of 13 (0.25 s after the shovel was back in hand); the other 2, one
; on the Moon and one on Earth, stayed open through three tries. A pause with
; empty hands and a jump are tried next; whether either closes it is not known
; yet, so each is logged and the one that works shows up. Each step runs DIG_STUCK_FINISHED_MS after the one before. A minigame still open DIG_STUCK_LAG_WAIT_MS after the last step rejoins.
; Shift Lock was off afterwards, so it is checked again.
global DIG_STUCK_FINISHED_MS := 4000
global DIG_STUCK_LAG_WAIT_MS := 30000
global DIG_UNSTICK_STEPS := [
    { name: "reequip", emptyHandedMs: 0, status: "The minigame did not close. Taking the shovel out again..." },
    { name: "empty_hands", emptyHandedMs: 3000, status: "The minigame did not close. Putting the shovel away for a moment..." },
    { name: "jump", status: "The minigame did not close. Jumping..." }
]
global DIG_JUMP_HOLD_MS := 300
global DIG_JUMP_RISE_STUDS := 0.5
; A turn failed now and then right after a dig ended on a tester's PC (why is not
; known yet; turn_failed logs the target and the yaw reached). The spot is
; planned again after a pause, and only failures in a row stop the run.
global DIG_TURN_RETRY_MS := 1500
global DIG_MAX_TURN_FAILURES := 5
; Fast finish (off unless chosen in Settings): once the depth reaches this
; percent, the macro stops aiming and clicks wherever the bar is or only while
; it is inside the Hit zone.
global FAST_FINISH_OFF := ""
global FAST_FINISH_ANYWHERE := "anywhere"
global FAST_FINISH_IN_HIT := "hit"
global DIG_FAST_FINISH_DEPTH := 11
; A click that finishes the dig leaves the depth and zones as they were for about
; a second while the minigame closes (950 to 1050 ms, measured on two PCs), so
; after a fast click the next waits for them to change. One that went
; unregistered is sent again after this long.
global DIG_FAST_FINISH_RETRY_MS := 1500
; A missed click leaves the depth and zones as they were too, but takes 0.19 to
; 0.53 of Endurance, while Endurance drains 0.21 to 0.23 a second on its own
; (two PCs' logs, 9 hours). A fall this much beyond the drain is a miss, sent
; again at once: waiting out DIG_FAST_FINISH_RETRY_MS drained digs to nothing.
global DIG_ENDURANCE_DRAIN_PER_MS := 0.00025
global DIG_FAST_MISS_DROP := 0.1
; The game ignored clicks 45 to 70 ms after the one before and took them 135 to
; 175 ms after it (logs from two PCs), so a fast click waits this long.
global DIG_FAST_CLICK_GAP_MS := 150
; A fast click digs like a Normal Spot one, after which the game ignores clicks
; for a while. In one tester's logs (4 runs, 13,500 digs), a fast click under
; 700 ms after another was ignored 45 to 60% of the time and one from 700 ms on
; 2%; the retry 1.5 s later lost 4 digs to Endurance running out.
global DIG_FAST_AFTER_FAST_MS := 700
global DIG_RUN_PRIORITY := "AboveNormal"
; SetThreadExecutionState: ES_CONTINUOUS alone clears the request.
global ES_CONTINUOUS := 0x80000000
global ES_SYSTEM_REQUIRED := 0x1
global g_FastFinish := FAST_FINISH_OFF
; The shovel Fast finish is used with, or "" for any. Read as each dig opens, so
; a Gear swap shovel can dig without it.
global g_FastFinishShovel := ""
; A passive run only plays the minigame. Opening it, moving, turning, Shift Lock
; and every automation are left to the player.
global DIG_PASSIVE_WAITING_TEXT := "Waiting for the minigame..."
; With rarities chosen in Settings, a dig whose cutscene is not one of
; them is cancelled by taking the shovel out again, as a player would. The
; cutscene showed 80 to 125 ms after the minigame opened on one PC, 166 to 223
; ms on another and once 430 ms there, after which a Divine was cancelled. A dig
; with no cutscene yet is cancelled after DIG_RARITY_DECIDE_MS, or twice the
; slowest cutscene seen this run if that is longer, up to the maximum.
global g_WantedRarities := []
; Skip just while: "" filters every dig; otherwise only digs that open while
; this weather or event (a name from WORLD_CONDITIONS) is active.
global g_SkipWhile := ""
; While digging in place (and chosen in Settings), Divine and Prismatic digs are
; cancelled the same way: their banner could give away digging in one spot.
global DIG_BANNER_RARITIES := ["Divine", "Prismatic"]
global g_SkipBannerRarities := false
; After a cancelled dig the game took the open click only 600 to 860 ms after
; the minigame closed (one PC); digging in place would count an earlier click
; as refused.
global DIG_ANCHOR_REOPEN_AFTER_SKIP_MS := 900
global DIG_RARITY_DECIDE_MS := 300
global DIG_RARITY_DECIDE_FACTOR := 2
global DIG_RARITY_DECIDE_MAX_MS := 1000
global DIG_CANCEL_RETRY_MS := 2000
global DIG_MAX_CANCELS_PER_DIG := 3
global DIG_STATUS_INTERVAL_MS := 250
; Roblox usually shows Disconnected within several seconds of losing the
; connection; how long it takes on every PC and connection is not measured.
global DIG_DISCONNECT_PROMPT_WAIT_MS := 20000
global DIG_DISCONNECT_PROMPT_POLL_MS := 250
global DIG_DISCONNECT_CHECK_MS := 1000
global DIG_LOG_DIR := DIG_DATA_DIR "\logs"
global OFFSETS_LOG_PATH := DIG_LOG_DIR "\offsets.log"
global DIG_LOG_HEADER := "time_ms,event,bar,strong_x,strong_w,hit_x,hit_w,health,depth,velocity,lead,effective_lead,kind"

global DigRun := ""
global g_DigCalibrating := false
global g_DigTickActive := false
; Offsets are checked as soon as Roblox is open, before Start, and again after
; it restarts or updates. Looking Roblox up costs ~12 ms of process listing; a
; failed or incomplete check (Roblox still loading, no character yet, no
; offsets yet) waits longer, and the feed download and a failed core search
; behind it are cached for a minute.
global DIG_OFFSETS_CHECK_MS := 3000
global DIG_OFFSETS_RETRY_MS := 20000
global g_OffsetsRetryAt := 0

; Some offsets can only be checked with the character spawned (on the title
; screen it has none), so a check that ended without them runs again.
CheckRobloxOffsets() {
    global g_OffsetsRetryAt

    if (DigRun || ChiselRun || g_Updating || A_TickCount < g_OffsetsRetryAt || !IsRobloxInDig())
        return
    attached := IsSameRobloxAttached()
    if (attached && !MissingOffsets().Length)
        return
    if (!attached && !GetRobloxPID())
        return
    if (attached)
        ResetRobloxAttachmentState()
    if (!AttachOrExplain() || MissingOffsets().Length)
        g_OffsetsRetryAt := A_TickCount + DIG_OFFSETS_RETRY_MS
}

; Outside DIG (Roblox's home screen, another game) there is no game in memory,
; and looking for new offsets there held the window for 25 s each time, so
; memory waits until Roblox's log shows DIG joined. A Roblox that writes no log
; where it is looked for is read regardless. The background session also lets
; DIG load first, as it opens Roblox itself.
IsRobloxInDig() {
    if (DIG_IS_AGENT)
        return HasDigSettled()
    return DigJoinedAt() != 0 || NewestRobloxLog() = ""
}

; Every step of an offsets check, in the logs Zip logs gathers, so a check that
; failed on another PC can be read afterwards.
LogOffsetsStep(progress, detail) {
    DirCreate(DIG_LOG_DIR)
    try FileAppend(FormatTime(, "yyyy-MM-dd HH:mm:ss") " " progress (detail = "" ? "" : ": " detail) "`n", OFFSETS_LOG_PATH, "UTF-8")
}

; True when attached, after telling the player why not otherwise.
AttachOrExplain() {
    try {
        AttachForDig()
        return true
    } catch as err {
        ShowDigProblem(err.Message)
        return false
    }
}

ToggleMacroOverlay() {
    if (g_BackgroundControl) {
        SendAgentCommand(AGENT_OVERLAY_COMMAND)
        return
    }
    if (g_Overlay) {
        StopOverlay()
        return
    }
    if (DigRun && g_OverlayOffAtStart) {
        ShowDigStatus("The overlay stays off while digging. Change it under Display in Settings.")
        return
    }
    if (AttachOrExplain())
        StartOverlay()
}

; The overlay shows the area while it is dragged. The area cannot change under
; a running macro.
SelectMacroArea() {
    if (g_BackgroundControl) {
        SendAgentCommand(AGENT_MARK_COMMAND)
        return
    }
    if (DigRun) {
        ShowDigProblem("Stop the macro before changing the area.")
        return
    }
    if (!AttachOrExplain())
        return
    if (!g_Overlay)
        StartOverlay()
    try {
        StartAreaSelection()
        ShowDigStatus("Drag over the ground to mark the area. Esc cancels.")
    } catch as err {
        ShowDigProblem(err.Message)
    }
}

; Without an area the macro digs in place, turning between digs.
ClearMacroArea() {
    global g_Area

    if (g_BackgroundControl) {
        SendAgentCommand(AGENT_CLEAR_COMMAND)
        return
    }
    if (DigRun) {
        ShowDigProblem("Stop the macro before clearing the area.")
        return
    }
    g_Area := ""
    if (FileExist(AREA_PATH))
        FileDelete(AREA_PATH)
    ShowDigStatus("No area: the macro will dig turning in place.")
}

ToggleDigCalibration() {
    global g_DigCalibrating

    g_DigCalibrating := !g_DigCalibrating
    ShowDigStatus(g_DigCalibrating ? "Calibration: each dig tries a different click lead." : "Calibration off.")
}

; Calibration varies the lead between aims so the log can show which one works.
NewDigAim(lateAllowance) {
    if (!g_DigCalibrating)
        return NewAim(DIG_CLICK_LEAD_MS, lateAllowance)
    return NewAim(DIG_CALIBRATION_LEADS[Random(1, DIG_CALIBRATION_LEADS.Length)], lateAllowance)
}

ToggleDigMacro() {
    if (DigRun)
        StopDigMacro()
    else
        StartDigMacro()
}

StartDigMacro() {
    ready := ReadyDigRun(PrepareActiveRun)
    if (!ready)
        return
    MoveCursorToRobloxCentre()
    StartDigRun(NewDigRun(ready), "Starting...")
}

; True when the passive run started.
StartPassiveDig() {
    ready := ReadyDigRun(PreparePassiveRun)
    if (!ready)
        return false
    passiveRun := NewDigRun(ready)
    passiveRun.passive := true
    passiveRun.guard := ""
    passiveRun.blockHop := ""
    StartDigRun(passiveRun, DIG_PASSIVE_WAITING_TEXT)
    return true
}

; prepare readies the game for the run and returns { shovel, anchor }. Returns
; that, or "" after telling the player why the run cannot start.
ReadyDigRun(prepare) {
    if (!WinActive("ahk_exe " ROBLOX_INSTANCE)) {
        ShowDigProblem("Bring Roblox to the front and press Start (F1).")
        return ""
    }
    BeginRunSystemSettings()
    try {
        AttachForDig()
        return prepare()
    } catch as err {
        EndRunSystemSettings()
        ReleaseGameInputs()
        ShowDigProblem(err.Message)
        return ""
    }
}

; A 1 ms timer resolution keeps Sleep and the minigame reads on time. Above
; normal priority keeps the reads going while the PC is saturated: in one run,
; minutes at 90 to 100% CPU left the minigame unread for 2.1 s and a dig was lost.
; Without the system request, Windows sleeps after its idle time, which a long
; run reaches with nobody at the PC.
BeginRunSystemSettings() {
    DllCall("winmm\timeBeginPeriod", "UInt", 1)
    ProcessSetPriority(DIG_RUN_PRIORITY)
    DllCall("SetThreadExecutionState", "UInt", ES_CONTINUOUS | ES_SYSTEM_REQUIRED)
}

EndRunSystemSettings() {
    DllCall("winmm\timeEndPeriod", "UInt", 1)
    ProcessSetPriority("Normal")
    DllCall("SetThreadExecutionState", "UInt", ES_CONTINUOUS)
}

NewDigRun(prepared) {
    return {
        parts: 0, aim: NewDigAim(DIG_LATE_ALLOWANCE), lateClicks: NewLateClicks(), pending: "", lastState: "", unreadableTicks: 0, aimFrom: 0, rarity: "", world: "", openedAt: 0, cancels: 0, cancelledAt: 0, skipped: 0, fastReopenUntil: 0, filterRarity: false, totemRetryAt: 0, totemTriedAt: 0, openLockout: DIG_OPEN_LOCKOUT_MS, clockAt: 0, firstClickSent: false, landedInARow: 0, adapting: false, slowestCutscene: 0, promptCheckAt: 0,
        openAttempts: 0, nextOpenAt: 0, reopenAt: 0, fastClick: "", lastClickAt: 0, statusAt: 0, planned: false, nudges: 0, seenHoles: Map(),
        digSpot: "", pendingHole: "", holeStuds: DIG_ASSUMED_HOLE_STUDS, badSpots: Map(),
        finishedAt: 0, unsticks: 0, joinedServerAt: A_TickCount, completed: 0, lost: 0, sold: 0, hornRetryAt: 0, turnFailures: 0, shovel: prepared.shovel, logPath: CreateDigLog(),
        digRarity: "", startedAt: A_TickCount, discord: NewDiscordRun(), lastReadAt: 0, longestReadGap: 0, lastBar: "", perf: NewPerfWindow(), turnAhead: "", drops: Map(), digDrops: "", hitWait: { ms: 0, landedInARow: 0 }, lastWeakHitAt: 0, freeCursor: prepared.human ? true : false, missedInARow: 0, pcBusy: "",
        passive: false, anchor: prepared.anchor, mouseTurn: prepared.mouseTurn, human: prepared.human, guard: (g_PlayerGuard && !g_GuardsOff) ? NewPlayerGuard(g_PlayerGuardFilter, g_PlayerGuardLook ? prepared.degPerPixel : "") : "", serverGuard: prepared.serverGuard, blockHop: g_GuardsOff ? "" : NewBlockHop(), discordPause: NewDiscordPause(), discordLeave: "",
        skipBanners: prepared.anchor != "" && g_SkipBannerRarities, summary: NewSessionTally(), favorite: NewFavoriteWatch()
    }
}

; The timer starts last: its first tick can end the run (a guard leaving the
; server), and nothing after it may still expect DigRun.
StartDigRun(newRun, status) {
    global DigRun

    DigRun := newRun
    if (g_OverlayOffAtStart)
        StopOverlay()
    LogPcDetails()
    if (DigRun.anchor)
        LogAnchor(DigRun.anchor)
    if (DigRun.mouseTurn != "")
        LogDigEvent("mouse_turn", "", [Round(DigRun.mouseTurn, 4)])
    if (DigRun.human)
        LogDigEvent("human_move", "", [Round(DigRun.human.degPerPixel, 4), DigRun.human.style])
    if (DigRun.guard && DigRun.human)
        KeepDiggingNearDiggers(DigRun.guard)
    if (DigRun.guard)
        LogPlayerGuard(DigRun.guard)
    StartDiscordStatus(DigRun)
    ShowDigStatus(status)
    SetTimer(DigTick, DIG_TICK_MS)
}

; Everything a run that moves on its own needs before the first dig: the shovel
; in hand and, when digging in place, the spot faced now. Digging in place
; never walks, so the area does not apply.
PrepareActiveRun() {
    ConfirmStartProblems()
    serverGuard := g_GuardsOff ? "" : ConfirmServerAtStart()
    if (!g_DigInPlace)
        RequireNearArea()
    facing := YawFromRotation(ReadRootFrame().rotation)
    shovel := TakeShovelOut()
    ShowDigStatus("Checking Shift Lock...")
    EnsureShiftLock()
    degPerPixel := MeasureMouseIfNeeded()
    return { shovel: shovel, anchor: g_DigInPlace ? NewAnchor(facing, degPerPixel) : ""
        , mouseTurn: IsMouseTurnChosen() ? degPerPixel : "", human: NewHumanMove(degPerPixel), degPerPixel: degPerPixel, serverGuard: serverGuard }
}

; Measured once for digging in place, for turning with the mouse, for
; dragging the camera like a player and for the player guard to look.
MeasureMouseIfNeeded() {
    if (g_DigInPlace || IsMouseTurnChosen() || IsHumanMoveChosen() || (g_PlayerGuard && !g_GuardsOff && g_PlayerGuardLook && !DIG_IS_AGENT))
        return MeasureDegPerPixel()
    return ""
}

; Horns, totems and gear are first needed long into a run, often with nobody
; watching, so what they lack is listed at Start. Throws when the player chooses
; not to start.
ConfirmStartProblems() {
    hotbar := ReadHotbar()
    problems := []
    for found in [HornStartProblems(hotbar), TotemStartProblems(hotbar), GearStartProblems(hotbar), SellStartProblems()]
        problems.Push(found*)
    if (!problems.Length)
        return
    ; Nobody can answer a question in the background session or from Discord.
    if (DIG_IS_AGENT || g_StartingFromDiscord)
        throw Error("Not started, these will not work: " JoinLines(problems, "; "))
    list := ""
    for problem in problems
        list .= "- " problem "`n"
    if (MsgBox(Format("These will not work:`n`n{}`nStart anyway?", list), "DIG Macro", "YesNo Icon! " DIG_MSGBOX_OPTIONS) != "Yes")
        throw Error("Start cancelled.")
    if (!FocusRoblox())
        throw Error("Bring Roblox to the front and press Start (F1).")
}

; A passive run takes the game as the player left it.
PreparePassiveRun() {
    return { shovel: "", anchor: "", mouseTurn: "", human: "", degPerPixel: "", serverGuard: "" }
}

StopDigMacro() {
    global g_DigStopRequested

    if (g_DigTickActive)
        g_DigStopRequested := true
    if (DigRun)
        EditDiscordStatus(DigRun, "Stopped", DISCORD_COLOR_STOPPED)
    EndDigRun("Stopped.")
    ShowDigStatus("Stopped.")
}

FailDigMacro(reason) {
    if (DigRun) {
        NotifyDiscordProblem(DigRun, reason)
        ClipIfProblem(DigRun)
    }
    EndDigRun(reason)
    ShowDigProblem(reason)
}

EndDigRun(reason) {
    global DigRun

    SetTimer(DigTick, 0)
    ReleaseGameInputs()
    ShowDigTarget("")
    ReleaseOverlay()
    if (!DigRun)
        return
    LogDigEvent("stopped", "", [StrReplace(reason, ",", ";")])
    EndRunSystemSettings()
    EndSessionSummary(DigRun, reason)
    RefreshDigWindow()
    DigRun := ""
}

; With an area, digging starts only from inside it or close by, so the macro
; never sets off walking across the map.
RequireNearArea() {
    if (!g_Area)
        return
    position := ReadRootFrame().position
    if (!IsInArea(ExpandArea(g_Area, DIG_AREA_LEASH_STUDS), position[1], position[3]))
        throw Error("You are away from the dig area. Walk into it (the Overlay shows it) or clear it.")
}

; A Stop (F1) that lands while this tick waits makes the wait throw DigStopped
; (see ThrowIfDigStopped), so the turn, walk, sale or horn ends there.
DigTick() {
    global g_DigTickActive, g_DigStopRequested

    if (!DigRun)
        return
    g_DigTickActive := true
    tickStartedAt := QpcMs()
    try {
        RunDigTick()
    } catch TurnError as err {
        RecoverFromTurn(err)
    } catch as err {
        StopUnlessDisconnecting(err)
    } finally {
        if (DigRun)
            NotePerf(QpcMs() - tickStartedAt)
        if (DigRun && DigRun.human)
            StopWalkerIfIdle(DigRun.human, tickStartedAt)
        if (g_DigStopRequested)
            ReleaseGameInputs()
        g_DigTickActive := false
        g_DigStopRequested := false
    }
}

; A step that fails as Roblox loses the connection fails before Roblox shows
; Disconnected, which takes some seconds; the next tick then reconnects.
StopUnlessDisconnecting(err) {
    if (!DigRun)
        return
    ReleaseGameInputs()
    UpdateDigStatus("Checking the connection to Roblox...")
    deadline := A_TickCount + DIG_DISCONNECT_PROMPT_WAIT_MS
    while (DigRun && !FindDisconnectPrompt()) {
        if (A_TickCount >= deadline) {
            FailDigMacro(Format("Stopped: {}", err.Message))
            return
        }
        Sleep(DIG_DISCONNECT_PROMPT_POLL_MS)
    }
}

RecoverFromTurn(err) {
    if (!DigRun)
        return
    ReleaseGameInputs()
    DigRun.turnFailures += 1
    LogDigEvent("turn_failed", "", [DigRun.turnFailures, err.Extra, StrReplace(err.Message, ",", ";")])
    if (DigRun.turnFailures >= DIG_MAX_TURN_FAILURES) {
        FailDigMacro(Format("Stopped: {}", err.Message))
        return
    }
    DigRun.planned := false
    DigRun.nextOpenAt := A_TickCount + DIG_TURN_RETRY_MS
    ShowDigStatus("The camera did not turn. Trying again...")
    try {
        EnsureShiftLock()
    } catch as shiftLockErr {
        if (DigRun)
            FailDigMacro(Format("Stopped: {}", shiftLockErr.Message))
    }
}

; The server guard goes first: a pause for a nearby player must not keep it from
; stopping the run or leaving the server.
IsHeldByGuards() {
    held := (DigRun.serverGuard && IsPausedForServer(DigRun.serverGuard))
        || (DigRun.blockHop && IsHeldByBlockHop(DigRun.blockHop))
        || (DigRun.guard && IsPausedForPlayers(DigRun.guard))
    if (held)
        KeepActiveWhileGuarded(DigRun)
    return held
}

RunDigTick() {
    if (!IsSameRobloxAttached()) {
        FailDigMacro("Stopped: Roblox closed or restarted.")
        return
    }
    NoteNearbyPlayers(DigRun.summary)
    if (DigRun.discordLeave) {
        LeaveServerFromDiscord(DigRun.discordLeave)
        return
    }
    if (!WinActive("ahk_exe " ROBLOX_INSTANCE)) {
        StopTurnAhead()
        DigRun.aim := NewDigAim(DigRun.lateClicks.allowance)
        UpdateDigStatus("Paused: bring Roblox to the front.")
        return
    }
    if (IsPausedFromDiscord(DigRun.discordPause))
        return
    if (IsHeldByGuards())
        return
    if (CancelPurchaseWindow())
        return
    if (!DigRun.passive && ResumedAfterDisconnect())
        return
    if (!DigRun.passive && !DigRun.parts && IsServerHopDue(DigRun)) {
        HopServer(Format("{} minutes in this server.", g_ServerHopMinutes), g_ServerHopTarget)
        return
    }
    UpdateDiscordIfDue(DigRun)

    parts := ResolveDigParts(DigRun.parts)
    if (!parts) {
        HandleDigClosed()
        return
    }
    if (parts != DigRun.parts)
        BeginDig(parts)
    HandleDigOpen(parts)
}

BeginDig(parts) {
    HoldOverlay()
    if (DigRun.human)
        StopWalking(DigRun.human.walker)
    DigRun.parts := parts
    DigRun.aim := NewDigAim(DigRun.lateClicks.allowance)
    DigRun.pending := ""
    DigRun.openAttempts := 0
    DigRun.nudges := 0
    DigRun.unreadableTicks := 0
    DigRun.aimFrom := QpcMs() + DigRun.openLockout
    DigRun.clockAt := 0
    DigRun.firstClickSent := false
    DigRun.lastWeakHitAt := 0
    DigRun.fastClick := ""
    shovelName := ReadEquippedToolName()
    DigRun.fastFinish := IsFastFinishOn(shovelName)
    DigRun.digDrops := DropsForShovel(shovelName)
    DigRun.finishedAt := 0
    DigRun.unsticks := 0
    DigRun.turnFailures := 0
    DigRun.digSpot := CurrentDigSpot()
    DigRun.rarity := ""
    DigRun.digRarity := ""
    DigRun.openedAt := QpcMs()
    DigRun.cancels := 0
    DigRun.cancelledAt := 0
    DigRun.filterRarity := !DigRun.passive && IsRarityFilterOn()
    DigRun.lastReadAt := 0
    DigRun.longestReadGap := 0
    DigRun.turnAhead := ""
    if (DigRun.anchor)
        NoteAnchoredOpen(DigRun.anchor)
    LogDigEvent("open")
}

; Looked for once a second: the lookup took 4 ms on one PC, and the macro waits
; a minute before pressing Reconnect anyway. True when it reconnected.
ResumedAfterDisconnect() {
    if (A_TickCount < DigRun.promptCheckAt)
        return false
    DigRun.promptCheckAt := A_TickCount + DIG_DISCONNECT_CHECK_MS
    prompt := FindDisconnectPrompt()
    if (!prompt)
        return false
    ResumeAfterDisconnect(prompt)
    return true
}

; The dig cut off by the disconnect counts as neither completed nor lost, and
; holes are read afresh from the new server. Its own errors stop the macro
; here, since DigTick lets errors pass while the prompt is up.
ResumeAfterDisconnect(prompt) {
    ReleaseGameInputs()
    ShowDigTarget("")
    NotifyDiscord("reconnect", "Disconnected from Roblox. Reconnecting...", DISCORD_COLOR_PROBLEM)
    try {
        if (!ReconnectToServer(prompt, DigRun.shovel))
            return
        NotifyDiscord("reconnect", "Reconnected. Digging again.", DISCORD_COLOR_RUNNING)
    } catch as err {
        if (!DigRun)
            return
        if (err is ConnectionFailed)
            HopServer(err.Message, g_ServerHopTarget)
        else
            FailDigMacro(Format("Stopped: {}", err.Message))
        return
    }
    ResetRunAfterRejoin()
}

; Holes are read afresh from the new server.
ResetRunAfterRejoin() {
    ReleaseOverlay()
    DigRun.parts := 0
    DigRun.lastState := ""
    DigRun.pending := ""
    DigRun.planned := false
    DigRun.openAttempts := 0
    DigRun.nextOpenAt := 0
    DigRun.pendingHole := ""
    DigRun.seenHoles := Map()
    DigRun.aim := NewDigAim(DigRun.lateClicks.allowance)
    DigRun.favorite.seen := ""
}

HandleDigClosed() {
    if (DigRun.parts) {
        ReleaseOverlay()
        StopTurnAhead()
        ClipIfChosen(DigRun.digRarity)
        result := CountClosedDig()
        LogDigEvent(result, "", [Round(DigRun.longestReadGap)])
        NoteDigForDiscord(DigRun, result)
        NoteDigForFavorite(DigRun.favorite, result)
        NoteSessionDig(DigRun, result)
        DigRun.parts := 0
        DigRun.lastState := ""
        DigRun.planned := false
        DigRun.nextOpenAt := 0
        DigRun.reopenAt := A_TickCount + ReopenDelayMs(DigRun.anchor, result)
        DigRun.fastReopenUntil := A_TickCount + DIG_FAST_REOPEN_MS
    }
    if (DigRun.passive) {
        UpdateDigStatus(DIG_PASSIVE_WAITING_TEXT)
        return
    }
    TryOpenDig()
}

ReopenDelayMs(anchor, result) {
    if (!anchor)
        return DIG_REOPEN_DELAY_MS
    if (result = "skipped")
        return Max(DIG_ANCHOR_REOPEN_AFTER_SKIP_MS, anchor.reopenMs)
    return anchor.reopenMs
}

; Depth 0 at close means the dig finished; a cancelled dig leaves no hole; any
; other close means Endurance ran out. A boss fight, which ends when the boss
; falls or the player leaves, is not a dig.
CountClosedDig() {
    if (DigRun.lastState && DigRun.lastState.boss)
        return "boss"
    if (DigRun.lastState && DigRun.lastState.depth = 0) {
        DigRun.completed += 1
        DigRun.pendingHole := DigRun.digSpot
        return "completed"
    }
    if (DigRun.cancels) {
        DigRun.skipped += 1
        return "skipped"
    }
    DigRun.lost += 1
    return "lost"
}

; The spot is planned once per dig; after that, refused clicks move it along.
TryOpenDig() {
    if (A_TickCount < DigRun.nextOpenAt)
        return
    if (DigRun.guard && IsPlayerGuardDue(DigRun.guard))
        return
    if (DigRun.serverGuard && IsServerGuardHolding(DigRun.serverGuard))
        return
    if (DigRun.blockHop && IsBlockHopHolding(DigRun.blockHop))
        return
    if (!DigRun.human)
        RestoreShiftLock()
    if (DigRun.anchor) {
        TryOpenAnchoredDig(DigRun.anchor)
        return
    }
    if (DigRun.openAttempts >= DIG_OPEN_ATTEMPTS_PER_SPOT) {
        if (g_Area)
            SkipRefusedAreaSpot()
        else
            NudgePastBlockedSpot()
        return
    }
    if (!DigRun.planned) {
        if (DigRun.human)
            UpdateMixedStyle(DigRun.human)
        RunChoresIfDue()
    }
    if (IsWalkingStyle(DigRun.human)) {
        StepWalkingDig(DigRun.human)
        return
    }
    if (!DigRun.planned && !PlanNextDig())
        return
    ClickToOpenDig()
}

ClickToOpenDig() {
    WaitForReopen()
    AvoidPromptButtons()
    ClickGame()
    LogDigEvent("open_click")
    if (A_TickCount < DigRun.fastReopenUntil) {
        DigRun.nextOpenAt := A_TickCount + DIG_FAST_OPEN_RETRY_MS
    } else {
        DigRun.openAttempts += 1
        DigRun.nextOpenAt := A_TickCount + DIG_OPEN_RETRY_MS
    }
    UpdateDigStatus("Opening the minigame...")
}

; Once per dig, before it is planned.
RunChoresIfDue() {
    FavoriteDugItems(DigRun.favorite)
    AutoSellIfDue()
    AutoHornIfDue()
    GearSwapIfDue()
    AutoTotemIfDue()
}

WaitForReopen() {
    waitMs := Max(DigRun.reopenAt, DigRun.human ? DigRun.human.openAt : 0) - A_TickCount
    if (waitMs > 0)
        SleepUnlessStopped(waitMs)
}

; Between digs only.
AutoSellIfDue() {
    parts := ResolveInventoryParts()
    inventory := ReadInventoryCount(parts)
    if (!ShouldAutoSell(inventory))
        return
    FavoriteBeforeSale(DigRun.favorite)
    ShowDigStatus(Format("Selling the inventory ({}/{})...", inventory.count, inventory.capacity))
    try {
        sold := SellByChosenMethod(parts)
    } catch SellAnywhereMissing as err {
        LogDigEvent("sell_no_gamepass", "", [inventory.count])
        TurnOffAutoSell(err.Message)
        EnsureShiftLock()
        return
    } catch MerchantMissing as err {
        LogDigEvent("sell_no_merchant", "", [inventory.count])
        TurnOffAutoSell(err.Message)
        return
    }
    DigRun.sold += sold
    LogDigEvent("sold", "", [inventory.count, sold])
}

; Shift Lock holds the cursor in the middle of the screen, so it is switched off
; to reach the Sell Inventory button and checked back on after. A failed sale
; stops the run with its own reason; checking Shift Lock in the frozen game after
; it used to fail too and hide that reason. Start checks Shift Lock again.
SellByChosenMethod(parts) {
    TurnShiftLockBackOn()
    logStep := (event, values) => LogDigEvent(event, "", values)
    if (g_SellMethod = SELL_AT_MERCHANT)
        return SellAtMerchant(parts, logStep)
    Send("{LShift}")
    WaitUntilQpc(QpcMs() + DIG_TURN_SETTLE_MS)
    sold := SellInventory(parts, logStep)
    EnsureShiftLock()
    return sold
}

; Turns to the nearest spot clear of every no-dig zone. False while the whole
; circle is taken, to be retried once a hole has had time to expire.
FaceFreeDigSpot() {
    root := ReadRootFrame()
    zones := ReadNoDigZones()
    LogNewHoles(zones)
    AddPendingHole(zones)
    fromYaw := YawFromRotation(root.rotation)
    target := FindFreeDigYaw(root.position, fromYaw, zones)
    if (target = "") {
        UpdateDigStatus("Every spot around you has a hole. Waiting for one to clear...")
        DigRun.nextOpenAt := A_TickCount + DIG_WAIT_FOR_SPOT_MS
        return false
    }
    if (Abs(AngleDelta(target, fromYaw)) > DIG_TURN_TOLERANCE_DEG) {
        UpdateDigStatus("Turning to the next spot...")
        TurnAndFace(target)
    }
    DigRun.planned := true
    LogDigEvent("spot", "", [Round(fromYaw, 1), Round(target, 1), Round(YawFromRotation(ReadRootFrame().rotation), 1)])
    return true
}

NudgePastBlockedSpot() {
    if (DigRun.nudges >= DIG_MAX_NUDGES) {
        FailDigMacro("Stopped: the minigame did not open, even after turning. Equip the shovel and start again.")
        return
    }
    DigRun.nudges += 1
    DigRun.openAttempts := 0
    target := ReadCameraYaw() + DIG_BLOCKED_NUDGE_DEG * DIG_TURN_DIRECTION
    UpdateDigStatus("Turning to the next spot...")
    TurnAndFace(AngleDelta(target, 0))
    LogDigEvent("nudge", "", [Round(target, 1)])
}

; Moves to where the next dig opens. False while there is no spot yet.
PlanNextDig() {
    if (!g_Area)
        return FaceFreeDigSpot()
    zones := ReadPlanZones()
    if (DigRun.human)
        return GoToFreeSpot(DigRun.human, zones)
    return GoToAreaSpot(zones)
}

; The no-dig zones, with the hole of the dig that just finished.
ReadPlanZones() {
    zones := ReadNoDigZones()
    LogNewHoles(zones)
    AddPendingHole(zones)
    return zones
}

; Walks or turns to the cheapest free spot of the area, then checks the real
; landing spot before digging. False while there is none, or when this one fell
; through; the next tick plans again.
GoToAreaSpot(zones) {
    root := ReadRootFrame()
    target := ChooseAreaTarget(AreaPlanContext(root, zones))
    ShowDigTarget(target)
    if (!target) {
        UpdateDigStatus("No free spots in the area. Waiting for a hole to clear...")
        DigRun.nextOpenAt := A_TickCount + DIG_WAIT_FOR_SPOT_MS
        return false
    }
    UpdateDigStatus(target.walk ? "Walking to the next spot..." : "Turning to the next spot...")
    if (target.walk && !WalkToAreaSpot(target))
        return false
    if (!target.walk)
        TurnAndFace(target.yaw)
    if (IsSpotBlocked(CurrentDigSpot(), zones, DIG_LANDING_MARGIN)) {
        MarkBadSpot(DigRun.badSpots, target.spot, A_TickCount)
        LogDigEvent("landing_blocked", "", [Round(target.spot[1], 2), Round(target.spot[2], 2)])
        return false
    }
    DigRun.planned := true
    return true
}

AreaPlanContext(root, zones) {
    return { position: root.position, yaw: YawFromRotation(root.rotation), zones: zones
        , area: g_Area, badSpots: DigRun.badSpots, speed: CurrentWalkSpeed(), now: A_TickCount }
}

WalkToAreaSpot(target) {
    result := WalkToDigSpot(target.spot)
    LogDigEvent("walk", "", [result.ok, result.reason, (result.missStuds = "") ? "" : Round(result.missStuds, 3), result.ms])
    position := ReadRootFrame().position
    if (!IsInArea(ExpandArea(g_Area, DIG_AREA_LEASH_STUDS), position[1], position[3]))
        throw Error("The character left the dig area.")
    if (result.ok)
        return true
    MarkBadSpot(DigRun.badSpots, target.spot, A_TickCount)
    DigRun.nextOpenAt := A_TickCount + DIG_RETRY_AFTER_FAILED_WALK_MS
    return false
}

; A spot that would not open is skipped for a while. Many in a row point to the
; shovel rather than the spots.
SkipRefusedAreaSpot() {
    if (DigRun.nudges >= DIG_MAX_NUDGES) {
        FailDigMacro("Stopped: the minigame did not open at several spots. Equip the shovel and start again.")
        return
    }
    DigRun.nudges += 1
    DigRun.openAttempts := 0
    DigRun.planned := false
    spot := CurrentDigSpot()
    MarkBadSpot(DigRun.badSpots, spot, A_TickCount)
    LogDigEvent("refused", "", [Round(spot[1], 2), Round(spot[2], 2)])
}

; Marks the chosen spot in the overlay, or clears the mark.
ShowDigTarget(target) {
    global g_OverlayMarker

    if (!target) {
        g_OverlayMarker := ""
        return
    }
    groundY := ReadRootFrame().position[2] - DIG_ROOT_TO_GROUND
    g_OverlayMarker := { point: [target.spot[1], groundY, target.spot[2]], text: (target.walk ? "Next spot: walking" : "Next spot: turning") }
}

; The hole of the dig that just finished may not be in memory yet when the next
; spot is planned. Until its hitbox appears, it is stood in for by a square of
; the last hole size read, centred where that dig landed. Used for one plan.
AddPendingHole(zones) {
    pending := DigRun.pendingHole
    DigRun.pendingHole := ""
    if (!pending)
        return
    for zone in zones {
        if (InStr(zone.name, "_Crater_Hitbox")
            && Abs(zone.position[1] - pending[1]) < DIG_SAME_HOLE_STUDS && Abs(zone.position[3] - pending[2]) < DIG_SAME_HOLE_STUDS)
            return
    }
    zones.Push(HoleStandIn(pending, DigRun.holeStuds))
}

HoleStandIn(spot, holeStuds) {
    return { addr: 0, name: "pending", rotation: [1, 0, 0, 0, 1, 0, 0, 0, 1]
        , position: [spot[1], 0, spot[2]], size: [holeStuds, 1, holeStuds], shape: DIG_SHAPE_BLOCK }
}

; The hole lands where the character faced as the minigame opened, and with
; Shift Lock the camera turns the character while the minigame is open (both
; checked in the game). So the next spot is planned and turned to during the
; dig, leaving little or no turn once it closes, where the plan runs again.
; With a rarity filter this waits for the first click: a cancelled dig leaves
; no hole.
TurnAheadDuringDig() {
    if (DigRun.passive || DigRun.anchor || (DigRun.filterRarity && !DigRun.firstClickSent))
        return
    if (DigRun.human) {
        LookAheadDuringDig(DigRun)
        return
    }
    if (DigRun.freeCursor)
        return
    if (!DigRun.turnAhead) {
        fromYaw := ReadCameraYaw()
        targetYaw := PlanNextYaw()
        DigRun.turnAhead := NewStepTurn(targetYaw)
        LogDigEvent("turn_ahead", "", [Round(fromYaw, 1), (targetYaw = "") ? "" : Round(targetYaw, 1)])
    }
    StepTurn(DigRun.turnAhead)
}

; The yaw that faces the spot planned for the next dig, or "" when there is none.
; This dig's hole is not in memory until the minigame closes, so it is stood in for.
PlanNextYaw() {
    root := ReadRootFrame()
    zones := ReadNoDigZones()
    zones.Push(HoleStandIn(DigRun.digSpot, DigRun.holeStuds))
    if (!g_Area)
        return FindFreeDigYaw(root.position, YawFromRotation(root.rotation), zones)
    target := ChooseAreaTarget(AreaPlanContext(root, zones))
    return target ? target.yaw : ""
}

StopTurnAhead() {
    if (!DigRun.turnAhead)
        return
    if (DigRun.human)
        EndCameraDrag(DigRun.turnAhead)
    else
        EndStepTurn(DigRun.turnAhead)
}

; Each hole's size is logged once, to tune DIG_PLAN_MARGIN.
LogNewHoles(zones) {
    for zone in zones {
        if (DigRun.seenHoles.Has(zone.addr) || !InStr(zone.name, "_Crater_Hitbox"))
            continue
        DigRun.seenHoles[zone.addr] := true
        DigRun.holeStuds := Max(zone.size[1], zone.size[3])
        LogDigEvent("hole", "", [Round(zone.size[1], 2), Round(zone.size[2], 2), Round(zone.size[3], 2)
            , Round(zone.position[1], 2), Round(zone.position[3], 2), zone.shape])
    }
}

; A slipped, Sweet Spot or free Normal Spot click, or "" for none now.
ChooseDigClick(state) {
    plan := DigRun.human ? ChooseSlipClick(state, DigRun.human, QpcMs()) : ""
    if (!plan)
        plan := ChooseClick(state, DigRun.aim, QpcMs())
    if (!plan && g_QuickNormalClick)
        plan := ChooseNormalClick(state, DigRun.digDrops, QpcMs())
    return plan
}

HandleDigOpen(parts) {
    LogRarityChange(parts)
    CollectDugMessages(DigRun.favorite)
    state := ReadDigState(parts)
    NoteMinigameRead(state)
    if (!AcceptDigState(state))
        return
    TurnAheadDuringDig()
    if (state.depth = 0) {
        UnstickFinishedDig()
        return
    }
    if (IsSkippingRarity())
        return
    if (DigRun.fastFinish && IsNumber(state.depth) && state.depth <= DIG_FAST_FINISH_DEPTH) {
        ClickToFinish(state)
        return
    }
    if (!AreDigZonesReady(state) || IsAwaitingClickResult(state))
        return

    AddBarSample(DigRun.aim.history, state.at, state.bar)
    if (IsHeldByClock() || state.at < DigRun.aimFrom)
        return
    plan := ChooseDigClick(state)
    if (!plan) {
        UpdateDigStatus(state.boss ? "Fighting the boss" : Format("Digging: {}%", state.depth))
        return
    }
    AvoidPromptButtons()
    ; The overlay draws from a timer too; it must not land in the middle of a
    ; click timed to the millisecond.
    wasCritical := Critical("On")
    WaitUntilQpc(plan.at)
    sentAt := QpcMs()
    ClickGame()
    Critical(wasCritical)
    RememberDigClick(state, plan, sentAt)
}

; The longest time between two minigame reads is logged when the dig closes: a
; slow PC that stalls for longer than a sweet spot pass misses it.
NoteMinigameRead(state) {
    if (DigRun.lastReadAt) {
        gapMs := state.at - DigRun.lastReadAt
        DigRun.longestReadGap := Max(DigRun.longestReadGap, gapMs)
        NoteBarRead(DigRun.perf, gapMs, state.bar != DigRun.lastBar)
    }
    DigRun.lastReadAt := state.at
    DigRun.lastBar := state.bar
}

; How long a rarity cutscene lasts, and whether clicks land during it, is not
; known yet; the log records when one starts and ends.
LogRarityChange(parts) {
    rarity := ReadDigRarity(parts)
    if (rarity = DigRun.rarity)
        return
    sinceOpen := Round(QpcMs() - DigRun.openedAt)
    if (rarity != "" && DigRun.rarity = "")
        DigRun.slowestCutscene := Max(DigRun.slowestCutscene, sinceOpen)
    LogDigEvent("rarity", "", [(rarity = "") ? "none" : rarity, sinceOpen])
    DigRun.rarity := rarity
    ; The cutscene can end just before the dig closes.
    if (rarity != "")
        DigRun.digRarity := rarity
}

; Decided once, as the minigame opens: a weather that ends mid-dig changes
; nothing.
IsRarityFilterOn() {
    if (!g_WantedRarities.Length)
        return false
    if (g_SkipWhile = "")
        return true
    world := ReadWorldRules()
    LogWorldChange(world)
    return IsWorldConditionActive(world, g_SkipWhile)
}

; True while the dig waits for its cutscene or is being cancelled. A dig already
; clicked is kept: its cutscene was seen to vanish mid-dig as Roblox lost the
; connection. A cutscene of an unwanted rarity is cancelled at once.
IsSkippingRarity() {
    if (DigRun.firstClickSent)
        return false
    if (DigRun.skipBanners && HasName(DIG_BANNER_RARITIES, DigRun.rarity)) {
        CancelDig()
        return true
    }
    if (!DigRun.filterRarity || IsWantedRarity(DigRun.rarity))
        return false
    if (DigRun.rarity != "" || QpcMs() - DigRun.openedAt >= RarityDecideMs())
        CancelDig()
    return true
}

; A cutscene that came late once may come as late again on this PC.
RarityDecideMs() {
    learned := DigRun.slowestCutscene * DIG_RARITY_DECIDE_FACTOR
    return Min(DIG_RARITY_DECIDE_MAX_MS, Max(DIG_RARITY_DECIDE_MS, learned))
}

IsWantedRarity(rarity) {
    return HasName(g_WantedRarities, rarity)
}

; Taking the shovel out again closes the minigame; it is tried again while the
; minigame stays open.
CancelDig() {
    if (DigRun.cancels && QpcMs() - DigRun.cancelledAt < DIG_CANCEL_RETRY_MS)
        return
    if (DigRun.cancels >= DIG_MAX_CANCELS_PER_DIG) {
        FailDigMacro("Stopped: the minigame stays open after taking the shovel out again.")
        return
    }
    DigRun.cancels += 1
    DigRun.cancelledAt := QpcMs()
    LogDigEvent("cancel", "", [(DigRun.rarity = "") ? "none" : DigRun.rarity])
    UpdateDigStatus("Not a chosen rarity. Digging again...")
    ReequipHeldTool(0)
}

; Positions are the centre of each zone, so the bar is inside within half a width.
; The aimed click that brought the depth this low is let settle like any other:
; a fast click sent before its result settled was ignored, and the next try
; came too late to save the dig.
ClickToFinish(state) {
    if (IsAwaitingClickResult(state) || IsHeldByClock() || state.at < DigRun.aimFrom)
        return
    gapMs := DigRun.fastClick ? DIG_FAST_AFTER_FAST_MS : DIG_FAST_CLICK_GAP_MS
    if (QpcMs() - DigRun.lastClickAt < gapMs || IsAwaitingFastClick(state))
        return
    if (g_FastFinish = FAST_FINISH_IN_HIT && Abs(state.bar - state.hitX) > state.hitW / 2)
        return
    AvoidPromptButtons()
    ClickGame()
    DigRun.lastClickAt := QpcMs()
    DigRun.fastClick := { at: DigRun.lastClickAt, depth: state.depth, hitX: state.hitX, health: state.health }
    LogDigEvent("fast_click", state)
    UpdateDigStatus(Format("Digging: {}%", state.depth))
}

IsFastFinishOn(shovelName) {
    if (g_FastFinish = FAST_FINISH_OFF)
        return false
    return g_FastFinishShovel = "" || shovelName = g_FastFinishShovel
}

; Gear swap changes the shovel mid-run, and each digs its own depth.
DropsForShovel(shovelName) {
    if (!DigRun.drops.Has(shovelName))
        DigRun.drops[shovelName] := NewDigDrops()
    return DigRun.drops[shovelName]
}

IsAwaitingFastClick(state) {
    last := DigRun.fastClick
    if (!last || state.depth != last.depth || state.hitX != last.hitX)
        return false
    sinceMs := QpcMs() - last.at
    if (last.health - state.health > sinceMs * DIG_ENDURANCE_DRAIN_PER_MS + DIG_FAST_MISS_DROP)
        return false
    return sinceMs < DIG_FAST_FINISH_RETRY_MS
}

UnstickFinishedDig() {
    if (DigRun.passive)
        return
    if (!DigRun.finishedAt)
        DigRun.finishedAt := A_TickCount
    if (A_TickCount - DigRun.finishedAt < DIG_STUCK_FINISHED_MS)
        return
    if (DigRun.unsticks >= DIG_UNSTICK_STEPS.Length) {
        RejoinUnlessLagClears()
        return
    }
    DigRun.unsticks += 1
    step := DIG_UNSTICK_STEPS[DigRun.unsticks]
    LogDigEvent("stuck", "", [DigRun.unsticks, step.name])
    ShowDigStatus(step.status)
    TryUnstick(step)
    DigRun.finishedAt := A_TickCount
    EnsureShiftLock()
}

; In a lag spike the game closed one stuck minigame by itself 14.5 s after the
; last click, and left another open past all three steps, so it is given
; longer before the server is left.
RejoinUnlessLagClears() {
    if (A_TickCount - DigRun.finishedAt < DIG_STUCK_LAG_WAIT_MS) {
        UpdateDigStatus("The minigame did not close. Waiting for the game to catch up...")
        return
    }
    HopServer("The minigame stayed open.", g_ServerHopTarget)
}

TryUnstick(step) {
    if (step.name = "jump")
        Jump()
    else
        ReequipHeldTool(step.emptyHandedMs)
}

; Roblox did not jump on a bare tap of Space, so the key is held until the
; character rises.
Jump() {
    startY := ReadRootFrame().position[2]
    Send("{Space down}")
    deadline := QpcMs() + DIG_JUMP_HOLD_MS
    while (QpcMs() < deadline && ReadRootFrame().position[2] < startY + DIG_JUMP_RISE_STUDS)
        WaitUntilQpc(QpcMs() + DIG_TURN_POLL_MS)
    Send("{Space up}")
}

AcceptDigState(state) {
    if (IsDigStateReadable(state)) {
        DigRun.unreadableTicks := 0
        DigRun.lastState := state
        return true
    }
    DigRun.unreadableTicks += 1
    if (DigRun.unreadableTicks >= DIG_MAX_UNREADABLE_TICKS)
        FailDigMacro("Stopped: cannot read the minigame. Roblox may have updated.")
    return false
}

; Clicks that keep missing are usually taken by a game button over the centre;
; the run log records once what the button check saw.
NoteClickMissed(zonesMoved) {
    DigRun.missedInARow := zonesMoved ? 0 : DigRun.missedInARow + 1
    if (DigRun.missedInARow = PROMPT_CHECK_AFTER_MISSES)
        LogPromptCheck()
}

; After a click the zones jump to a new place; until they do, the bar is paused
; and the old zones are about to vanish, so nothing is aimed.
IsAwaitingClickResult(state) {
    pending := DigRun.pending
    if (!pending)
        return false
    zonesMoved := state.strongX != pending.strongX || state.strongW != pending.strongW
    if (!zonesMoved && state.at - pending.at < DIG_RESULT_TIMEOUT_MS)
        return true

    LogDigEvent(zonesMoved ? "result" : "no_result", state)
    NoteClickMissed(zonesMoved)
    if (pending.afterWeakHit)
        LearnHitWait(DigRun.hitWait, zonesMoved, pending.at - pending.afterWeakHit)
    if (pending.first)
        LearnOpenLockout(zonesMoved, pending.at - DigRun.openedAt)
    DigRun.pending := ""
    DigRun.aim := NewDigAim(DigRun.lateClicks.allowance)
    DigRun.aimFrom := state.at + DIG_RESULT_SETTLE_MS
    if (!zonesMoved || !IsNumber(state.depth) || state.depth <= 0 || state.depth >= pending.depth)
        return false
    weak := NoteDigHit(pending.depth - state.depth, state.at)
    if (pending.first)
        LearnLateAllowance(DigRun.lateClicks, pending.lateShare, weak)
    return false
}

; A weak hit holds the next click back for the learned wait. Whether it was weak.
NoteDigHit(drop, hitAt) {
    weak := IsWeakDrop(DigRun.digDrops, drop)
    NoteDigDrop(DigRun.digDrops, drop)
    DigRun.lastWeakHitAt := weak ? hitAt : 0
    if (weak)
        DigRun.aimFrom := Max(DigRun.aimFrom, hitAt + DigRun.hitWait.ms)
    return weak
}

; sinceHitMs: how long after the weak hit the click went out.
LearnHitWait(wait, landed, sinceHitMs) {
    if (!landed) {
        wait.landedInARow := 0
        if (sinceHitMs < wait.ms + DIG_HIT_WAIT_REACH_MS)
            SetHitWait(wait, Min(Max(wait.ms, sinceHitMs + DIG_LOCKOUT_RAISE_MARGIN_MS), DIG_LOCKOUT_MAX_MS))
        return
    }
    wait.landedInARow += 1
    if (wait.landedInARow < DIG_HIT_WAIT_LANDED_TO_LOWER || wait.ms = 0)
        return
    wait.landedInARow := 0
    SetHitWait(wait, Max(wait.ms - DIG_LOCKOUT_LOWER_STEP_MS, 0))
}

SetHitWait(wait, waitMs) {
    if (waitMs = wait.ms)
        return
    wait.ms := waitMs
    LogDigEvent("hit_wait", "", [Round(waitMs)])
}

; True while the game's clock holds clicks back. When it goes, the learned
; waits give way: they stand in for the clock only where it cannot be read.
IsHeldByClock() {
    if (IsClockShowing(DigRun.parts)) {
        if (!DigRun.clockAt)
            DigRun.clockAt := QpcMs()
        return true
    }
    if (DigRun.clockAt) {
        LogDigEvent("clock", "", [Round(QpcMs() - DigRun.clockAt)])
        DigRun.clockAt := 0
        DigRun.aimFrom := Min(DigRun.aimFrom, QpcMs())
    }
    return false
}

; sentAfterMs: how long after the minigame opened the first click went out.
LearnOpenLockout(landed, sentAfterMs) {
    if (!landed) {
        DigRun.landedInARow := 0
        if (sentAfterMs >= DigRun.openLockout + DIG_LOCKOUT_REACH_MS)
            return
        raised := Max(DigRun.openLockout, sentAfterMs + DIG_LOCKOUT_RAISE_MARGIN_MS)
        SetOpenLockout(Min(raised, DIG_LOCKOUT_MAX_MS))
        return
    }
    DigRun.adapting := false
    DigRun.landedInARow += 1
    if (DigRun.landedInARow < DIG_LOCKOUT_LANDED_TO_LOWER || DigRun.openLockout <= DIG_OPEN_LOCKOUT_MS)
        return
    DigRun.landedInARow := 0
    SetOpenLockout(Max(DigRun.openLockout - DIG_LOCKOUT_LOWER_STEP_MS, DIG_OPEN_LOCKOUT_MS))
}

SetOpenLockout(lockoutMs) {
    DigRun.adapting := true
    if (lockoutMs = DigRun.openLockout)
        return
    DigRun.openLockout := lockoutMs
    LogDigEvent("lockout", "", [Round(lockoutMs)])
}

; effective_lead is how long before the predicted crossing the click really went
; out, which differs from the planned lead when the plan was made late.
RememberDigClick(state, plan, sentAt) {
    DigRun.pending := { at: sentAt, strongX: state.strongX, strongW: state.strongW, depth: state.depth, first: !DigRun.firstClickSent, lateShare: plan.HasOwnProp("lateShare") ? plan.lateShare : 0
        , afterWeakHit: (state.health > 0) ? DigRun.lastWeakHitAt : 0 }
    DigRun.firstClickSent := true
    DigRun.lastClickAt := sentAt
    if (plan.kind = DIG_CLICK_NORMAL_LEARN)
        DigRun.digDrops.explored := true
    velocity := EstimateBarVelocity(DigRun.aim.history)
    effectiveLead := (plan.crossingAt = "") ? "" : Round(plan.crossingAt - sentAt, 1)
    LogDigEvent("click", state, [velocity = "" ? "" : Round(velocity * 1000, 3), DigRun.aim.lead, effectiveLead, plan.kind])
}

ClickGame() {
    Send("{LButton down}")
    WaitUntilQpc(QpcMs() + DIG_CLICK_HOLD_MS)
    Send("{LButton up}")
}

UpdateDigStatus(text) {
    if (A_TickCount - DigRun.statusAt < DIG_STATUS_INTERVAL_MS)
        return
    DigRun.statusAt := A_TickCount
    ShowDigStatus(text)
}

CreateDigLog() {
    DirCreate(DIG_LOG_DIR)
    path := DIG_LOG_DIR "\run-" FormatTime(, "yyyyMMdd-HHmmss") ".csv"
    FileAppend(DIG_LOG_HEADER "`n", path, "UTF-8")
    return path
}

; extras fills the columns after depth: velocity, lead and effective_lead.
LogDigEvent(event, state := "", extras := "") {
    fields := [Round(QpcMs()), event]
    if (state)
        fields.Push(state.bar, state.strongX, state.strongW, state.hitX, state.hitW, state.health, state.depth)
    if (extras)
        fields.Push(extras*)
    line := ""
    for value in fields
        line .= (A_Index > 1 ? "," : "") value
    try FileAppend(line "`n", DigRun.logPath, "UTF-8")
}
