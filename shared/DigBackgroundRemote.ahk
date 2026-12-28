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

; With this option on, Start, Stop and F1 in the player's window run the copy
; in the background session (DigBackgroundAgent.ahk) instead of this one, and
; the window shows that copy's status.

global BACKGROUND_APP_DIR := BACKGROUND_SHARED_DIR "\app"
global BACKGROUND_PROGRAM_FOLDERS := ["shared", "library", "data", "settings"]
global BACKGROUND_PROGRAM_FILES := ["DigMacro.ahk", "LICENSE", "NOTICE"]
; BackgroundSetup.ps1 makes this file, with DigMacro.ahk, the session's shell.
global BACKGROUND_AHK_NAME := "AutoHotkey.exe"
global BACKGROUND_RDP_NAME := "background.rdp"
global REMOTE_DESKTOP_WINDOW := "127.0.0.2 ahk_class TscShellContainerClass"
; The session counts as signed out when its status is older than this; it
; writes one at least every AGENT_BEAT_MS.
global BACKGROUND_SILENT_SECONDS := 15
; Signing out closes Roblox and the rest of the session, which can take a while
; on a slow PC.
global BACKGROUND_SIGN_OUT_WAIT_MS := 60000
global BACKGROUND_SIGN_OUT_POLL_MS := 1000
; The copy there checks for commands every AGENT_TICK_MS; one still signed in
; after this did not take the command and is signed out as administrator.
global BACKGROUND_SIGN_OUT_ANSWER_MS := 15000
; WTS_SESSION_INFOW: a DWORD, a pointer and an enum, padded to pointer size.
global WTS_SESSION_INFO_SIZE := A_PtrSize = 8 ? 24 : 12
global WTS_USER_NAME := 5

global g_BackgroundControl := false
; The sign out of the background session being waited for, or "".
global g_BackgroundSignOut := ""

AddBackgroundControl(dialog) {
    box := dialog.AddCheckbox("xs y+8 w" DIG_SETTINGS_TEXT_WIDTH (g_BackgroundControl ? " Checked" : "") (IsRemoteSession() ? " Disabled" : ""), BACKGROUND_CONTROL_TEXT)
    box.OnEvent("Click", (control, *) => SetBackgroundControl(control))
}

SetBackgroundControl(box) {
    global g_BackgroundControl

    if (DigRun || ChiselRun) {
        box.Value := g_BackgroundControl ? 1 : 0
        ShowDigProblem("Stop digging here first.")
        return
    }
    g_BackgroundControl := box.Value = 1
    SaveDigSettings()
    StopOverlay()
    g_DigWindow.controls.modeDig.Value := 1
    ShowWindowMode(DIG_MODE_DIG)
}

ToggleBackgroundSession() {
    session := ReadBackgroundSession()
    if (session.running) {
        SendAgentCommand(AGENT_STOP_COMMAND)
        return
    }
    if (!CopyToSession())
        return
    if (!session.alive)
        OpenBackgroundSession()
    else if (session.version != DIG_VERSION)
        ReloadBackgroundSession()
    else
        SendAgentCommand(AGENT_START_COMMAND)
}

; The copy there runs the program as it was copied, so a new version needs it
; started again.
ReloadBackgroundSession() {
    SendAgentCommand(AGENT_RELOAD_COMMAND)
    ShowDigStatus("The background session is loading this version. Press Start again.")
}

; Remote Desktop opens full screen on the session account; Windows asks for its
; password, and signing in starts the copy there, which opens Roblox.
OpenBackgroundSession() {
    path := DIG_DATA_DIR "\" BACKGROUND_RDP_NAME
    file := FileOpen(path, "w", "UTF-16")
    file.Write(Format("full address:s:127.0.0.2`r`nusername:s:.\{}`r`nscreen mode id:i:2`r`n", BACKGROUND_ACCOUNT))
    file.Close()
    Run(Format('"{}\mstsc.exe" "{}"', SYSTEM_DIR_64, path))
    LogBackground("Opened Remote Desktop to the background session.")
    ShowDigStatus(Format("Sign in as {} in Remote Desktop.", BACKGROUND_ACCOUNT))
}

; Signs the session account out, then opens Remote Desktop again on a fresh copy.
RestartBackgroundSession() {
    if (AskToSignOut("Sign out the background session and open it again? Roblox there closes.") && CopyToSession())
        SignOutBackgroundSession(OpenBackgroundSession)
}

; Stops digging there and signs the session account out, which ends the copy of
; the macro, Roblox and Remote Desktop.
EndBackgroundSession() {
    if (AskToSignOut("Stop digging in the background and sign the background session out? Roblox there closes."))
        SignOutBackgroundSession(() => ShowDigStatus("The background session is signed out."))
}

AskToSignOut(question) {
    return !g_BackgroundSignOut && MsgBox(question, "DIG Macro", "YesNo Icon? Default2 " DIG_MSGBOX_OPTIONS) = "Yes"
}

; The copy there is asked first; one that does not answer, as one too old to
; know the command, is signed out as administrator. whenDone runs once the
; session is gone.
SignOutBackgroundSession(whenDone) {
    global g_BackgroundSignOut

    sessionId := FindBackgroundSessionId()
    if (sessionId = "") {
        whenDone()
        return
    }
    forced := !ReadBackgroundSession().alive
    if (!forced)
        SendAgentCommand(AGENT_SIGN_OUT_COMMAND)
    else if (!ForceBackgroundSignOut(sessionId))
        return
    ShowDigStatus("Signing out the background session...")
    g_BackgroundSignOut := { sessionId: sessionId, startedAt: A_TickCount, forced: forced, whenDone: whenDone }
    WaitForBackgroundSignOut()
}

; Signing out another account's session needs administrator rights.
ForceBackgroundSignOut(sessionId) {
    LogBackground(Format("The background session (Windows session {}) does not answer; signing it out as administrator.", sessionId))
    try {
        RunWait(Format('*RunAs "{}\logoff.exe" {}', SYSTEM_DIR_64, sessionId), , "Hide")
    } catch as err {
        LogBackground("Could not sign out the background session: " err.Message)
        ShowDigProblem("Windows did not allow signing out the background session.")
        return false
    }
    return true
}

WaitForBackgroundSignOut() {
    global g_BackgroundSignOut

    signOut := g_BackgroundSignOut
    waited := A_TickCount - signOut.startedAt
    if (FindBackgroundSessionId() = "") {
        g_BackgroundSignOut := ""
        LogBackground("The background session is signed out.")
        signOut.whenDone.Call()
        return
    }
    if (waited > BACKGROUND_SIGN_OUT_WAIT_MS) {
        g_BackgroundSignOut := ""
        LogBackground("The background session did not sign out in time.")
        ShowDigProblem("The background session did not sign out. Try again.")
        return
    }
    if (!signOut.forced && waited > BACKGROUND_SIGN_OUT_ANSWER_MS) {
        signOut.forced := true
        if (!ForceBackgroundSignOut(signOut.sessionId)) {
            g_BackgroundSignOut := ""
            return
        }
    }
    SetTimer(WaitForBackgroundSignOut, -BACKGROUND_SIGN_OUT_POLL_MS)
}

; The Windows session the session account is signed in to, or "" when it is
; signed out.
FindBackgroundSessionId() {
    if (!DllCall("wtsapi32\WTSEnumerateSessionsW", "Ptr", 0, "UInt", 0, "UInt", 1, "Ptr*", &sessions := 0, "UInt*", &count := 0))
        return ""
    found := ""
    Loop count {
        sessionId := NumGet(sessions, (A_Index - 1) * WTS_SESSION_INFO_SIZE, "UInt")
        if (SessionUserName(sessionId) = BACKGROUND_ACCOUNT) {
            found := sessionId
            break
        }
    }
    DllCall("wtsapi32\WTSFreeMemory", "Ptr", sessions)
    return found
}

SessionUserName(sessionId) {
    if (!DllCall("wtsapi32\WTSQuerySessionInformationW", "Ptr", 0, "UInt", sessionId, "Int", WTS_USER_NAME, "Ptr*", &buffer := 0, "UInt*", &bytes := 0))
        return ""
    name := StrGet(buffer, "UTF-16")
    DllCall("wtsapi32\WTSFreeMemory", "Ptr", buffer)
    return name
}

; False, after saying why, when the copy there could not be brought up to date.
CopyToSession() {
    if (!DirExist(BACKGROUND_SHARED_DIR)) {
        ShowDigProblem("Set up the background session first: Settings, Background.")
        return false
    }
    try {
        CopySettingsToSession()
        CopyProgramToSession()
    } catch as err {
        ShowDigProblem("Could not prepare the background session: " err.Message)
        return false
    }
    return true
}

; The area stays behind: the session keeps the one marked there.
CopySettingsToSession() {
    target := BACKGROUND_SHARED_DIR "\data\settings"
    DirCreate(target)
    Loop Files DIG_DATA_DIR "\settings\*.*" {
        if (A_LoopFileFullPath != AREA_PATH)
            FileCopy(A_LoopFileFullPath, target "\" A_LoopFileName, 1)
    }
}

; AutoHotkey is copied too, since it may be installed for this account only.
; Once there it stays: the session's copy holds it open while it runs.
CopyProgramToSession() {
    DirCreate(BACKGROUND_APP_DIR)
    for folder in BACKGROUND_PROGRAM_FOLDERS
        DirCopy(DIG_ROOT_DIR "\" folder, BACKGROUND_APP_DIR "\" folder, 1)
    for name in BACKGROUND_PROGRAM_FILES
        FileCopy(DIG_ROOT_DIR "\" name, BACKGROUND_APP_DIR "\" name, 1)
    if (!FileExist(BACKGROUND_APP_DIR "\" BACKGROUND_AHK_NAME))
        FileCopy(A_AhkPath, BACKGROUND_APP_DIR "\" BACKGROUND_AHK_NAME)
}

SendAgentCommand(name) {
    if (!WriteSharedText(AGENT_COMMAND_PATH, A_NowUTC A_MSec " " name))
        ShowDigProblem("Could not reach the background session. Try again.")
}

; What the session's copy last wrote. A half-written file keeps the last one,
; and a field an older copy does not write keeps its default.
ReadBackgroundSession() {
    static report := NewAgentReport()

    if (!FileExist(AGENT_STATUS_PATH))
        return { alive: false, running: false, text: "", problem: false, stats: "", version: "", area: "", overlay: false }
    alive := DateDiff(A_Now, FileGetTime(AGENT_STATUS_PATH, "M"), "Seconds") < BACKGROUND_SILENT_SECONDS
    text := RTrim(ReadSharedText(AGENT_STATUS_PATH, ""), " `r`n")
    ; The JSON reader accepts a cut-off object, so only a closed one is taken.
    if (SubStr(text, -1) = "}")
        try report := ReadAgentReport(text)
    return { alive: alive, running: alive && report.running = 1, text: report.text, problem: report.problem = 1, stats: report.stats
        , version: report.version, area: report.area, overlay: alive && report.overlay = 1 }
}

NewAgentReport() {
    return { running: 0, text: "", problem: 0, stats: "", version: "", area: "", overlay: 0 }
}

ReadAgentReport(text) {
    report := NewAgentReport()
    for name, value in JSON.parse(text, false, false).OwnProps()
        report.%name% := value
    return report
}

ShowBackgroundSession(controls) {
    session := ReadBackgroundSession()
    MinimizeRemoteDesktopWhenDone(session)
    SetShownText(controls.start, session.running ? "Stop" : "Start")
    SetShownVisible(controls.start, true)
    SetShownText(controls.state, "Background: " DescribeBackgroundSession(session))
    SetShownColor(controls.state, session.running ? ThemeColor("running") : ThemeColor("text"))
    status := session.alive && !g_BackgroundSignOut ? session : g_DigStatus
    SetShownText(controls.status, status.text)
    SetShownColor(controls.status, status.problem ? ThemeColor("problem") : ThemeColor("text"))
    SetShownText(controls.dig.stats, session.stats)
    SetShownText(controls.dig.area, session.area)
    controls.dig.overlay.Value := session.overlay ? 1 : 0
    ShowSessionButtons(controls)
    controls.modeChisel.Enabled := false
    controls.start.Enabled := !g_Updating && !g_BackgroundSignOut
    ShowUpdateButton(controls.update, !session.running && !g_Updating && IsUpdateReady())
}

; Once the area is marked there or digging starts, the player is done in the
; session, so Remote Desktop is minimized; only while it keeps drawing
; minimized, since otherwise digging would stop.
MinimizeRemoteDesktopWhenDone(session) {
    static areaWas := "", runningWas := false

    marked := areaWas = FormatAreaLabel("") && session.area != areaWas
    started := !runningWas && session.running
    areaWas := session.area
    runningWas := session.running
    if (!session.alive || !(marked || started) || !IsDrawingKeptMinimized())
        return
    remoteDesktop := WinExist(REMOTE_DESKTOP_WINDOW)
    if (remoteDesktop)
        WinMinimize(remoteDesktop)
}

; The session buttons take the place of Passive, which only the player's own
; session has; ShowWindowMode shows Passive again when the option goes off.
ShowSessionButtons(controls) {
    for button in [controls.restartSession, controls.endSession] {
        SetControlVisible(button, true)
        button.Enabled := !g_BackgroundSignOut
    }
    SetControlVisible(controls.dig.passive, false)
}

HideSessionButtons(controls) {
    SetControlVisible(controls.restartSession, false)
    SetControlVisible(controls.endSession, false)
}

DescribeBackgroundSession(session) {
    if (session.running)
        return "Running"
    return session.alive ? "Stopped" : "Signed out"
}

; Unlike SetShownVisible, right for a control that starts hidden or that
; ShowWindowMode shows.
SetControlVisible(control, shown) {
    if (control.Visible != shown)
        control.Visible := shown
}
