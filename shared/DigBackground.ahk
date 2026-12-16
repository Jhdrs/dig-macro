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

; Background tab (experimental): Roblox reads input only from the window in
; front, so the macro digs while the PC is used by running, with Roblox, in a
; second Windows session over Remote Desktop to the same PC. Windows client
; editions allow one session at a time, and RDP Wrapper (third party) lifts
; that. The tab checks what that needs; Set up installs what is missing through
; BackgroundSetup.ps1, as administrator, only after two warnings.

global BACKGROUND_INTRO := "Experimental. Dig while you use the PC: a second Windows account runs Roblox and the macro without a window, over Remote Desktop, started and stopped from this window."
global BACKGROUND_WRAPPER_WARNING := "RDP Wrapper and RDPWrapOffsetFinder are third-party programs with no relation to DIG Macro or its creator, who do not make, check or support them. RDP Wrapper goes against the Windows licence and antivirus flags it."
global BACKGROUND_LINKS := 'Sources: <a href="https://github.com/stascorp/rdpwrap/releases">RDP Wrapper</a>, the <a href="https://github.com/sebaxakerhtc/rdpwrap.ini">updated rdpwrap.ini</a> and <a href="https://github.com/llccd/RDPWrapOffsetFinder">RDPWrapOffsetFinder</a>.'
global BACKGROUND_DISCLAIMER := "
(
Set up digging in the background (experimental)

This downloads and installs RDP Wrapper, by stascorp, and its list of Windows versions, by sebaxakerhtc. When that list does not know your Windows yet, it also downloads RDPWrapOffsetFinder, by llccd, which works out the missing values from Microsoft's debug symbols. All three are third-party programs with no relation of any kind to DIG Macro or its creator. DIG Macro did not make them, does not check, endorse or support them, and is not responsible for what they do or for any damage they cause.

RDP Wrapper changes how Windows runs Remote Desktop. That goes against the Windows licence, and antivirus programs report it as unwanted software.

Continue?
)"
global BACKGROUND_CHANGES := "
(
Last warning. As administrator, this:

- stops Windows Defender scanning C:\Program Files\RDP Wrapper
- installs RDP Wrapper there, which patches the Remote Desktop service
- if RDP Wrapper's list does not know this Windows, downloads RDPWrapOffsetFinder there to work out the values RDP Wrapper needs
- turns Remote Desktop on and lets remote sessions use the graphics card
- creates the Windows account {1}, with a password you choose
- shares C:\ProgramData\DigMacro with {1}
- has {1} sign in to DIG Macro and Roblox only: no desktop, no taskbar and none of the programs set to start at sign in (your account keeps them). Ctrl+Alt+End there opens Task Manager.

A Windows update can stop it working until it is repaired. To remove RDP Wrapper, run uninstall.bat in C:\Program Files\RDP Wrapper\package.

Windows asks for permission next. Install?
)"
global BACKGROUND_REPAIR_QUESTION := "
(
A Windows update changed Remote Desktop (version {}), and digging in the background no longer works.

Repairing downloads the latest list of Windows versions from the third-party author of RDP Wrapper, runs as administrator and restarts Remote Desktop, which ends any Remote Desktop session open now. If the list does not know this Windows yet, RDPWrapOffsetFinder, by llccd, works out the missing values. If Windows removed RDP Wrapper, it is installed again with its antivirus exclusion. None of these programs has any relation to DIG Macro or its creator.

Repair now?
)"
global BACKGROUND_CONTROL_TEXT := "Start and Stop run the background session"
global BACKGROUND_AUTO_START_TEXT := "Start digging there once DIG has loaded"
global PRIVATE_SERVER_TEXT := "Private server link to open DIG in (optional):"
global PRIVATE_SERVER_PROBLEM := "Not a Roblox private server link:"
global BACKGROUND_SETUP_RESULTS := Map(
    0, "Background digging is set up. Tick '" BACKGROUND_CONTROL_TEXT "' and press Start: Remote Desktop opens for you to sign in as {}.",
    2, "The RDP Wrapper download is not the original release, so nothing was installed.",
    3, "Neither RDP Wrapper's list nor RDPWrapOffsetFinder knows this Windows ({}) yet, so RDP Wrapper was not set up. Press Set up again in a few days; {2} has the details.",
    4, "No password was chosen, so the account {} was not created. Press Set up again to finish.",
    5, "Set up finished, but Remote Desktop does not accept connections yet. Restart the PC; if Settings still shows it, press Set up again."
)
global BACKGROUND_UNKNOWN_WINDOWS := 3
global BACKGROUND_ACCOUNT := "DigSession"
global RDP_DEFAULT_PORT := 3389
global MIB_TCPROW_SIZE := 20
global MIB_TCP_STATE_LISTEN := 2
global BACKGROUND_BUTTON_WIDTH := 150
global BACKGROUND_LOG_NAME := "background.log"
global RDP_WRAPPER_ZIP_URL := "https://github.com/stascorp/rdpwrap/releases/download/v1.6.2/RDPWrap-v1.6.2.zip"
global RDP_WRAPPER_LIST_URL := "https://raw.githubusercontent.com/sebaxakerhtc/rdpwrap.ini/master/rdpwrap.ini"
global BACKGROUND_SETUP_SCRIPT := A_ScriptDir "\shared\BackgroundSetup.ps1"
; 32-bit AutoHotkey sees the 32-bit Program Files and System32.
global RDP_WRAPPER_INI := (EnvGet("ProgramW6432") || A_ProgramFiles) "\RDP Wrapper\rdpwrap.ini"
global SYSTEM_DIR_64 := A_WinDir (A_PtrSize = 4 ? "\Sysnative" : "\System32")
global TERMSRV_PATH := SYSTEM_DIR_64 "\termsrv.dll"
global POWERSHELL_64 := SYSTEM_DIR_64 "\WindowsPowerShell\v1.0\powershell.exe"
global TERMINAL_SERVER_KEY := "HKLM\SYSTEM\CurrentControlSet\Control\Terminal Server"
global TERMSERVICE_KEY := "HKLM\SYSTEM\CurrentControlSet\Services\TermService\Parameters"
global REMOTE_SESSION_POLICY_KEY := "HKLM\SOFTWARE\Policies\Microsoft\Windows NT\Terminal Services"
global REMOTE_DESKTOP_CLIENT_KEY := "HKCU\Software\Microsoft\Terminal Server Client"
; Remote Desktop keeps drawing a minimized session only with this value.
global KEEP_DRAWING_MINIMIZED := 2
global SM_REMOTESESSION := 0x1000

; The Remote Desktop version whose repair the player turned down, so the
; question waits for the next Windows update.
global g_BackgroundDeclinedVersion := ""
global g_PrivateServerLink := ""
global g_BackgroundAutoStart := true

global BACKGROUND_CHECKS := [
    { test: IsRemoteDesktopOn, ok: "Remote Desktop is on", missing: "Remote Desktop is off: press Set up" },
    { test: IsRdpWrapperInstalled, ok: "RDP Wrapper is installed", missing: "RDP Wrapper is not installed: press Set up" },
    { test: IsWindowsVersionWrapped, ok: "RDP Wrapper knows this Windows ({})", missing: "RDP Wrapper does not know this Windows ({}): press Set up" },
    { test: IsRemoteDesktopListening, ok: "Remote Desktop accepts connections", missing: "Remote Desktop refuses connections: restart the PC, then press Set up" },
    { test: IsGraphicsCardShared, ok: "Remote sessions use the graphics card", missing: "Remote sessions draw without the graphics card: press Set up" },
    { test: IsBackgroundSessionReady, ok: "The background session runs DIG Macro when it signs in", missing: "The background session does not run DIG Macro yet: press Set up" },
    { test: IsDrawingKeptMinimized, ok: "Digging goes on with Remote Desktop minimized", missing: "Digging stops with Remote Desktop minimized: press Keep it drawing" }
]

AddBackgroundSettings(dialog) {
    dialog.AddText("Section w" DIG_SETTINGS_TEXT_WIDTH, BACKGROUND_INTRO)
    rows := []
    for check in BACKGROUND_CHECKS
        rows.Push(dialog.AddText("xs y+4 r1 w" DIG_SETTINGS_TEXT_WIDTH, ""))
    setUp := dialog.AddButton("xs y+8 w" BACKGROUND_BUTTON_WIDTH (IsRemoteSession() ? " Disabled" : ""), "Set up...")
    setUp.OnEvent("Click", (*) => SetUpBackground(rows))
    recheck := dialog.AddButton("x+6 yp", "Check again")
    recheck.OnEvent("Click", (*) => ShowBackgroundChecks(rows))
    keepDrawing := dialog.AddButton("x+6 yp w" BACKGROUND_BUTTON_WIDTH (IsRemoteSession() ? " Disabled" : ""), "Keep it drawing")
    keepDrawing.OnEvent("Click", (*) => KeepDrawingMinimized(rows))
    AddBackgroundControl(dialog)
    AddBackgroundAutoStart(dialog)
    AddPrivateServerSetting(dialog)
    dialog.AddText("xs y+8 w" DIG_SETTINGS_TEXT_WIDTH " " ThemeColor("note"), BACKGROUND_WRAPPER_WARNING)
    dialog.AddLink("xs y+6 w" DIG_SETTINGS_TEXT_WIDTH, BACKGROUND_LINKS)
    ShowBackgroundChecks(rows)
}

ShowBackgroundChecks(rows) {
    version := TermsrvVersion()
    for check in BACKGROUND_CHECKS {
        ready := check.test.Call()
        look := BackgroundCheckLook(ready)
        rows[A_Index].SetFont(look.color)
        rows[A_Index].Value := look.mark Format(ready ? check.ok : check.missing, version)
    }
}

BackgroundCheckLook(ready) {
    if (ready)
        return { mark: "✓ ", color: ThemeColor("running") }
    return { mark: "✗ ", color: ThemeColor("problem") }
}

SetUpBackground(rows) {
    if (!AskBackground(BACKGROUND_DISCLAIMER) || !AskBackground(Format(BACKGROUND_CHANGES, BACKGROUND_ACCOUNT)))
        return
    RunBackgroundSetup()
    ShowBackgroundChecks(rows)
}

AddBackgroundAutoStart(dialog) {
    box := dialog.AddCheckbox("xs y+6 w" DIG_SETTINGS_TEXT_WIDTH (g_BackgroundAutoStart ? " Checked" : ""), BACKGROUND_AUTO_START_TEXT)
    box.OnEvent("Click", (control, *) => SetBackgroundAutoStart(control.Value = 1))
}

SetBackgroundAutoStart(on) {
    global g_BackgroundAutoStart

    g_BackgroundAutoStart := on
    SaveDigSettings()
}

AddPrivateServerSetting(dialog) {
    label := dialog.AddText("xs y+8 w" DIG_SETTINGS_TEXT_WIDTH, PRIVATE_SERVER_TEXT)
    link := dialog.AddEdit("xs y+4 w" DIG_SETTINGS_TEXT_WIDTH " r1", g_PrivateServerLink)
    link.OnEvent("Change", (control, *) => OnPrivateServerChanged(control, label))
}

; A link Roblox cannot open is not kept, so the session never tries it.
OnPrivateServerChanged(control, label) {
    global g_PrivateServerLink

    link := Trim(control.Text)
    valid := link = "" || PrivateServerLaunchUri(link) != ""
    label.SetFont(valid ? ThemeColor("text") : ThemeColor("problem"))
    label.Value := valid ? PRIVATE_SERVER_TEXT : PRIVATE_SERVER_PROBLEM
    g_PrivateServerLink := valid ? link : ""
    SaveDigSettings()
}

; No is the default answer, so Enter never installs anything.
AskBackground(question) {
    return MsgBox(question, "DIG Macro", "YesNo Icon! Default2 " DIG_MSGBOX_OPTIONS) = "Yes"
}

; Returns the set up script's exit code, or "" when it could not run.
RunBackgroundSetup() {
    LogBackground(Format("Set up asked for Windows Remote Desktop {}.", TermsrvVersion()))
    folder := A_Temp "\dig-macro-background"
    try {
        DirCreate(folder)
        zipPath := IsRdpWrapperInstalled() ? "" : folder "\RDPWrap-v1.6.2.zip"
        if (zipPath != "")
            DownloadToFile(RDP_WRAPPER_ZIP_URL, zipPath)
        DownloadToFile(RDP_WRAPPER_LIST_URL, folder "\rdpwrap.ini")
        exitCode := RunWait(BackgroundSetupCommand(zipPath, folder "\rdpwrap.ini"))
    } catch as err {
        LogBackground("Set up could not run: " err.Message)
        MsgBox("Set up could not run: " err.Message, "DIG Macro", "Icon! " DIG_MSGBOX_OPTIONS)
        return ""
    }
    DirDelete(folder, true)
    ShowBackgroundSetupResult(exitCode)
    return exitCode
}

; The script asks for the new account's password itself, in a Windows prompt,
; so the password never passes through the macro.
BackgroundSetupCommand(zipPath, listPath) {
    command := Format('*RunAs "{}" -NoProfile -ExecutionPolicy Bypass -File "{}" -Ini "{}" -Log "{}" -Account {} -Owner "{}" -Shared "{}"'
        , POWERSHELL_64, BACKGROUND_SETUP_SCRIPT, listPath, BackgroundLogPath(), BACKGROUND_ACCOUNT, EnvGet("USERDOMAIN") "\" A_UserName, BACKGROUND_SHARED_DIR)
    if (zipPath != "")
        command .= ' -Zip "' zipPath '"'
    return command
}

ShowBackgroundSetupResult(exitCode) {
    if (BACKGROUND_SETUP_RESULTS.Has(exitCode)) {
        detail := exitCode = BACKGROUND_UNKNOWN_WINDOWS ? TermsrvVersion() : BACKGROUND_ACCOUNT
        MsgBox(Format(BACKGROUND_SETUP_RESULTS[exitCode], detail, BackgroundLogPath()), "DIG Macro", DIG_MSGBOX_OPTIONS)
        return
    }
    MsgBox(Format("Set up failed. Every step is in {}.", BackgroundLogPath()), "DIG Macro", "Icon! " DIG_MSGBOX_OPTIONS)
}

; After a Windows update RDP Wrapper may be switched off or not know the new
; Remote Desktop. Only local files and the registry are read here; the network
; is used only if the player chooses to repair.
CheckBackgroundAfterWindowsUpdate() {
    ; Repairing restarts Remote Desktop, which would end the session asking.
    if (IsRemoteSession() || !FileExist(RDP_WRAPPER_INI) || IsBackgroundWorking())
        return
    version := TermsrvVersion()
    if (version = g_BackgroundDeclinedVersion)
        return
    LogBackground(Format("Remote Desktop {} no longer works with RDP Wrapper (installed: {}, knows this version: {}).", version, IsRdpWrapperInstalled(), IsWindowsVersionWrapped()))
    if (!AskBackground(Format(BACKGROUND_REPAIR_QUESTION, version))) {
        LogBackground("Repair declined.")
        SkipRepairUntilWindowsUpdates(version)
        return
    }
    if (RunBackgroundSetup() = BACKGROUND_UNKNOWN_WINDOWS)
        SkipRepairUntilWindowsUpdates(version)
}

SkipRepairUntilWindowsUpdates(version) {
    global g_BackgroundDeclinedVersion

    g_BackgroundDeclinedVersion := version
    SaveDigSettings()
}

IsBackgroundWorking() {
    return IsRdpWrapperInstalled() && IsWindowsVersionWrapped()
}

LoadBackgroundSettings(saved) {
    global g_BackgroundDeclinedVersion, g_BackgroundControl, g_PrivateServerLink, g_BackgroundAutoStart

    if (saved.HasOwnProp("backgroundDeclinedVersion") && !IsObject(saved.backgroundDeclinedVersion))
        g_BackgroundDeclinedVersion := saved.backgroundDeclinedVersion
    if (saved.HasOwnProp("backgroundAutoStart"))
        g_BackgroundAutoStart := saved.backgroundAutoStart = 1
    if (saved.HasOwnProp("privateServerLink") && !IsObject(saved.privateServerLink) && PrivateServerLaunchUri(saved.privateServerLink) != "")
        g_PrivateServerLink := saved.privateServerLink
    ; The copy in the background session is the one controlled, never a controller.
    g_BackgroundControl := !DIG_IS_AGENT && saved.HasOwnProp("backgroundControl") && saved.backgroundControl = 1
}

; Made by BackgroundSetup.ps1, which also has the session account run the
; macro from it at sign in.
IsBackgroundSessionReady() {
    return DirExist(BACKGROUND_SHARED_DIR) != ""
}

LogBackground(text) {
    DirCreate(DIG_LOG_DIR)
    FileAppend(FormatTime(, "yyyy-MM-dd HH:mm:ss") "  " text "`n", BackgroundLogPath(), "UTF-8")
}

BackgroundLogPath() {
    return DIG_LOG_DIR "\" BACKGROUND_LOG_NAME
}

; Only the player's own account: the setting belongs to the Remote Desktop
; window that shows the second session.
KeepDrawingMinimized(rows) {
    try {
        RegWrite(KEEP_DRAWING_MINIMIZED, "REG_DWORD", REMOTE_DESKTOP_CLIENT_KEY, "RemoteDesktop_SuppressWhenMinimized")
    } catch as err {
        LogBackground("Could not change the Remote Desktop setting: " err.Message)
        ShowDigProblem(Format("Could not change the Remote Desktop setting: {}", err.Message))
        return
    }
    ShowBackgroundChecks(rows)
}

IsRemoteSession() {
    return DllCall("GetSystemMetrics", "Int", SM_REMOTESESSION) != 0
}

IsRemoteDesktopOn() {
    return RegRead(TERMINAL_SERVER_KEY, "fDenyTSConnections", 1) = 0
}

; Remote Desktop can be on and patched yet not listen, which RDP Wrapper users
; report on some Windows Home builds until the PC restarts.
IsRemoteDesktopListening() {
    port := RegRead(TERMINAL_SERVER_KEY "\WinStations\RDP-Tcp", "PortNumber", RDP_DEFAULT_PORT)
    size := 0
    DllCall("iphlpapi\GetTcpTable", "Ptr", 0, "UInt*", &size, "Int", 0)
    table := Buffer(size)
    if (DllCall("iphlpapi\GetTcpTable", "Ptr", table, "UInt*", &size, "Int", 0) != 0)
        return false
    Loop NumGet(table, 0, "UInt") {
        row := 4 + (A_Index - 1) * MIB_TCPROW_SIZE
        ; The port is in network byte order in the low two bytes.
        localPort := NumGet(table, row + 8, "UInt")
        localPort := ((localPort & 0xFF) << 8) | ((localPort >> 8) & 0xFF)
        if (NumGet(table, row, "UInt") = MIB_TCP_STATE_LISTEN && localPort = port)
            return true
    }
    return false
}

IsRdpWrapperInstalled() {
    return RegExMatch(RegRead(TERMSERVICE_KEY, "ServiceDll", ""), "i)\\rdpwrap\.dll$") > 0
}

; RDP Wrapper patches termsrv.dll by the offsets its ini lists for each version.
IsWindowsVersionWrapped() {
    version := TermsrvVersion()
    if (version = "" || !FileExist(RDP_WRAPPER_INI))
        return false
    return InStr(FileRead(RDP_WRAPPER_INI), "[" version "]") > 0
}

IsGraphicsCardShared() {
    return RegRead(REMOTE_SESSION_POLICY_KEY, "bEnumerateHWBeforeSW", 0) = 1
}

IsDrawingKeptMinimized() {
    return RegRead(REMOTE_DESKTOP_CLIENT_KEY, "RemoteDesktop_SuppressWhenMinimized", 0) = KEEP_DRAWING_MINIMIZED
}

TermsrvVersion() {
    try {
        return FileGetVersion(TERMSRV_PATH)
    } catch {
        return ""
    }
}
