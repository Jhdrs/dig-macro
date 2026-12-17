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

; Server guard (Guard tab): watches who is in the server, wherever they are.
; Players are matched by username, the name every Player instance carries.
; Friends are counted from the game's Friend Boost buff, which shows while at
; least one friend is in, with the number of them on its stack ("x1"; seen on
; 2026-11-30, and absent with no friend in). What the run does while one is in
; is the player's choice; each arrival and departure is logged and sent to
; Discord.

global SERVER_GUARD_PAUSE := "pause"
global SERVER_GUARD_STOP := "stop"
global SERVER_GUARD_LEAVE := "leave"
global SERVER_GUARD_KEEP := "keep"
global SERVER_GUARD_CHOICES := [
    { label: "Pause until they leave", mode: SERVER_GUARD_PAUSE },
    { label: "Stop the run", mode: SERVER_GUARD_STOP },
    { label: "Leave the server", mode: SERVER_GUARD_LEAVE },
    { label: "Keep digging", mode: SERVER_GUARD_KEEP }
]
global SERVER_GUARD_CHECK_MS := 2000
global START_CHECK_TEXT_WIDTH := 300
global START_CHECK_BUTTON_WIDTH := 120
global FRIEND_BUFFS_PATH := ["HUD", "Frame", "Buffs"]
global FRIEND_BUFF_PATTERN := "i)Friend Boost$"
; Roblox's menu (Esc), its Leave key and the confirmation. The gaps let each
; screen open; a first guess, not measured. Roblox stays open on its home
; screen after leaving, and its log shows the leave.
global SERVER_LEAVE_KEYS := ["Esc", "l", "Enter"]
global SERVER_LEAVE_KEY_GAP_MS := 600
global SERVER_LEAVE_WAIT_MS := 10000
global SERVER_GUARD_FRIENDS_TEXT := "Watch for friends in the server"
global SERVER_GUARD_PLAYERS_TEXT := "Watch for these players in the server (usernames, with or without @, separated by commas):"
global SERVER_GUARD_ACTION_TEXT := "While any of these is in the server:"

global g_FriendGuard := false
global g_FriendFilter := NewPlayerFilter()
global g_WatchedPlayers := []
global g_ServerGuardAction := SERVER_GUARD_PAUSE

NewServerGuard() {
    return { present: [], friends: 0, near: Map(), watching: [], seen: "", following: [], staff: "", staffIn: [], chatSeen: "", chatFlagged: [], chatting: [], accepted: [], acceptedFriends: 0, checkAt: 0, paused: false, pausedAt: 0, pausedMs: 0 }
}

; True while the run must not dig because someone watched is in the server.
IsPausedForServer(guard) {
    if (A_TickCount >= guard.checkAt) {
        guard.checkAt := A_TickCount + SERVER_GUARD_CHECK_MS
        CheckServer(guard)
    }
    if (!IsServerGuardHolding(guard)) {
        if (guard.paused)
            ResumeAfterServerGuard(guard)
        return false
    }
    if (g_ServerGuardAction = SERVER_GUARD_LEAVE) {
        LeaveServer(WatchedInServerText(guard))
        return true
    }
    if (DigRun.parts) {
        UpdateDigStatus(Format(g_ServerGuardAction = SERVER_GUARD_STOP ? "{} Stopping after this dig." : "{} Pausing after this dig.", WatchedInServerText(guard)))
        return false
    }
    if (g_ServerGuardAction = SERVER_GUARD_STOP) {
        FailDigMacro(Format("Stopped: {}", WatchedInServerText(guard)))
        return true
    }
    if (!guard.paused) {
        PauseRunFor(guard)
        LogDigEvent("server_pause", "", [WatchedInServerText(guard)])
    }
    UpdateDigStatus(Format("Paused: {}", WatchedInServerText(guard)))
    return true
}

CheckServer(guard) {
    inServer := PlayerNamesInServer()
    NoteWatchedPlayers(guard, NamesInServer(g_WatchedPlayers, inServer))
    NoteFriends(guard, g_FriendGuard ? CountWatchedFriends(FriendsInServer(), g_FriendFilter, inServer) : 0)
    NoteWatchers(guard)
    NoteFollowers(guard, inServer)
    NoteStaff(guard, inServer)
    NoteChat(guard, inServer)
    ForgetAcceptedWhoLeft(guard)
}

; Who the guard watches now, by name (staff with their role).
WatchedNames(guard) {
    names := guard.present.Clone()
    names.Push(guard.staffIn*)
    names.Push(guard.following*)
    names.Push(guard.watching*)
    names.Push(guard.chatting*)
    return names
}

; A player let in at Start counts again once they leave and come back.
ForgetAcceptedWhoLeft(guard) {
    watched := WatchedNames(guard)
    stillIn := []
    for name in guard.accepted {
        if (HasName(watched, name))
            stillIn.Push(name)
    }
    guard.accepted := stillIn
    guard.acceptedFriends := Min(guard.acceptedFriends, guard.friends)
}

; Whether no dig may start: someone watched is in or watching, and the choice is
; not to keep digging.
IsServerGuardHolding(guard) {
    return (NamesNotIn(WatchedNames(guard), guard.accepted).Length > 0 || guard.friends > guard.acceptedFriends) && g_ServerGuardAction != SERVER_GUARD_KEEP
}

; "LeviTdor, Ann (Moderator), 2 friends in the server. Bob watching you. Ann following you."
WatchedInServerText(guard) {
    who := guard.present.Clone()
    who.Push(guard.staffIn*)
    if (guard.friends)
        who.Push(guard.friends = 1 ? "a friend" : Format("{} friends", guard.friends))
    parts := []
    if (who.Length)
        parts.Push(Format("{} in the server.", JoinNames(who)))
    if (guard.watching.Length)
        parts.Push(Format("{} watching you.", JoinNames(guard.watching)))
    if (guard.following.Length)
        parts.Push(Format("{} following you.", JoinNames(guard.following)))
    if (guard.chatting.Length)
        parts.Push(Format("{} wrote a watched word in the chat.", JoinNames(guard.chatting)))
    text := ""
    for part in parts
        text .= (A_Index = 1 ? "" : " ") part
    return text
}

ResumeAfterServerGuard(guard) {
    ResumeRunFor(guard)
    LogDigEvent("server_resume")
    ShowDigStatus("Digging again.")
}

; Leaves at once, even mid-dig, and stops the run.
LeaveServer(reason) {
    ReleaseGameInputs()
    LogDigEvent("server_leave_keys", "", [reason])
    if (LeaveExperienceWithKeys())
        FailDigMacro(Format("Left the server: {}", reason))
    else
        FailDigMacro(Format("Stopped: {} Leaving the server did not work.", reason))
}

; True once Roblox's log shows the player left DIG.
LeaveExperienceWithKeys() {
    for key in SERVER_LEAVE_KEYS {
        Send("{" key "}")
        WaitUntilQpc(QpcMs() + SERVER_LEAVE_KEY_GAP_MS)
    }
    return WaitUntilTrue(() => !DigJoinedAt(), SERVER_LEAVE_WAIT_MS)
}

NoteWatchedPlayers(guard, present) {
    for name in NamesNotIn(present, guard.present)
        NoteServerChange("server_join", Format("{} joined the server.", name))
    for name in NamesNotIn(guard.present, present)
        NoteServerChange("server_leave", Format("{} left the server.", name))
    guard.present := present
}

; Of names, those not in others.
NamesNotIn(names, others) {
    missing := []
    for name in names {
        if (!HasName(others, name))
            missing.Push(name)
    }
    return missing
}

NoteFriends(guard, friends) {
    if (friends > guard.friends)
        NoteServerChange("friend_join", Format("A friend joined the server ({} in it now).", friends))
    else if (friends < guard.friends)
        NoteServerChange("friend_leave", Format("A friend left the server ({} in it now).", friends))
    guard.friends := friends
}

NoteServerChange(event, text) {
    LogDigEvent(event, "", [text])
    NotifyDiscord("players", text, DISCORD_COLOR_INFO)
}

; How many friends are in the server, from the Friend Boost buff's stack.
FriendsInServer() {
    buffs := FindChildPath(FindPlayerGui(), FRIEND_BUFFS_PATH)
    if (!buffs)
        return 0
    for buff in ReadChildren(buffs) {
        if (!RegExMatch(ReadInstanceName(buff), FRIEND_BUFF_PATTERN) || ReadGuiVisible(buff) != 1)
            continue
        stack := FindChildByName(buff, "Stack")
        return (stack && RegExMatch(ReadGuiText(stack), "(\d+)", &count)) ? Integer(count[1]) : 1
    }
    return 0
}

; The buff only counts friends, without names: a listed friend in the server
; is taken off the count (except) or is the count (only). A listed name that is
; not a friend would skew it.
CountWatchedFriends(friends, filter, inServer) {
    if (filter.mode = PLAYER_FILTER_ALL)
        return friends
    listed := NamesInServer(filter.names, inServer).Length
    return (filter.mode = PLAYER_FILTER_EXCEPT) ? Max(0, friends - listed) : Min(friends, listed)
}

AddServerGuardSettings(dialog, position) {
    group := AddSettingsGroup(dialog, position, "In the server")
    friends := dialog.AddCheckbox(FirstGroupRow() " w" DIG_GROUP_INNER_WIDTH (g_FriendGuard ? " Checked" : ""), SERVER_GUARD_FRIENDS_TEXT)
    friends.OnEvent("Click", (control, *) => OnFriendGuardClicked(control))
    AddPlayerFilterSettings(dialog, g_FriendFilter, "friends")
    dialog.AddText(GroupRow(14) " w" DIG_GROUP_INNER_WIDTH, SERVER_GUARD_PLAYERS_TEXT)
    names := AddUsernamesEdit(dialog, GroupRow(4) " w" DIG_GROUP_INNER_WIDTH, g_WatchedPlayers)
    names.OnEvent("Change", (control, *) => OnWatchedPlayersChanged(control))
    dialog.watchedField := names
    AddWatcherGuardSettings(dialog)
    AddStaffGuardSettings(dialog)
    AddFollowerGuardSettings(dialog)
    FitSettingsGroup(group, AddServerGuardAction(dialog))
}

; Returns the list.
AddServerGuardAction(dialog) {
    labels := []
    chosen := 1
    for choice in SERVER_GUARD_CHOICES {
        labels.Push(choice.label)
        if (choice.mode = g_ServerGuardAction)
            chosen := A_Index
    }
    dialog.AddText(GroupRow(14) " w" DIG_GROUP_INNER_WIDTH, SERVER_GUARD_ACTION_TEXT)
    action := dialog.AddDropDownList(GroupRow(4) " w" DIG_GROUP_INNER_WIDTH " Choose" chosen, labels)
    action.OnEvent("Change", (control, *) => OnServerGuardActionChanged(control))
    return action
}

OnFriendGuardClicked(control) {
    global g_FriendGuard

    g_FriendGuard := control.Value = 1
    SaveDigSettings()
    RefreshDigWindow()
}

; From the menu of a player in Players nearby.
ToggleWatchedPlayer(name) {
    global g_WatchedPlayers

    if (HasName(g_WatchedPlayers, name))
        g_WatchedPlayers := NamesNotIn(g_WatchedPlayers, [name])
    else
        g_WatchedPlayers.Push(name)
    SaveDigSettings()
    RefreshDigWindow()
    ShowWatchedInSettings()
}

; Settings may be open on Guard, its field still holding the old list.
ShowWatchedInSettings() {
    settings := WinExist(DIG_SETTINGS_WINDOW " ahk_class AutoHotkeyGUI ahk_pid " ProcessExist())
    if (!settings)
        return
    dialog := GuiFromHwnd(settings)
    if (dialog.HasOwnProp("watchedField"))
        dialog.watchedField.Text := JoinNames(g_WatchedPlayers)
}

OnWatchedPlayersChanged(control) {
    global g_WatchedPlayers

    g_WatchedPlayers := ParsePlayerNames(control.Text)
    SaveDigSettings()
    RefreshDigWindow()
}

OnServerGuardActionChanged(control) {
    global g_ServerGuardAction

    g_ServerGuardAction := SERVER_GUARD_CHOICES[control.Value].mode
    SaveDigSettings()
}

LoadServerGuardSettings(saved) {
    global g_FriendGuard, g_FriendFilter, g_WatchedPlayers, g_ServerGuardAction

    g_FriendGuard := saved.HasOwnProp("friendGuard") && saved.friendGuard = 1
    g_FriendFilter := ReadSavedPlayerFilter(saved.HasOwnProp("friendFilter") ? saved.friendFilter : "")
    if (saved.HasOwnProp("watchedPlayers") && saved.watchedPlayers is Array)
        g_WatchedPlayers := ParsePlayerNames(JoinNames(saved.watchedPlayers))
    if (!saved.HasOwnProp("serverGuardAction"))
        return
    for choice in SERVER_GUARD_CHOICES {
        if (choice.mode = saved.serverGuardAction)
            g_ServerGuardAction := choice.mode
    }
}

; Checks the server before the first dig and, when someone watched is in, lets
; the player stop or start anyway; those let in do not hold the run while they
; stay. Returns the run's guard. Throws when the player stops.
ConfirmServerAtStart() {
    guard := NewServerGuard()
    guard.checkAt := A_TickCount + SERVER_GUARD_CHECK_MS
    CheckServer(guard)
    found := WatchedNames(guard)
    if (guard.friends)
        found.Push(guard.friends = 1 ? "a friend" : Format("{} friends", guard.friends))
    ; Nobody can answer in the background session or from Discord; the guard
    ; acts as chosen.
    if (!found.Length || DIG_IS_AGENT || g_StartingFromDiscord)
        return guard
    if (!AskStopOrContinue(ServerAtStartText(guard, found)))
        throw Error("Start cancelled.")
    guard.accepted := WatchedNames(guard)
    guard.acceptedFriends := guard.friends
    if (!FocusRoblox())
        throw Error("Bring Roblox to the front and press Start (F1).")
    return guard
}

; "Bob is in the server.", or a list when there are several.
ServerAtStartText(guard, found) {
    if (found.Length = 1)
        return Format("{} {} in the server.", found[1], guard.friends > 1 ? "are" : "is")
    list := ""
    for name in found
        list .= "`n- " name
    return "In the server:" list
}

; True when the player chooses to continue.
AskStopOrContinue(text) {
    answer := { continue: false }
    dialog := DigGui("+AlwaysOnTop -MinimizeBox", "DIG Macro")
    dialog.SetFont("s9", "Segoe UI")
    dialog.AddText("w" START_CHECK_TEXT_WIDTH, text)
    stop := dialog.AddButton("w" START_CHECK_BUTTON_WIDTH " Default", "Stop")
    stop.OnEvent("Click", (*) => dialog.Destroy())
    go := dialog.AddButton("x+8 w" START_CHECK_BUTTON_WIDTH, "Continue anyway")
    go.OnEvent("Click", (*) => (answer.continue := true, dialog.Destroy()))
    dialog.OnEvent("Close", (*) => dialog.Destroy())
    dialog.Show()
    WinWaitClose(dialog.Hwnd)
    return answer.continue
}
