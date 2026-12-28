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

; Rejoining: Roblox is closed and opened again on a public server of the place
; the player is in, or on their private server. It runs between digs after the
; chosen time, since a long stay in one server drops the frame rate, and when a
; minigame stays open through lag.

global SERVER_HOP_PUBLIC := "public"
global SERVER_HOP_PRIVATE := "private"
global SERVER_HOP_CHOICES := [
    { mode: SERVER_HOP_PUBLIC, label: "A public server" },
    { mode: SERVER_HOP_PRIVATE, label: "My private server" }
]
global SERVER_HOP_EVERY_TEXT := "Rejoin every:"
global SERVER_HOP_INTO_TEXT := "Into:"
global SERVER_HOP_NOTE := "Between digs. My private server uses the link in the Background tab. A minigame that stays open through lag rejoins too."
global SERVER_HOP_NO_LINK := "set your private server link in the Background tab to rejoin it."
; Roblox writes the place it joins in its log as placeid:<id>.
global ROBLOX_PLACE_PATTERN := "placeid:(\d+)"
global SERVER_HOP_JOIN_TIMEOUT_MS := 180000
global SERVER_HOP_POLL_MS := 1000
global SERVER_HOP_MINUTE_MS := 60000

; 0 never rejoins on time.
global g_ServerHopMinutes := 0
global g_ServerHopTarget := SERVER_HOP_PUBLIC

IsServerHopDue(run) {
    return g_ServerHopMinutes > 0 && A_TickCount - run.joinedServerAt >= g_ServerHopMinutes * SERVER_HOP_MINUTE_MS
}

; The dig under way is left as it is, counted as neither completed nor lost.
HopServer(reason, target) {
    uri := ServerHopUri(target)
    ReleaseGameInputs()
    StopTurnAhead()
    ShowDigTarget("")
    LogDigEvent("server_hop", "", [reason])
    NotifyDiscord("reconnect", reason " Rejoining...", DISCORD_COLOR_INFO)
    overlayOn := g_Overlay != ""
    StopOverlay()
    try {
        if (!JoinServer(uri, target))
            return
    } catch as err {
        if (err is DigStopped)
            throw err
        if (DigRun)
            FailDigMacro(Format("Stopped: {}", err.Message))
        return
    }
    if (overlayOn)
        StartOverlay()
    NotifyDiscord("reconnect", "Rejoined. Digging again.", DISCORD_COLOR_RUNNING)
    ResetRunAfterRejoin()
    DigRun.joinedServerAt := A_TickCount
}

ServerHopUri(target) {
    if (target = SERVER_HOP_PRIVATE)
        return PrivateServerLaunchUri(g_PrivateServerLink)
    placeId := ReadJoinedPlaceId()
    return placeId = "" ? "" : "roblox://placeId=" placeId
}

; The last place Roblox's log shows joined, or "" when it cannot be read.
ReadJoinedPlaceId() {
    path := NewestRobloxLog()
    if (path = "")
        return ""
    try {
        file := FileOpen(path, "r", "UTF-8-RAW")
    } catch {
        return ""
    }
    text := file.Read()
    file.Close()
    placeId := ""
    position := 1
    while (position := RegExMatch(text, ROBLOX_PLACE_PATTERN, &match, position)) {
        placeId := match[1]
        position += match.Len
    }
    return placeId
}

; False when the macro is stopped during it.
JoinServer(uri, target) {
    if (uri = "")
        throw Error(target = SERVER_HOP_PRIVATE ? SERVER_HOP_NO_LINK : "Roblox's log does not show which place you are in.")
    oldLog := NewestRobloxLog()
    CloseRoblox()
    if (!WaitBeforeJoin(target))
        return false
    Run(uri)
    WaitForNewServer(oldLog)
    AttachForDig()
    if (!FocusRoblox() || !WaitForRejoin())
        throw Error("the new server did not load.")
    TakeShovelOutAfterRejoin(DigRun.shovel)
    return true
}

; A public server waits as a reconnect does, for DIG to let go of the old
; session. A private one opens a server of its own, where that does not happen.
WaitBeforeJoin(target) {
    if (target = SERVER_HOP_PRIVATE)
        return true
    return CountDownUnlessStopped(RECONNECT_WAIT_MS, "Rejoining in {1} s...")
}

; Leaving first lets DIG save as it does for a player who leaves; Roblox is
; closed either way, since it stays open on its home screen.
CloseRoblox() {
    ShowDigStatus("Leaving the server...")
    LeaveExperienceWithKeys()
    ProcessClose(RBLX_PID)
    if (ProcessWaitClose(RBLX_PID, SERVER_LEAVE_WAIT_MS // 1000))
        throw Error("Roblox did not close to rejoin.")
}

; A new log shows Roblox opened again; DIG has loaded once it has settled.
WaitForNewServer(oldLog) {
    deadline := A_TickCount + SERVER_HOP_JOIN_TIMEOUT_MS
    while (A_TickCount < deadline) {
        ShowDigStatus("Rejoining...")
        SleepUnlessStopped(SERVER_HOP_POLL_MS)
        if (GetRobloxPID() && NewestRobloxLog() != oldLog && HasDigSettled())
            return
    }
    throw Error("Roblox did not join DIG again in time.")
}

AddServerHopSettings(dialog) {
    group := AddSettingsGroup(dialog, "Section", "Rejoin")
    dialog.AddText(FirstGroupRow() " w" DIG_SETTINGS_LABEL_WIDTH, SERVER_HOP_EVERY_TEXT)
    minutes := dialog.AddEdit("x+6 yp-3 w" DISCORD_REPORT_FIELD_WIDTH " Number", g_ServerHopMinutes)
    minutes.OnEvent("Change", (control, *) => OnServerHopMinutesChanged(control))
    dialog.AddText("x+6 yp+3", "minutes (0: never)")
    dialog.AddText(GroupRow(12) " w" DIG_SETTINGS_LABEL_WIDTH, SERVER_HOP_INTO_TEXT)
    into := dialog.AddDropDownList("x+6 yp-3 w" DIG_GROUP_FIELD_WIDTH " Choose" ServerHopChoiceIndex(), ServerHopLabels())
    into.OnEvent("Change", (control, *) => OnServerHopTargetChanged(control))
    FitSettingsGroup(group, dialog.AddText(GroupRow(8) " w" DIG_GROUP_INNER_WIDTH " " ThemeColor("note"), SERVER_HOP_NOTE))
}

ServerHopLabels() {
    labels := []
    for choice in SERVER_HOP_CHOICES
        labels.Push(choice.label)
    return labels
}

ServerHopChoiceIndex() {
    for choice in SERVER_HOP_CHOICES {
        if (choice.mode = g_ServerHopTarget)
            return A_Index
    }
    return 1
}

; Read between digs, so it can change while digging.
OnServerHopMinutesChanged(control) {
    global g_ServerHopMinutes

    g_ServerHopMinutes := IsInteger(control.Text) ? Integer(control.Text) : 0
    SaveDigSettings()
}

OnServerHopTargetChanged(control) {
    global g_ServerHopTarget

    g_ServerHopTarget := SERVER_HOP_CHOICES[control.Value].mode
    SaveDigSettings()
}

LoadServerHopSettings(saved) {
    global g_ServerHopMinutes, g_ServerHopTarget

    if (saved.HasOwnProp("serverHopMinutes") && IsInteger(saved.serverHopMinutes) && saved.serverHopMinutes >= 0)
        g_ServerHopMinutes := saved.serverHopMinutes
    if (!saved.HasOwnProp("serverHopTarget"))
        return
    for choice in SERVER_HOP_CHOICES {
        if (choice.mode = saved.serverHopTarget)
            g_ServerHopTarget := choice.mode
    }
}
