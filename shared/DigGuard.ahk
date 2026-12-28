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

; Player guard (off unless chosen in Settings): when another player's character
; comes close enough for their camera to reach you, the run finishes the dig
; under way, opens no other and stands still, shovel in hand, until everyone
; is farther than that again. A camera can pull back from its character as far as the game's
; MaxZoomDistance (128 studs in DIG; 128.3 measured with the camera all the way
; out), so the guard reaches that far plus a margin for what that camera sees.
; A player whose character is not loaded near you is not seen.

global g_PlayerGuard := false
global g_PlayerGuardFilter := NewPlayerFilter()
global g_PlayerGuardLook := true
; Off, a run makes none of the guards, whatever each one is set to.
global g_GuardsOff := false
global PLAYER_GUARD_VIEW_MARGIN_STUDS := 50
; Roblox's own default, used when the game's limit cannot be read.
global ROBLOX_DEFAULT_MAX_ZOOM_STUDS := 128
global PLAYER_GUARD_MAX_ZOOM_LIMIT_STUDS := 10000
global DIG_GUARD_CHECK_MS := 500
; Resuming takes everyone beyond the distance plus this margin for this long,
; so a player walking along the edge does not start and stop the run.
global DIG_GUARD_RESUME_MARGIN_STUDS := 10
global DIG_GUARD_CLEAR_MS := 5000
; Stopping the moment a player comes in reach would give the guard away, so the
; run digs on for a while first, then finishes the dig it is on.
global DIG_GUARD_REACT_MIN_MS := 1000
global DIG_GUARD_REACT_MAX_MS := 4000
; A moment into the pause, Shift Lock on, the character turns slowly part of
; the way towards the player, as someone curious would.
global DIG_GUARD_LOOK_AFTER_MIN_MS := 500
global DIG_GUARD_LOOK_AFTER_MAX_MS := 2000
global DIG_GUARD_LOOK_SHARE_MIN := 0.4
global DIG_GUARD_LOOK_SHARE_MAX := 0.7
global DIG_GUARD_LOOK_SLOWER := 2.5
; With Move like a player the run only pauses for a player this close who is not
; digging: someone digging nearby is doing what everyone in the game does. A
; player digs while the dig counter the server keeps for everyone went up this
; recently (one player: one every 2.5 to 10 s, 2026-12-14).
global HUMAN_GUARD_STUDS := 30
global DIGGER_RECENT_MS := 20000
global DIG_STATS_PATH := ["ReplicatedStorage", "PlayerStats"]
global DIG_COUNT_PATH := ["Trackers", "ItemsDug"]

; Half of Roblox's 20 minutes, so a slow tick cannot reach the limit.
global ANTI_AFK_IDLE_MS := 10 * 60000
global ANTI_AFK_TAP_MS := 50
global GUARD_SECTION_NEAR := "Near you"
global GUARD_SECTION_GAP := 6
global GUARD_SECTION_BUTTON_HEIGHT := 26
global g_GuardSection := GUARD_SECTION_NEAR

global PLAYER_GUARD_TEXT := "Pause while another player is close enough to see you"
global PLAYER_GUARD_LOOK_TEXT := "Turn towards the player while paused"
global GUARDS_OFF_TEXT := "Turn off every guard"
global PLAYER_GUARD_RECOMMEND_TEXT := "Pause digging while another player is close enough to see you?`n`nRecommended with Dig in place."

; The Guard tab shows one section at a time, picked by the buttons along its
; top. Every section starts where the first one does.
AddGuardSettings(dialog) {
    sections := GuardSections()
    buttons := AddGuardSectionButtons(dialog, sections)
    buttons[1].GetPos(&x, &y, , &height)
    position := Format("x{} y{} Section", x, y + height + DIG_GROUP_GAP)
    known := Map()
    CollectNewControls(dialog, known)
    for section in sections {
        fill := section.fill
        fill(dialog, position)
        section.controls := CollectNewControls(dialog, known)
    }
    AddGuardsOffBox(dialog, sections, x)
    ShowGuardSection(sections, g_GuardSection)
}

; Below the tallest section, so it stays in place as the sections change.
AddGuardsOffBox(dialog, sections, x) {
    bottom := 0
    for section in sections {
        for control in section.controls {
            control.GetPos(, &top, , &height)
            bottom := Max(bottom, top + height)
        }
    }
    options := Format("x{} y{} w{}", x, bottom + DIG_GROUP_GAP, DIG_SETTINGS_TEXT_WIDTH)
    box := dialog.AddCheckbox(options (g_GuardsOff ? " Checked" : "") (DigRun ? " Disabled" : ""), GUARDS_OFF_TEXT)
    box.OnEvent("Click", OnGuardsOffClicked)
}

OnGuardsOffClicked(control, *) {
    global g_GuardsOff

    g_GuardsOff := control.Value = 1
    SaveDigSettings()
}

; The Player guard checkbox is kept on the dialog: switching on Dig in place
; offers it.
GuardSections() {
    return [
        { name: GUARD_SECTION_NEAR, fill: (dialog, position) => (dialog.guardBox := AddPlayerGuardSettings(dialog, position)) },
        { name: "In the server", fill: AddServerGuardSettings },
        { name: "Chat", fill: AddChatGuardSettings },
        { name: "Block and rejoin", fill: AddBlockHopSettings }
    ]
}

AddGuardSectionButtons(dialog, sections) {
    width := (DIG_SETTINGS_TEXT_WIDTH - (sections.Length - 1) * GUARD_SECTION_GAP) // sections.Length
    buttons := []
    for section in sections {
        position := (A_Index = 1) ? "Group" : "x+" GUARD_SECTION_GAP " yp"
        chosen := section.name = g_GuardSection ? " Checked" : ""
        button := dialog.AddRadio(position " w" width " h" GUARD_SECTION_BUTTON_HEIGHT " " BS_PUSHLIKE chosen, section.name)
        button.OnEvent("Click", OnGuardSectionClicked.Bind(sections, section.name))
        buttons.Push(button)
    }
    return buttons
}

OnGuardSectionClicked(sections, name, button, *) {
    global g_GuardSection

    g_GuardSection := name
    SaveDigSettings()
    ShowGuardSection(sections, name)
    FitSettingsScroll(button.Gui)
}

ShowGuardSection(sections, name) {
    for section in sections {
        for control in section.controls
            control.Visible := section.name = name
    }
}

; The controls added to dialog since the last call, which known remembers.
CollectNewControls(dialog, known) {
    added := []
    for hwnd, control in dialog {
        if (known.Has(hwnd))
            continue
        known[hwnd] := true
        added.Push(control)
    }
    return added
}

LoadGuardSection(saved) {
    global g_GuardSection

    if (!saved.HasOwnProp("guardSection"))
        return
    for section in GuardSections() {
        if (section.name = saved.guardSection)
            g_GuardSection := section.name
    }
}

; The checkbox is read as a run starts, so it cannot change during one; the
; players it counts can. Returns the checkbox.
AddPlayerGuardSettings(dialog, position) {
    group := AddSettingsGroup(dialog, position, "Nearby players")
    box := dialog.AddCheckbox(FirstGroupRow() " w" DIG_GROUP_INNER_WIDTH (g_PlayerGuard ? " Checked" : "") (DigRun ? " Disabled" : ""), PLAYER_GUARD_TEXT)
    box.OnEvent("Click", (control, *) => SetPlayerGuard(control.Value = 1))
    AddPlayerFilterSettings(dialog, g_PlayerGuardFilter, "players")
    look := dialog.AddCheckbox(GroupRow(6) " w" DIG_GROUP_INNER_WIDTH (g_PlayerGuardLook ? " Checked" : "") (DigRun ? " Disabled" : ""), PLAYER_GUARD_LOOK_TEXT)
    look.OnEvent("Click", OnPlayerGuardLookClicked)
    FitSettingsGroup(group, look)
    return box
}

OnPlayerGuardLookClicked(control, *) {
    global g_PlayerGuardLook

    g_PlayerGuardLook := control.Value = 1
    SaveDigSettings()
}

SetPlayerGuard(on) {
    global g_PlayerGuard

    g_PlayerGuard := on
    SaveDigSettings()
    RefreshDigWindow()
}

; Offered when Dig in place is switched on without the guard. The Guard tab's
; checkbox follows when that tab has been shown.
OfferPlayerGuard(dialog) {
    if (g_PlayerGuard)
        return
    if (MsgBox(PLAYER_GUARD_RECOMMEND_TEXT, "DIG Macro", "YesNo Iconi " DIG_MSGBOX_OPTIONS) != "Yes")
        return
    SetPlayerGuard(true)
    if (dialog.HasOwnProp("guardBox"))
        dialog.guardBox.Value := 1
}

LoadPlayerGuardSettings(saved) {
    global g_PlayerGuard, g_PlayerGuardFilter, g_PlayerGuardLook, g_GuardsOff

    g_PlayerGuard := saved.HasOwnProp("playerGuard") && saved.playerGuard = 1
    g_PlayerGuardLook := !saved.HasOwnProp("playerGuardLook") || saved.playerGuardLook = 1
    g_GuardsOff := saved.HasOwnProp("guardsOff") && saved.guardsOff = 1
    g_PlayerGuardFilter := ReadSavedPlayerFilter(saved.HasOwnProp("playerGuardFilter") ? saved.playerGuardFilter : "")
}

; filter is the one the Guard tab edits, so a change applies at once.
; degPerPixel is "" when the mouse was not measured or looking is off; the guard
; then does not look.
NewPlayerGuard(filter, degPerPixel) {
    zoom := ReadMaxZoomStuds()
    return { zoom: zoom, studs: zoom.studs + PLAYER_GUARD_VIEW_MARGIN_STUDS, checkAt: 0, nearest: "", nearestAt: "", paused: false, clearSince: 0
        , pausedAt: 0, pausedMs: 0, filter: filter, pauseAt: 0, lookAt: 0, degPerPixel: degPerPixel, diggers: "" }
}

; Time a guard kept the run paused, including a pause still going on.
GuardPausedMs(guard) {
    return guard.pausedMs + (guard.paused ? A_TickCount - guard.pausedAt : 0)
}

; Also whether the zoom limit was the game's or Roblox's default.
LogPlayerGuard(guard) {
    LogDigEvent("player_guard", "", [Round(guard.studs, 1), Round(guard.zoom.studs, 1), guard.zoom.read ? "game" : "default"])
}

; { studs, read }: how far a camera can pull back from its character, as the
; game sets it, or Roblox's default when that cannot be read.
ReadMaxZoomStuds() {
    player := GetLocalPlayer()
    if (player && OFFSETS.Has("PlayerMaxZoomDistance")) {
        zoom := ReadFloat(player + (OFFSETS["PlayerMaxZoomDistance"] + 0))
        if (zoom > 0 && zoom <= PLAYER_GUARD_MAX_ZOOM_LIMIT_STUDS)
            return { studs: zoom, read: true }
    }
    return { studs: ROBLOX_DEFAULT_MAX_ZOOM_STUDS, read: false }
}

; True while the run waits for a nearby player to leave.
IsPausedForPlayers(guard) {
    if (A_TickCount >= guard.checkAt) {
        guard.checkAt := A_TickCount + DIG_GUARD_CHECK_MS
        RefreshNearestPlayer(guard)
    }
    if (!guard.paused)
        return PauseWhenDue(guard)
    if (guard.nearest != "" && guard.nearest <= guard.studs + DIG_GUARD_RESUME_MARGIN_STUDS) {
        guard.clearSince := 0
        UpdateDigStatus(Format("Paused: a player is {} studs away.", Round(guard.nearest)))
        LookTowardsPlayerOnce(guard)
        return true
    }
    if (!guard.clearSince)
        guard.clearSince := A_TickCount
    if (A_TickCount - guard.clearSince < DIG_GUARD_CLEAR_MS)
        return true
    ResumeAfterPlayer(guard)
    return false
}

; The nearest player the guard pauses for, and where they are.
RefreshNearestPlayer(guard) {
    if (guard.diggers) {
        NoteDiggers(guard.diggers)
        nearest := NearestPlayer(guard.filter, (other) => !IsDigging(guard.diggers, other.name))
    } else {
        nearest := NearestPlayer(guard.filter)
    }
    guard.nearest := nearest ? nearest.studs : ""
    guard.nearestAt := nearest ? nearest.position : ""
}

; For Move like a player: pause only for a player very close who is not digging.
KeepDiggingNearDiggers(guard) {
    guard.studs := Min(guard.studs, HUMAN_GUARD_STUDS)
    guard.diggers := Map()
}

; Each player's dig counter and when it last went up. A counter that cannot be
; read leaves the player counted as not digging, so the guard still pauses.
NoteDiggers(diggers) {
    stats := FindChildPath(GetDataModel(), DIG_STATS_PATH)
    if (!stats || !OFFSETS.Has("ValueBaseValue"))
        return
    for folder in ReadChildren(stats) {
        counter := FindChildPath(folder, DIG_COUNT_PATH)
        count := counter ? ReadDouble(counter + (OFFSETS["ValueBaseValue"] + 0)) : ""
        if (count != "")
            NoteDigCount(diggers, ReadInstanceName(folder), count)
    }
}

NoteDigCount(diggers, name, count) {
    known := diggers.Get(name, "")
    if (!known) {
        diggers[name] := { count: count, roseAt: 0 }
        return
    }
    if (count > known.count)
        known.roseAt := A_TickCount
    known.count := count
}

IsDigging(diggers, name) {
    known := diggers.Get(name, "")
    return known && known.roseAt && A_TickCount - known.roseAt < DIGGER_RECENT_MS
}

; Pauses once a near player has been near for the run's reaction time and no
; dig is open. True once paused.
PauseWhenDue(guard) {
    if (!IsPlayerNear(guard)) {
        guard.pauseAt := 0
        return false
    }
    if (!guard.pauseAt)
        guard.pauseAt := A_TickCount + Random(DIG_GUARD_REACT_MIN_MS, DIG_GUARD_REACT_MAX_MS)
    if (A_TickCount < guard.pauseAt || DigRun.parts) {
        UpdateDigStatus("A player is near. Pausing soon.")
        return false
    }
    PauseForPlayer(guard)
    return true
}

; Near for the reaction time, so no new dig opens.
IsPlayerGuardDue(guard) {
    return IsPlayerNear(guard) && guard.pauseAt && A_TickCount >= guard.pauseAt
}

PauseForPlayer(guard) {
    PauseRunFor(guard)
    guard.clearSince := 0
    guard.pauseAt := 0
    guard.lookAt := A_TickCount + Random(DIG_GUARD_LOOK_AFTER_MIN_MS, DIG_GUARD_LOOK_AFTER_MAX_MS)
    LogDigEvent("player_near", "", [Round(guard.nearest, 1)])
    ShowDigStatus(Format("Paused: a player is {} studs away.", Round(guard.nearest)))
}

; Shift Lock turns the character with the camera, so the player sees the look.
LookTowardsPlayerOnce(guard) {
    if (!guard.lookAt || A_TickCount < guard.lookAt || guard.degPerPixel = "" || guard.nearestAt = "")
        return
    guard.lookAt := 0
    TurnShiftLockBackOn()
    position := ReadRootFrame().position
    relative := AngleDelta(BearingTo(position, [guard.nearestAt[1], guard.nearestAt[3]]), ReadCameraYaw())
    drag := NewCameraDrag(relative * Random(DIG_GUARD_LOOK_SHARE_MIN, DIG_GUARD_LOOK_SHARE_MAX), guard.degPerPixel)
    drag.durationMs *= DIG_GUARD_LOOK_SLOWER
    DragCameraNow(drag)
    LogDigEvent("look_at_player", "", [Round(relative, 1), drag.dx])
}

ResumeAfterPlayer(guard) {
    ResumeRunFor(guard)
    LogDigEvent("player_gone")
    ShowDigStatus("Digging again.")
}

; Shared by every guard: { paused, pausedAt, pausedMs }. The shovel stays in
; hand: putting it away as someone arrives would give the guard away.
PauseRunFor(guard) {
    ReleaseGameInputs()
    StopTurnAhead()
    guard.paused := true
    guard.pausedAt := A_TickCount
}

ResumeRunFor(guard) {
    guard.pausedMs += A_TickCount - guard.pausedAt
    guard.paused := false
    EnsureShiftLock()
    DigRun.nextOpenAt := 0
}

; Roblox disconnects a player after 20 minutes without input. While a guard
; holds the run, a short tap of Left then Right (the camera turns and turns
; back) is that input. A_TimeIdle counts every input, the player's too. run is
; "" once a guard has stopped it.
KeepActiveWhileGuarded(run) {
    if (!run || A_TimeIdle < ANTI_AFK_IDLE_MS || !IsAnyGuardPaused(run))
        return
    for key in ["Left", "Right"] {
        Send("{" key " down}")
        WaitUntilQpc(QpcMs() + ANTI_AFK_TAP_MS)
        Send("{" key " up}")
    }
    LogDigEvent("anti_afk")
}

IsAnyGuardPaused(run) {
    for guard in [run.serverGuard, run.blockHop, run.guard] {
        if (guard && guard.paused)
            return true
    }
    return false
}

IsPlayerNear(guard) {
    return guard.nearest != "" && guard.nearest <= guard.studs
}

; { studs, position } of the nearest other player the filter counts and counts
; accepts, or "" when there is none.
NearestPlayer(filter, counts := (other) => true) {
    myRoot := ReadPartFrame(GetRootPart(GetCharacter()))
    if (!myRoot)
        return ""
    nearest := ""
    for other in ReadOtherPlayers() {
        if (!IsPlayerIncluded(filter, other.name) || !counts(other))
            continue
        studs := StudsBetween(other.position, myRoot.position)
        if (!nearest || studs < nearest.studs)
            nearest := { studs: studs, position: other.position }
    }
    return nearest
}

; [{ name, position, player }] of every other player whose character can be read.
ReadOtherPlayers() {
    others := []
    players := GetPlayers()
    if (!players)
        return others
    me := GetLocalPlayer()
    for player in ReadChildren(players) {
        if (player = me)
            continue
        position := PlayerRootPosition(player)
        if (position)
            others.Push({ name: ReadInstanceName(player), position: position, player: player })
    }
    return others
}

; "" when the offset is missing or reads no name.
ReadPlayerDisplayName(player) {
    if (!OFFSETS.Has("PlayerDisplayName"))
        return ""
    name := ReadString(player + (OFFSETS["PlayerDisplayName"] + 0))
    return RegExMatch(name, "^[[:print:]]{1,30}$") ? name : ""
}

; "" when the offset is missing or reads no user id.
ReadPlayerUserId(player) {
    if (!OFFSETS.Has("PlayerUserId"))
        return ""
    block := ReadBytes(player + (OFFSETS["PlayerUserId"] + 0), 8)
    userId := block ? NumGet(block, 0, "Int64") : 0
    return userId > 0 ? userId : ""
}

PlayerRootPosition(player) {
    character := ReadPointer(player + (OFFSETS["Character"] + 0))
    if (!IsValidUserPointer(character))
        return ""
    root := ReadPartFrame(GetRootPart(character))
    return root ? root.position : ""
}

StudsBetween(a, b) {
    return Sqrt((a[1] - b[1]) ** 2 + (a[2] - b[2]) ** 2 + (a[3] - b[3]) ** 2)
}
