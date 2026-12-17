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

; While a dig run is on, the main window is minimized: wherever the player left
; it, a click meant for Roblox could land on it. Outside a passive run, where
; the player is at the game, a small status window takes its place. It lets
; every click through to what is under it and never takes the focus.

; WS_EX_NOACTIVATE, WS_EX_LAYERED and WS_EX_TRANSPARENT.
global MINI_STATUS_STYLE := "+AlwaysOnTop -Caption +ToolWindow +E0x08080020"
global MINI_STATUS_WIDTH := 290
global MINI_STATUS_HEIGHT := 42
global MINI_STATUS_ALPHA := 225
global MINI_STATUS_BACKGROUND := "1E1E1E"
global MINI_STATUS_HINT := "F1 stops."
; ShowWindow's SW_SHOWNOACTIVATE.
global SW_SHOW_NO_ACTIVATE := 4

; { window: the status window or "", restoreMain }, or "" while no run is on.
global g_MiniStatus := ""

; Called with each refresh of the main window.
SyncMiniStatus() {
    global g_MiniStatus

    if (DigRun && !g_MiniStatus)
        g_MiniStatus := { window: DigRun.passive ? "" : NewMiniStatusWindow(DigRun), restoreMain: MinimizeMainWindow() }
    else if (!DigRun && g_MiniStatus)
        CloseMiniStatus()
    if (g_MiniStatus && g_MiniStatus.window)
        SetShownText(g_MiniStatus.window.stats, FormatMiniStats(DigRun))
}

FormatMiniStats(run) {
    return FormatDuration(A_TickCount - run.startedAt) " · " FormatDigStats(run)
}

; Placed where the main window is, so it is made before that is minimized.
NewMiniStatusWindow(run) {
    WinGetPos(&mainX, &mainY, , , g_DigWindow.gui)
    window := Gui(MINI_STATUS_STYLE)
    window.BackColor := MINI_STATUS_BACKGROUND
    window.SetFont("s9 cWhite", "Segoe UI")
    stats := window.AddText("x8 y4 w" (MINI_STATUS_WIDTH - 16) " h16", FormatMiniStats(run))
    window.SetFont("cA0A0A0")
    hint := window.AddText("x8 y22 w" (MINI_STATUS_WIDTH - 16) " h16", MINI_STATUS_HINT)
    window.Show(Format("x{} y{} w{} h{} NoActivate", mainX, mainY, MINI_STATUS_WIDTH, MINI_STATUS_HEIGHT))
    WinSetTransparent(MINI_STATUS_ALPHA, window)
    return { gui: window, stats: stats, hint: hint }
}

; Takes the place of the hint for the rest of the run.
ShowMiniStatusNote(text) {
    if (g_MiniStatus && g_MiniStatus.window)
        SetShownText(g_MiniStatus.window.hint, text)
}

; Whether it was shown, so the run's end brings it back.
MinimizeMainWindow() {
    if (IsDigWindowMinimized())
        return false
    g_DigWindow.gui.Minimize()
    return true
}

; The main window comes back without taking the focus from Roblox.
CloseMiniStatus() {
    global g_MiniStatus

    if (g_MiniStatus.window)
        g_MiniStatus.window.gui.Destroy()
    if (g_MiniStatus.restoreMain)
        DllCall("ShowWindow", "Ptr", g_DigWindow.gui.Hwnd, "Int", SW_SHOW_NO_ACTIVATE)
    g_MiniStatus := ""
}