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

; The copy of the macro that the background session account starts at sign in
; (DigMacro.ahk /agent). It has no window: the player's own copy writes
; commands to the shared folder (DigBackgroundRemote.ahk) and shows the status
; this copy writes back.

global AGENT_COMMAND_PATH := BACKGROUND_SHARED_DIR "\command.txt"
global AGENT_STATUS_PATH := BACKGROUND_SHARED_DIR "\status.json"
global AGENT_TICK_MS := 500
; An unchanged status is still written this often, so the player's copy can
; tell the session is alive by the file's time.
global AGENT_BEAT_MS := 5000
global AGENT_START_COMMAND := "start"
global AGENT_STOP_COMMAND := "stop"
global AGENT_RELOAD_COMMAND := "reload"
global AGENT_SIGN_OUT_COMMAND := "signout"
global AGENT_MARK_COMMAND := "mark"
global AGENT_CLEAR_COMMAND := "clear"
global AGENT_OVERLAY_COMMAND := "overlay"
; EWX_LOGOFF (0) with EWX_FORCE (4): programs that ask to save are not waited for.
global EWX_FORCED_SIGN_OUT := 4
global AGENT_MARK_AREA_TEXT := "Mark the dig zone: drag over the ground in the background session. Esc skips it."

; The overlay's lines of text are drawn over the game, since there is no window
; here to show them, and its extra layers are left out to keep it light.
StartBackgroundAgent() {
    global g_OverlayExtraLayers, g_OverlayTextSink

    A_IconHidden := true
    OnError(ReportAgentError)
    OnExit(ForgetAgentStatus)
    g_OverlayExtraLayers := []
    g_OverlayTextSink := ""
    OpenRobloxForSignIn()
    SetTimer(RunAgentTick, AGENT_TICK_MS)
}

; The session keeps its own area, marked here, between sign ins (the player's
; own is not copied here); without one it is asked for once the character is in
; the game.
AskForAreaOnce() {
    static asked := false

    if (asked || g_Area || g_DigInPlace || DigRun || !IsSameRobloxAttached() || !GetCharacter())
        return
    asked := true
    SelectMacroArea()
    if (g_Selection)
        ShowDigStatus(AGENT_MARK_AREA_TEXT)
}

; Digging starts on its own the first time everything is ready, once the area
; was marked or skipped; after a Stop it waits for Start.
StartAgentDigOnce() {
    static started := false

    if (started || !g_BackgroundAutoStart || DigRun || g_Selection || !IsReadyToDigAlone())
        return
    started := true
    StartAgentDig()
}

IsReadyToDigAlone() {
    return HasDigSettled() && IsSameRobloxAttached() && !MissingOffsets().Length && GetCharacter()
}

; Commands written before this copy started are not run.
RunAgentTick() {
    static seen := ReadSharedText(AGENT_COMMAND_PATH, "")

    command := ReadSharedText(AGENT_COMMAND_PATH, seen)
    if (command != seen) {
        seen := command
        RunAgentCommand(command)
    }
    PutRobloxInFullScreen()
    AskForAreaOnce()
    StartAgentDigOnce()
    ReportAgentStatus()
}

; A command line is "<id> <name>"; the id makes the same command sent twice a
; new line.
RunAgentCommand(command) {
    parts := StrSplit(command, " ")
    if (parts.Length != 2)
        return
    switch parts[2] {
        case AGENT_START_COMMAND:
            StartAgentDig()
        case AGENT_STOP_COMMAND:
            if (DigRun)
                StopDigMacro()
        case AGENT_RELOAD_COMMAND:
            Reload()
        case AGENT_SIGN_OUT_COMMAND:
            SignOutAgentSession()
        case AGENT_MARK_COMMAND:
            SelectMacroArea()
        case AGENT_CLEAR_COMMAND:
            ClearMacroArea()
        case AGENT_OVERLAY_COMMAND:
            ToggleMacroOverlay()
    }
}

; Closes Roblox and everything else in this session; the macro's exit releases
; any key it holds.
SignOutAgentSession() {
    if (DigRun)
        StopDigMacro()
    LogBackground("Signing out of the background session.")
    DllCall("ExitWindowsEx", "UInt", EWX_FORCED_SIGN_OUT, "UInt", 0)
}

; The player's copy put its settings in this copy's data folder just before
; sending start; the area is the one marked here. The overlay, left on by
; marking the area, goes off to save resources; Overlay turns it back on.
StartAgentDig() {
    if (DigRun)
        return
    StopOverlay()
    LoadDigSettings()
    if (FocusRoblox())
        StartDigMacro()
}

ReportAgentStatus() {
    static written := "", writtenAt := 0

    report := JSON.stringify({
        running: DigRun != "" ? 1 : 0, text: DigStatusText(), problem: g_DigStatus.problem ? 1 : 0,
        stats: DigRun ? FormatDigStats(DigRun) : "", version: DIG_VERSION, area: FormatAreaLabel(g_Area), overlay: g_Overlay ? 1 : 0
    })
    if (report = written && A_TickCount - writtenAt < AGENT_BEAT_MS)
        return
    if (WriteSharedText(AGENT_STATUS_PATH, report)) {
        written := report
        writtenAt := A_TickCount
    }
}

; Without a status the player's window shows the session signed out at once,
; not after BACKGROUND_SILENT_SECONDS.
ForgetAgentStatus(*) {
    if (FileExist(AGENT_STATUS_PATH))
        FileDelete(AGENT_STATUS_PATH)
}

; Nobody sees an error dialog in this session, so the error goes to the
; player's window and the log instead.
ReportAgentError(err, *) {
    LogBackground(Format("Error in the background session: {} ({}:{})", err.Message, err.File, err.Line))
    ShowDigProblem("Error: " err.Message)
    return 1
}

; Both accounts write these files while the other may be reading, so a read can
; meet a half-written file or a moment it is locked.
ReadSharedText(path, otherwise) {
    try {
        return FileRead(path, "UTF-8")
    } catch {
        return otherwise
    }
}

; False when the other account holds the file; the caller writes again later.
WriteSharedText(path, text) {
    try {
        file := FileOpen(path, "w", "UTF-8")
        file.Write(text)
        file.Close()
    } catch {
        return false
    }
    return true
}
