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

; Follower guard (Guard tab): a player in this server who was also in
; FOLLOWER_MIN_SERVERS of your other servers in the last FOLLOWER_WINDOW_HOURS.
; Each server (its id from Roblox's log) keeps the usernames seen in it while
; the guard is on, saved so they last between runs. Friends who join you count
; too. The server guard's action applies to followers.

global FOLLOWER_PATH := DIG_DATA_DIR "\settings\servers-seen.json"
global FOLLOWER_MIN_SERVERS := 2
global FOLLOWER_WINDOW_HOURS := 24
global FOLLOWER_KEEP_SERVERS := 50
global FOLLOWER_GUARD_TEXT := "Watch for a player who was also in two of your other servers in the last day"

global g_FollowerGuard := false

NoteFollowers(guard, inServer) {
    serverId := g_FollowerGuard ? DigServerId() : ""
    if (serverId = "") {
        NoteFollowing(guard, [])
        return
    }
    if (guard.seen = "")
        guard.seen := LoadServersSeen()
    me := ReadInstanceName(GetLocalPlayer())
    others := []
    for name in inServer {
        if (name != me)
            others.Push(name)
    }
    NoteSeenInServer(guard.seen, serverId, others)
    NoteFollowing(guard, FollowersOf(guard.seen, serverId, others))
}

; Adds the names not yet seen in this server and saves when any is new.
NoteSeenInServer(seen, serverId, names) {
    server := FindSeenServer(seen, serverId)
    newNames := NamesNotIn(names, server.names)
    if (!newNames.Length)
        return
    server.names.Push(newNames*)
    SaveServersSeen(seen)
}

; The record of this server, added (and old ones dropped) on the first visit.
FindSeenServer(seen, serverId) {
    for server in seen {
        if (server.id = serverId)
            return server
    }
    while (seen.Length && (seen.Length >= FOLLOWER_KEEP_SERVERS || !IsRecentServer(seen[1])))
        seen.RemoveAt(1)
    seen.Push({ id: serverId, at: UnixNow(), names: [] })
    return seen[seen.Length]
}

IsRecentServer(server) {
    return UnixNow() - server.at <= FOLLOWER_WINDOW_HOURS * 3600
}

FollowersOf(seen, serverId, names) {
    followers := []
    for name in names {
        if (ServersSeenIn(seen, serverId, name) >= FOLLOWER_MIN_SERVERS)
            followers.Push(name)
    }
    return followers
}

; In how many recent servers, other than this one, name was seen.
ServersSeenIn(seen, serverId, name) {
    count := 0
    for server in seen {
        if (server.id != serverId && IsRecentServer(server) && HasName(server.names, name))
            count += 1
    }
    return count
}

NoteFollowing(guard, following) {
    for name in NamesNotIn(following, guard.following)
        NoteServerChange("follower_join", Format("{} was also in {} of your other servers in the last day.", name, ServersSeenIn(guard.seen, DigServerId(), name)))
    for name in NamesNotIn(guard.following, following)
        NoteServerChange("follower_leave", Format("{} left the server.", name))
    guard.following := following
}

; The saved servers, or none when the file is missing or cannot be read.
LoadServersSeen() {
    if (!FileExist(FOLLOWER_PATH))
        return []
    try {
        saved := JSON.parse(FileRead(FOLLOWER_PATH, "UTF-8"), false, false)
    } catch {
        return []
    }
    seen := []
    for server in (saved is Array ? saved : []) {
        if (IsObject(server) && server.HasOwnProp("id") && server.HasOwnProp("at") && IsNumber(server.at) && server.HasOwnProp("names") && server.names is Array)
            seen.Push(server)
    }
    return seen
}

SaveServersSeen(seen) {
    SplitPath(FOLLOWER_PATH, , &settingsDir)
    DirCreate(settingsDir)
    seenFile := FileOpen(FOLLOWER_PATH, "w", "UTF-8")
    seenFile.Write(JSON.stringify(seen))
    seenFile.Close()
}

AddFollowerGuardSettings(dialog) {
    box := dialog.AddCheckbox(GroupRow(10) " w" DIG_GROUP_INNER_WIDTH (g_FollowerGuard ? " Checked" : ""), FOLLOWER_GUARD_TEXT)
    box.OnEvent("Click", (control, *) => OnFollowerGuardClicked(control))
}

OnFollowerGuardClicked(control) {
    global g_FollowerGuard

    g_FollowerGuard := control.Value = 1
    SaveDigSettings()
    RefreshDigWindow()
}

LoadFollowerGuardSettings(saved) {
    global g_FollowerGuard

    g_FollowerGuard := saved.HasOwnProp("followerGuard") && saved.followerGuard = 1
}
