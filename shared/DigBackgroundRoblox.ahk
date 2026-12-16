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

; Roblox in the background session (DigBackgroundAgent.ahk): installed and
; opened at sign in, put in full screen, and watched through its own log for
; when the player has joined DIG.

global ROBLOX_VERSION_URL := "https://clientsettingscdn.roblox.com/v2/client-version/WindowsPlayer"
global ROBLOX_INSTALLER_URL := "https://setup.rbxcdn.com/{}-RobloxPlayerInstaller.exe"
; Every DIG place (the main one, the Moon) belongs to this universe, which
; Roblox writes in its log when it joins a game.
global DIG_UNIVERSE_ID := "7218065222"
global ROBLOX_JOIN_MARKER := "universeid:"
global ROBLOX_LEAVE_MARKER := "Client:Disconnect"
; "Joining game '<server id>' place <place id>", logged just before the join.
global ROBLOX_SERVER_PATTERN := "Joining game '([0-9a-fA-F-]+)'"
; Roblox logs the join before DIG has loaded the character, which some offsets
; and digging need. A guess, not measured: a slower PC may take longer, and the
; offsets check then runs again on its own.
global AGENT_JOIN_SETTLE_MS := 15000
; The first window may still be loading and miss F11, so it is pressed again,
; a few times at most, until the window fills the screen.
global ROBLOX_FULL_SCREEN_TRIES := 3
global ROBLOX_FULL_SCREEN_RETRY_MS := 3000
global WS_CAPTION := 0xC00000
global AGENT_SIGN_IN_TEXT := "Sign in to Roblox in the background session and join DIG."
global AGENT_PRIVATE_SERVER_TEXT := "Opening your private server in the background session. Sign in to Roblox there if it asks."
; Private server links as Roblox shares them (share?code=...&type=Server) and in
; the older form on a game page (privateServerLinkCode=...).
global PRIVATE_SERVER_SHARE_PATTERN := "i)^https://(?:www\.)?roblox\.com/share\?(?=(?:.*&)?type=Server(?:&|$))(?:.*&)?code=([A-Za-z0-9]+)"
global PRIVATE_SERVER_GAME_PATTERN := "i)^https://(?:www\.)?roblox\.com/games/(\d+)\b.*[?&]privateServerLinkCode=(\d+)"

OpenRobloxForSignIn() {
    if (GetRobloxPID())
        return
    if (FindRobloxPlayer() = "" && !InstallRoblox())
        return
    uri := PrivateServerLaunchUri(g_PrivateServerLink)
    ShowDigStatus(uri = "" ? AGENT_SIGN_IN_TEXT : AGENT_PRIVATE_SERVER_TEXT)
    ; The installer opens Roblox itself when it finishes.
    if (GetRobloxPID())
        return
    Run(uri = "" ? '"' FindRobloxPlayer() '"' : uri)
}

; Roblox opens a private server through its roblox: protocol, which it registers
; for the account when it installs. "" for any other text.
PrivateServerLaunchUri(link) {
    if (RegExMatch(link, PRIVATE_SERVER_SHARE_PATTERN, &share))
        return "roblox://navigation/share_links?code=" share[1] "&type=Server"
    if (RegExMatch(link, PRIVATE_SERVER_GAME_PATTERN, &game))
        return "roblox://placeId=" game[1] "&linkCode=" game[2]
    return ""
}

; Roblox installs for each Windows account, under its local app data. The
; newest version folder, or "" when it is not installed.
FindRobloxPlayer() {
    newest := "", newestTime := 0
    Loop Files EnvGet("LOCALAPPDATA") "\Roblox\Versions\*", "D" {
        player := A_LoopFileFullPath "\" ROBLOX_INSTANCE
        if (FileExist(player) && A_LoopFileTimeModified > newestTime) {
            newest := player
            newestTime := A_LoopFileTimeModified
        }
    }
    return newest
}

InstallRoblox() {
    ShowDigStatus("Installing Roblox in the background session...")
    LogBackground("Installing Roblox in the background session.")
    installer := A_Temp "\RobloxPlayerInstaller.exe"
    try {
        DownloadToFile(FindRobloxInstallerUrl(), installer)
        RunWait(installer)
    } catch as err {
        LogBackground("Could not install Roblox: " err.Message)
        ShowDigProblem("Could not install Roblox: " err.Message)
        return false
    }
    FileDelete(installer)
    return true
}

; roblox.com's download link picks the installer by browser and sent this
; client the Mac one, so the Windows build is asked for by name.
FindRobloxInstallerUrl() {
    request := SendHttpRequest("GET", ROBLOX_VERSION_URL)
    if (request.Status != 200)
        throw Error(Format("the Roblox version could not be read (HTTP {}).", request.Status))
    version := JSON.parse(request.ResponseText, false, false).clientVersionUpload
    return Format(ROBLOX_INSTALLER_URL, version)
}

; The Remote Desktop window is the only place the player sees this session, so
; Roblox fills it. Not while digging or marking the area, which F11 would upset.
PutRobloxInFullScreen() {
    static window := 0, tries := 0, triedAt := 0

    hwnd := WinExist("ahk_exe " ROBLOX_INSTANCE)
    if (!hwnd || DigRun || g_Selection)
        return
    if (hwnd != window) {
        window := hwnd
        tries := 0
    }
    if (tries >= ROBLOX_FULL_SCREEN_TRIES || A_TickCount - triedAt < ROBLOX_FULL_SCREEN_RETRY_MS)
        return
    if (IsFullScreen(hwnd)) {
        tries := ROBLOX_FULL_SCREEN_TRIES
        return
    }
    tries += 1
    triedAt := A_TickCount
    WinActivate(hwnd)
    Send("{F11}")
}

IsFullScreen(hwnd) {
    WinGetPos(, , &width, &height, hwnd)
    return !(WinGetStyle(hwnd) & WS_CAPTION) && width >= A_ScreenWidth && height >= A_ScreenHeight
}

; When this copy saw Roblox log the join to DIG (A_TickCount), or 0 outside
; DIG.
DigJoinedAt() {
    return ReadDigJoin().joinedAt
}

; The id of the DIG server Roblox is in, or "" outside DIG.
DigServerId() {
    return ReadDigJoin().serverId
}

; { joinedAt, serverId } from Roblox's log, read from where the last call
; stopped, since the log grows to megabytes. A new log (Roblox opened again)
; starts outside DIG.
ReadDigJoin() {
    static path := "", position := 0, join := { joinedAt: 0, serverId: "", joining: "" }

    newest := NewestRobloxLog()
    if (newest != path) {
        path := newest
        position := 0
        join := { joinedAt: 0, serverId: "", joining: "" }
    }
    if (path = "")
        return join
    ; Roblox may hold the log a moment; it is read again next time.
    added := ReadAddedLines(path, position)
    if (!added)
        return join
    position := added.position
    Loop Parse added.text, "`n"
        NoteJoinLine(join, A_LoopField)
    return join
}

NoteJoinLine(join, line) {
    if (RegExMatch(line, ROBLOX_SERVER_PATTERN, &server)) {
        join.joining := server[1]
        return
    }
    if (InStr(line, ROBLOX_JOIN_MARKER)) {
        inDig := InStr(line, ROBLOX_JOIN_MARKER DIG_UNIVERSE_ID ",")
        join.joinedAt := inDig ? A_TickCount : 0
        join.serverId := inDig ? join.joining : ""
    } else if (InStr(line, ROBLOX_LEAVE_MARKER)) {
        join.joinedAt := 0
        join.serverId := ""
    }
}

HasDigSettled() {
    joinedAt := DigJoinedAt()
    return joinedAt && A_TickCount - joinedAt >= AGENT_JOIN_SETTLE_MS
}

; Roblox's crash handler writes logs beside the player's; only the player's
; tell which game it joined.
NewestRobloxLog() {
    newest := "", newestTime := 0
    Loop Files EnvGet("LOCALAPPDATA") "\Roblox\logs\*_Player_*.log" {
        if (!InStr(A_LoopFileName, "CrashHandler") && A_LoopFileTimeModified > newestTime) {
            newest := A_LoopFileFullPath
            newestTime := A_LoopFileTimeModified
        }
    }
    return newest
}
