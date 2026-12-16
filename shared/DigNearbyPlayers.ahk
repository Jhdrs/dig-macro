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

; Who came near during a run, listed from the session summary and, for past
; runs, from Misc in Settings: when each other player was within Player guard's
; distance, who came at the same time, and their display name and avatar
; headshot. The headshots come from Roblox's public thumbnail service when the
; list opens (one request, then one download a player); without a connection
; the list shows no pictures. Each run logs its players when it ends; a log
; from before that only has the summary's names and times, so its list has no
; visits, and the display names and pictures are looked up by username.

; Seen again within this long, a player is still on the same visit.
global NEARBY_VISIT_GAP_MS := 5000
global AVATAR_HEADSHOT_URL := "https://thumbnails.roblox.com/v1/users/avatar-headshot?size=48x48&format=Png&isCircular=false&userIds="
global AVATAR_BATCH := 100
global AVATAR_DIR := A_Temp "\dig-macro-avatars"
global NEARBY_LIST_WIDTH := 620
global NEARBY_LIST_ROWS := 10
global NEARBY_COLUMNS := ["Player", "Time near", "When", "Came with"]
; A row whose player has no picture points at an image that is not there.
global NEARBY_NO_ICON := 9999
global USERNAMES_LOOKUP_URL := "https://users.roblox.com/v1/usernames/users"
global ROBLOX_PROFILE_URL := "https://www.roblox.com/users/{}/profile"
global GW_OWNER := 4
global PLAYER_MENU_PROFILE := "Open profile"
global PLAYER_MENU_COPY := "Copy username"
global PLAYER_MENU_WATCH := "Watch this player"
global BROWSER_RETURN_CHECK_MS := 500
global NEARBY_LOG_EVENT := "nearby"
global PAST_RUNS_SHOWN := 30
; The players and the summary are the last lines of a log.
global LOG_TAIL_CHARS := 16384
; Logs from before the Spanish translation was dropped may be in Spanish.
global SUMMARY_NEARBY_PATTERN :="(?:Players nearby|Jugadores cerca): ([^|\r\n]*)"

; other is what ReadOtherPlayers gave.
NewNearbyPlayer(other) {
    return { name: other.name, displayName: ReadPlayerDisplayName(other.player), userId: ReadPlayerUserId(other.player), ms: 0, visits: [] }
}

NotePlayerNear(seen, stepMs, now) {
    seen.ms += stepMs
    last := seen.visits.Length ? seen.visits[seen.visits.Length] : ""
    if (last && now - last.to <= NEARBY_VISIT_GAP_MS)
        last.to := now
    else
        seen.visits.Push({ from: now - stepMs, to: now })
}

; "Dew (@TheSheepBEE)", or the username alone when it is the display name.
PlayerLabel(seen) {
    if (seen.displayName = "" || seen.displayName = seen.name)
        return seen.name
    return seen.displayName " (@" seen.name ")"
}

; "18:41-18:47, 19:02".
VisitTimes(tally, seen) {
    text := ""
    for visit in seen.visits {
        from := ClockAt(tally, visit.from)
        to := ClockAt(tally, visit.to)
        text .= (A_Index > 1 ? ", " : "") (from = to ? from : from "-" to)
    }
    return text
}

ClockAt(tally, tick) {
    return FormatTime(ClockOf(tally, tick), "HH:mm")
}

; The local time (YYYYMMDDHH24MISS) at a tick of the run.
ClockOf(tally, tick) {
    return DateAdd(tally.startedClock, (tick - tally.startedTick) // 1000, "Seconds")
}

; One line a player, read back by LoadNearbyFromLog: name, display name, user
; id, ms near and each visit as "from-to" local times, separated by ";".
LogNearbyPlayers(tally) {
    for , seen in tally.nearby
        LogDigEvent(NEARBY_LOG_EVENT, "", [seen.name, seen.displayName, seen.userId, seen.ms, VisitClocks(tally, seen)])
}

VisitClocks(tally, seen) {
    text := ""
    for visit in seen.visits
        text .= (A_Index > 1 ? ";" : "") ClockOf(tally, visit.from) "-" ClockOf(tally, visit.to)
    return text
}

; The latest run logs that say who came near, newest first: [{ label, tally }].
PastRuns() {
    runs := []
    paths := ""
    Loop Files DIG_LOG_DIR "\run-*.csv"
        paths .= A_LoopFileFullPath "`n"
    for path in StrSplit(Sort(RTrim(paths, "`n"), "R"), "`n") {
        tally := LoadNearbyFromLog(path)
        if (tally.nearby.Count)
            runs.Push({ label: Format(tally.nearby.Count = 1 ? "{} · 1 player" : "{} · {} players", FormatTime(tally.startedClock, "d MMM HH:mm"), tally.nearby.Count), tally: tally })
        if (runs.Length >= PAST_RUNS_SHOWN)
            break
    }
    return runs
}

LoadNearbyFromLog(path) {
    tally := { nearby: Map(), startedTick: 0, startedClock: RegExReplace(path, ".*run-(\d{8})-(\d{6})\.csv$", "$1$2") }
    tail := ReadLogTail(path)
    marker := "," NEARBY_LOG_EVENT ","
    for line in StrSplit(tail, "`n", "`r") {
        ; Splitting every line doubled the time to read the logs.
        if (!InStr(line, marker))
            continue
        fields := StrSplit(line, ",")
        if (fields.Length >= 7 && fields[2] = NEARBY_LOG_EVENT)
            AddLoggedPlayer(tally, fields)
    }
    if (!tally.nearby.Count && RegExMatch(tail, SUMMARY_NEARBY_PATTERN, &found))
        AddSummaryPlayers(tally, found[1])
    return tally
}

ReadLogTail(path) {
    logFile := FileOpen(path, "r", "UTF-8")
    if (logFile.Length > LOG_TAIL_CHARS)
        logFile.Pos := logFile.Length - LOG_TAIL_CHARS
    text := logFile.Read()
    logFile.Close()
    return text
}

AddLoggedPlayer(tally, fields) {
    seen := { name: fields[3], displayName: fields[4], userId: IsInteger(fields[5]) ? Integer(fields[5]) : "", ms: Integer(fields[6]), visits: [] }
    for span in StrSplit(fields[7], ";") {
        ends := StrSplit(span, "-")
        if (ends.Length = 2)
            seen.visits.Push({ from: DateDiff(ends[1], tally.startedClock, "Seconds") * 1000, to: DateDiff(ends[2], tally.startedClock, "Seconds") * 1000 })
    }
    tally.nearby[seen.name] := seen
}

; "Ihatebillsngl 6 min · finnggs12 8 s · +6 more": the players the summary
; named, with their time near.
AddSummaryPlayers(tally, text) {
    for part in StrSplit(text, " · ") {
        if (RegExMatch(Trim(part), "^([A-Za-z0-9_]+) (.+)$", &player))
            tally.nearby[player[1]] := { name: player[1], displayName: "", userId: "", ms: DurationTextMs(player[2]), visits: [] }
    }
}

; "8 s", "6 min" or "1 h 05 min" in milliseconds.
DurationTextMs(text) {
    if (RegExMatch(text, "^(\d+) s$", &part))
        return part[1] * 1000
    if (RegExMatch(text, "^(\d+) h (\d+) min$", &part))
        return (part[1] * 60 + part[2]) * 60000
    return RegExMatch(text, "^(\d+) min$", &part) ? part[1] * 60000 : 0
}

; Display names and user ids of players that have none, by username, from
; Roblox's users service. Best effort, as the pictures are.
LookUpMissingIds(players) {
    missing := []
    for seen in players {
        if (seen.userId = "")
            missing.Push(seen.name)
    }
    if (!missing.Length)
        return
    try {
        request := CreateHttpRequest()
        request.Open("POST", USERNAMES_LOOKUP_URL, false)
        request.SetRequestHeader("User-Agent", HTTP_USER_AGENT)
        request.SetRequestHeader("Content-Type", "application/json")
        request.Send(JSON.stringify(Map("usernames", missing), 0, ""))
        NoteLookedUpIds(players, JSON.parse(request.ResponseText)["data"])
    } catch {
        ; Best effort: the list shows usernames without pictures.
    }
}

NoteLookedUpIds(players, found) {
    for entry in found {
        for seen in players {
            if (seen.name = entry["requestedUsername"]) {
                seen.userId := entry["id"]
                seen.displayName := entry["displayName"]
            }
        }
    }
}

; The other players near at the same time as seen.
CameWith(tally, seen) {
    labels := []
    for , other in tally.nearby {
        if (other != seen && VisitsOverlap(seen.visits, other.visits))
            labels.Push(PlayerLabel(other))
    }
    return JoinNames(labels)
}

VisitsOverlap(visits, others) {
    for visit in visits {
        for other in others {
            if (visit.from <= other.to && other.from <= visit.to)
                return true
        }
    }
    return false
}

ShowNearbyPlayers(tally) {
    dialog := DigGui("+AlwaysOnTop -MinimizeBox +Owner" g_DigWindow.gui.Hwnd, "Players nearby")
    dialog.SetFont("s9", "Segoe UI")
    list := dialog.AddListView("w" NEARBY_LIST_WIDTH " r" NEARBY_LIST_ROWS " -Multi NoSortHdr", NEARBY_COLUMNS)
    players := PlayersByTimeNear(tally.nearby)
    LookUpMissingIds(players)
    avatars := AvatarIcons(players)
    list.SetImageList(avatars.images, 1)
    for seen in players
        list.Add("Icon" avatars.icons.Get(seen.userId, NEARBY_NO_ICON), PlayerLabel(seen), FormatTimeNear(seen.ms), VisitTimes(tally, seen), CameWith(tally, seen))
    Loop NEARBY_COLUMNS.Length
        list.ModifyCol(A_Index, "AutoHdr")
    list.OnEvent("DoubleClick", (control, row) => OpenPlayerProfile(players, row, dialog))
    list.OnEvent("ContextMenu", (control, row, *) => ShowPlayerMenu(players, row, dialog))
    closeButton := dialog.AddButton("w" SUMMARY_BUTTON_WIDTH " Default", "Close")
    closeButton.OnEvent("Click", (*) => dialog.Destroy())
    dialog.OnEvent("Escape", (*) => dialog.Destroy())
    dialog.Show()
}

ShowPlayerMenu(players, row, dialog) {
    if (row < 1 || row > players.Length)
        return
    seen := players[row]
    playerMenu := Menu()
    playerMenu.Add(PLAYER_MENU_PROFILE, (*) => OpenPlayerProfile(players, row, dialog))
    if (!IsInteger(seen.userId))
        playerMenu.Disable(PLAYER_MENU_PROFILE)
    playerMenu.Add(PLAYER_MENU_COPY, (*) => CopyWithNote(seen.name))
    playerMenu.Add(PLAYER_MENU_WATCH, (*) => ToggleWatchedPlayer(seen.name))
    if (HasName(g_WatchedPlayers, seen.name))
        playerMenu.Check(PLAYER_MENU_WATCH)
    playerMenu.Show()
}

; Rows keep the order of players, as the list cannot be sorted. A player whose
; id was not found has no profile to open.
OpenPlayerProfile(players, row, dialog) {
    if (row < 1 || row > players.Length)
        return
    userId := players[row].userId
    if (!IsInteger(userId))
        return
    Run(Format(ROBLOX_PROFILE_URL, userId))
    LowerUntilActive(OwnerChain(dialog.Hwnd))
}

; The window and the windows that own it, up to the macro's main window.
OwnerChain(hwnd) {
    chain := []
    while (hwnd) {
        chain.Push(hwnd)
        hwnd := DllCall("GetWindow", "Ptr", hwnd, "UInt", GW_OWNER, "Ptr")
    }
    return chain
}

; Always on top would keep these windows over the browser. It comes back once
; the player returns to one of the macro's windows.
LowerUntilActive(windows) {
    for hwnd in windows
        WinSetAlwaysOnTop(false, "ahk_id " hwnd)
    check := () => RaiseWhenActive(windows, check)
    SetTimer(check, BROWSER_RETURN_CHECK_MS)
}

RaiseWhenActive(windows, check) {
    if (!WinActive("ahk_pid " ProcessExist()))
        return
    SetTimer(check, 0)
    for hwnd in windows {
        if (WinExist("ahk_id " hwnd))
            WinSetAlwaysOnTop(true, "ahk_id " hwnd)
    }
}

; { images, icons }: an image list of the headshots that could be fetched, and
; each one's place in it by user id.
AvatarIcons(players) {
    images := IL_Create(players.Length, 1, true)
    icons := Map()
    for userId, path in DownloadAvatars(players) {
        icon := (path != "") ? IL_Add(images, path, 0xFFFFFF, true) : 0
        if (icon)
            icons[userId] := icon
    }
    return { images: images, icons: icons }
}

; userId: file of each headshot, or "" for one that could not be fetched.
DownloadAvatars(players) {
    files := Map()
    ids := ""
    for seen in players {
        if (seen.userId != "" && A_Index <= AVATAR_BATCH)
            ids .= (ids = "" ? "" : ",") seen.userId
    }
    if (ids = "")
        return files
    try {
        DirCreate(AVATAR_DIR)
        request := SendHttpRequest("GET", AVATAR_HEADSHOT_URL ids)
        for entry in JSON.parse(request.ResponseText)["data"]
            files[entry["targetId"]] := SaveAvatar(entry)
    } catch {
        ; Best effort: the list shows without pictures.
    }
    return files
}

SaveAvatar(entry) {
    if (entry["state"] != "Completed")
        return ""
    path := AVATAR_DIR "\" entry["targetId"] ".png"
    try {
        Download(entry["imageUrl"], path)
    } catch {
        return ""
    }
    return path
}
