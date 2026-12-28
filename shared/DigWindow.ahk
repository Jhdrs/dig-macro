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

; The macro's window: a switch between digging and the Charm Chisel, the state
; of each mode and what is switched on. Everything that is set lives in the
; Settings dialog. All of it, with the window's position, is kept in
; settings/dig.json in DIG_DATA_DIR.

global SETTINGS_FILE := DIG_DATA_DIR "\settings\dig.json"
; Earlier versions kept these in the macro's own folder.
global LEGACY_USER_DIRS := ["settings", "logs"]
; The hotkeys and the area selection change state outside the window, so it is
; redrawn on a timer rather than only after its own controls.
global DIG_WINDOW_REFRESH_MS := 250
global DIG_WINDOW_DEFAULT_POS := { x: 10, y: 10 }
global DIG_WINDOW_WIDTH := 290
global DIG_WINDOW_HEIGHT := 278
; Extra height for the overlay's lines while the overlay is on.
global DIG_WINDOW_OVERLAY_HEIGHT := 82
; Dig controls shown only when needed.
global DIG_WINDOW_OPTIONAL_CONTROLS := Map("overlayInfo", true, "adapting", true, "offsets", true, "offsetsSpin", true)
; The offsets check takes Adapting's place while it runs, and for this long
; after it finds them.
global DIG_OFFSETS_READY_SHOW_MS := 5000
global DIG_OFFSETS_PROGRESS := Map(
    OFFSETS_FINDING, { glyph: Chr(0x21BB), text: "Finding offsets", color: "accent" },
    OFFSETS_READY, { glyph: Chr(0x2713), text: "Offsets ready", color: "running" },
    OFFSETS_INCOMPLETE, { glyph: Chr(0x26A0), text: "Offsets missing", color: "problem" },
    OFFSETS_NOT_FOUND, { glyph: Chr(0x2715), text: "Offsets not found", color: "problem" })
global g_OffsetsProgress := { state: "", at: 0 }
; While the offsets are searched for, an arrow turns left of the text: a turn a
; second, drawn once at each of OFFSETS_SPIN_FRAMES angles over the window's
; colour and shown one after another.
global OFFSETS_SPIN_FRAMES := 24
global OFFSETS_SPIN_FRAME_MS := 42
global OFFSETS_SPIN_SIZE := 16
global OFFSETS_SPIN_GAP := 3
global OFFSETS_SPIN_SWEEP := 300
global WM_GETFONT := 0x31
global DIG_FOCUS_TIMEOUT_S := 1
global DIG_MODE_DIG := "dig"
global DIG_MODE_CHISEL := "chisel"
global DIG_HELP_TEXT := "
(
1. Open DIG and equip your shovel.
2. Optional: Mark a clear patch of ground to dig in.
3. Press Start. With Shift Lock on, F1 stops.

F1 start or stop · F2 calibration · F3 overlay
F4 mark the area · F5 clear it · F8 exit

Chisel: open the backpack on Charms with Shift Lock off, press Pick and click the Charm's card, choose the targets and press Start.

Keep the shovel and the items you use in the hotbar.
)"

global DIG_SETTINGS_TABS := ["Dig", "Guard", "Servers", "Items", "Events", "Alerts", "Discord", "Display", "Background", "History", "Info"]
; Fixed, as the tabs are filled only when shown: fits the tallest, Dig.
global DIG_SETTINGS_TAB_WIDTH := 668
global DIG_SETTINGS_TAB_HEIGHT := 472
global DIG_SETTINGS_WINDOW := "Settings"
; The tab Settings opens on: the last one shown.
global g_SettingsTab := DIG_SETTINGS_TABS[1]
global WM_SETREDRAW := 0x0B
; Invalidate, erase, all children, at once.
global RDW_REPAINT_ALL := 0x185
; Written in both languages: it is for the players who had the window in Spanish.
global DIG_SPANISH_ENDED_TEXT := "The Spanish translation has been discontinued. / La traducción al español se ha descontinuado."
global DIG_ZIP_LOGS_TEXT := "Puts every log in one ZIP, to share."
global DIG_SHARE_DIR := DIG_DATA_DIR
global DIG_CALIBRATION_TEXT := "Calibration (F2): each dig tries a different click lead and logs it."
global DIG_TOTEMS_TOGGLE_TEXT := "Place these totems from the hotbar"
global DIG_TOTEMS_TEXT := "At the centre of the area, or where you stand, and again when one runs out."
global DIG_SETTINGS_ICON := Chr(0x2699)
; Every tab is as wide as the History list, the widest.
global DIG_SETTINGS_TEXT_WIDTH := HISTORY_LIST_WIDTH
global DIG_SETTINGS_BUTTON_WIDTH := 80
global DIG_SHOWCASE_TEXT := "Showcase: covers your name, title, badges, the server region and the game version, and your name in the Equipment Bag, Journal and Bank."
global DIG_SETTINGS_LABEL_WIDTH := 116
global DIG_SETTINGS_FIELD_WIDTH := 178
; Rows a list shows before it scrolls. Without a row count, AutoHotkey sizes a
; list by measuring every item, about 2 ms each.
global DIG_SETTINGS_LIST_ROWS := 12
global DIG_SKIP_BANNERS_TEXT := "Skip Divine and Prismatic digs."
global DIG_QUICK_NORMAL_TEXT := "Click the Normal Spot at once when it does not add a click to the dig."
global DIG_IN_PLACE_TEXT := "Dig the spot you face at Start, over and over, without moving."
global DIG_IN_PLACE_WARNING := "Normal digging is now almost as fast as Dig in place, so it is not worth the risk."
global DIG_MOUSE_TURN_TEXT := "Turn the camera with the mouse instead of the arrow keys (faster)"
global DIG_FAST_FINISH_TEXT := "Fast finish clicks as fast as it can at {}% depth or less."
; Settings grouped under a title, in a box as wide as the other tabs' text.
global DIG_GROUP_PADDING := 10
global DIG_GROUP_TITLE_HEIGHT := 20
global DIG_GROUP_GAP := 10
global DIG_GROUP_INDENT := 18
global DIG_GROUP_INNER_WIDTH := DIG_SETTINGS_TEXT_WIDTH - 2 * DIG_GROUP_PADDING
global DIG_GROUP_FIELD_WIDTH := DIG_GROUP_INNER_WIDTH - DIG_SETTINGS_LABEL_WIDTH - 6
global DIG_FAST_FINISH_ANY_SHOVEL := "Any shovel"
global FAST_FINISH_CHOICES := [
    { label: "Off", mode: FAST_FINISH_OFF },
    { label: "Click anywhere", mode: FAST_FINISH_ANYWHERE },
    { label: "Click only inside the Hit zone", mode: FAST_FINISH_IN_HIT }
]
global DIG_RARITIES_TEXT := "Only dig these rarities (none ticked digs all):"
global DIG_SKIP_WHILE_TEXT := "Skip just while:"
global DIG_COLUMN_GAP := 4
global DIG_HALF_COLUMN_WIDTH := (DIG_GROUP_INNER_WIDTH - DIG_COLUMN_GAP) // 2
global DIG_RARITY_BOX_WIDTH := (DIG_GROUP_INNER_WIDTH - 3 * DIG_COLUMN_GAP) // 4

global g_DigWindow := ""
global g_DigWindowPos := DIG_WINDOW_DEFAULT_POS
global g_DigStatus := { text: "Ready.", problem: false }

; The updater waits for the new version to report that it started, so that comes
; before the changelog, which waits for the player.
StartPlayerWindows() {
    StartBot()
    ReportUpdateStarted()
    ShowChangelogOnce()
}

OpenMainWindow() {
    CreateDigWindow()
    StartUpdateCheck()
    SetTimer(CheckBackgroundAfterWindowsUpdate, -1)
}

CreateDigWindow() {
    global g_DigWindow

    ; A tool window has no minimize button and no taskbar button to bring it back.
    window := DigGui("+AlwaysOnTop +MinimizeBox", "DIG Macro " DIG_VERSION)
    window.SetFont("s9", "Segoe UI")
    window.OnEvent("Close", (*) => ExitApp())
    controls := AddCommonControls(window)
    controls.dig := AddDigControls(window)
    controls.chisel := AddChiselControls(window)
    g_DigWindow := { gui: window, controls: controls, mode: DIG_MODE_DIG, shown: Map("height", DIG_WINDOW_HEIGHT) }
    controls.chisel.budget.Value := g_ChiselBudget
    ShowWindowMode(DIG_MODE_DIG)
    window.Show(Format("x{} y{} w{} h{} NoActivate", g_DigWindowPos.x, g_DigWindowPos.y, DIG_WINDOW_WIDTH, g_DigWindow.shown["height"]))
    RefreshDigWindow()
    SetTimer(RefreshDigWindow, DIG_WINDOW_REFRESH_MS)
}

AddCommonControls(window) {
    controls := {}
    controls.modeDig := window.AddRadio("x10 y6 w118 h24 0x1000 Group Checked", "Dig")
    controls.modeDig.OnEvent("Click", (*) => ShowWindowMode(DIG_MODE_DIG))
    controls.modeChisel := window.AddRadio("x132 y6 w118 h24 0x1000", "Chisel")
    controls.modeChisel.OnEvent("Click", (*) => ShowWindowMode(DIG_MODE_CHISEL))
    ; Segoe UI has no gear; Segoe UI Symbol does.
    window.SetFont("s11", "Segoe UI Symbol")
    controls.settings := window.AddButton("x256 y6 w24 h24", DIG_SETTINGS_ICON)
    window.SetFont("s9", "Segoe UI")
    controls.settings.OnEvent("Click", (*) => ShowDigSettings())
    controls.start := window.AddButton("x10 y38 w96 h30", "Start")
    controls.start.OnEvent("Click", (*) => OnStartClicked())
    window.SetFont("s10 bold")
    controls.state := window.AddText("x116 y44 w164 h20", "")
    window.SetFont("s9 norm")
    controls.update := window.AddButton("x186 y40 w94 h26 Hidden", "")
    controls.update.OnEvent("Click", (*) => InstallUpdate())
    controls.status := window.AddText("x10 y74 w270 h32", "")
    controls.restartSession := window.AddButton("x92 y170 w96 h24 Hidden", "Restart session")
    controls.restartSession.OnEvent("Click", (*) => RestartBackgroundSession())
    controls.endSession := window.AddButton("x192 y170 w88 h24 Hidden", "End session")
    controls.endSession.OnEvent("Click", (*) => EndBackgroundSession())
    window.AddText("x10 y130 w270 h2 0x10")
    return controls
}

AddDigControls(window) {
    controls := {}
    controls.stats := window.AddText("x10 y108 w270 h16 " ThemeColor("note"), FormatDigStats({ completed: 0, lost: 0, skipped: 0, sold: 0 }))
    controls.area := window.AddText("x10 y144 w146 h16", "")
    controls.mark := window.AddButton("x160 y140 w58 h24", "Mark")
    controls.mark.OnEvent("Click", (*) => SelectMacroArea())
    controls.clear := window.AddButton("x222 y140 w58 h24", "Clear")
    controls.clear.OnEvent("Click", (*) => RunAndRefocus(ClearMacroArea))
    controls.overlay := window.AddCheckbox("x10 y172 w80 h20", "Overlay")
    controls.overlay.OnEvent("Click", (*) => RunAndRefocus(ToggleMacroOverlay))
    controls.passive := window.AddCheckbox("x96 y172 w72 h20", "Passive")
    controls.passive.OnEvent("Click", (control, *) => OnPassiveClicked(control))
    controls.adapting := window.AddText("x180 y175 w100 h16 Right Hidden " ThemeColor("accent"), "Adapting")
    ; Segoe UI lacks the arrow; Segoe UI Symbol has it.
    window.SetFont("s9", "Segoe UI Symbol")
    controls.offsets := window.AddText("x164 y175 w116 h16 Right Hidden", "")
    window.SetFont("s9", "Segoe UI")
    controls.offsetsSpin := window.AddPicture("x164 y175 w" OFFSETS_SPIN_SIZE " h" OFFSETS_SPIN_SIZE " Hidden")
    controls.divider := window.AddText("x10 y200 w270 h2 0x10")
    controls.world := window.AddText("x10 y210 w190 h16", "Weather: unknown")
    controls.elapsed := window.AddText("x200 y210 w80 h16 Right " ThemeColor("note"), "")
    controls.automations := window.AddText("x10 y230 w270 h46 " ThemeColor("note"), "")
    controls.overlayInfo := window.AddText("x10 y" DIG_WINDOW_HEIGHT " w270 h78 " ThemeColor("note") " Hidden", "")
    return controls
}

ShowDigStatus(text) {
    global g_DigStatus

    g_DigStatus := { text: text, problem: false }
    RefreshDigWindow()
}

ShowDigProblem(text) {
    global g_DigStatus

    g_DigStatus := { text: text, problem: true }
    RefreshDigWindow()
}

; Counters are only rewritten while a run is on, so a note set after it stays.
ShowDigStatsNote(text) {
    if (g_DigWindow)
        SetShownText(g_DigWindow.controls.dig.stats, text)
}

; Each mode shows its own controls; the window takes the height they need.
ShowWindowMode(mode) {
    g_DigWindow.mode := mode
    for name, control in g_DigWindow.controls.dig.OwnProps()
        control.Visible := mode = DIG_MODE_DIG && !DIG_WINDOW_OPTIONAL_CONTROLS.Has(name)
    g_DigWindow.shown["overlayPanel"] := false
    g_DigWindow.shown["adapting"] := false
    g_DigWindow.shown["offsets"] := false
    g_DigWindow.shown["offsetsSpin"] := false
    ShowCharmInWindow()
    RefreshDigWindow()
}

; Counters stay on screen after a session ends, so they are only rewritten while
; one runs.
RefreshDigWindow() {
    if (!g_DigWindow)
        return
    SyncMiniStatus()
    controls := g_DigWindow.controls
    if (g_BackgroundControl) {
        ShowBackgroundSession(controls)
        return
    }
    HideSessionButtons(controls)
    running := DigRun != "" || ChiselRun != ""
    passive := DigRun != "" && DigRun.passive
    SetShownText(controls.start, running ? "Stop" : "Start")
    SetShownVisible(controls.start, !passive)
    SetShownText(controls.state, DescribeRunState(running, passive))
    SetShownColor(controls.state, running ? ThemeColor("running") : ThemeColor("text"))
    SetShownText(controls.status, DigStatusText())
    SetShownColor(controls.status, g_DigStatus.problem ? ThemeColor("problem") : ThemeColor("text"))
    controls.modeDig.Enabled := !running
    controls.modeChisel.Enabled := !running
    controls.start.Enabled := !g_Updating
    ShowUpdateButton(controls.update, !running && !g_Updating && IsUpdateReady())
    if (g_DigWindow.mode = DIG_MODE_DIG)
        RefreshDigControls(controls.dig, running, passive)
    else
        RefreshChiselControls(controls.chisel)
}

DescribeRunState(running, passive) {
    if (passive)
        return "Passive"
    return running ? "Running" : "Stopped"
}

RefreshDigControls(controls, running, passive) {
    controls.passive.Value := passive ? 1 : 0
    controls.passive.Enabled := passive || !running
    if (DigRun) {
        SetShownText(controls.stats, FormatDigStats(DigRun))
        SetShownText(controls.world, FormatWorldLine())
        SetShownText(controls.elapsed, FormatDuration(A_TickCount - DigRun.startedAt))
    }
    SetShownText(controls.area, FormatAreaLabel(g_Area))
    SetShownText(controls.automations, FormatAutomations(passive))
    for control in [controls.mark, controls.clear]
        control.Enabled := !running && !g_Selection
    controls.overlay.Value := g_Overlay ? 1 : 0
    offsetsShown := ShowOffsetsProgress(controls)
    ShowAdapting(controls, DigRun != "" && DigRun.adapting && !offsetsShown)
    ShowOverlayPanel(controls, g_Overlay != "")
    SetWindowHeight(DIG_WINDOW_HEIGHT + (g_Overlay != "" ? DIG_WINDOW_OVERLAY_HEIGHT : 0))
}

; "Meteor Shower · Stormy · Night" while a run is attached to the game.
FormatWorldLine() {
    try {
        world := ReadWorldRules()
    } catch {
        return "Weather: cannot be read"
    }
    event := (world.event != WORLD_NO_EVENT) ? world.event " · " : ""
    return event world.weather " · " world.cycle
}

; What is switched on in Settings, so it is in sight while digging.
FormatAutomations(passive) {
    parts := passive ? PassiveAutomations() : ActiveAutomations()
    if (!parts.Length)
        return "On: nothing"
    text := ""
    for part in parts
        text .= (A_Index > 1 ? " · " : "") part
    return Format("On: {}", text)
}

PassiveAutomations() {
    parts := ["Passive"]
    if (g_FastFinish != FAST_FINISH_OFF)
        parts.Push("Fast finish")
    return parts
}

ActiveAutomations() {
    parts := []
    if (g_DigInPlace)
        parts.Push(g_SkipBannerRarities ? "In place, no banners" : "In place")
    if (IsMouseTurnChosen() && !g_DigInPlace)
        parts.Push("Mouse turns")
    if (g_PlayerGuard)
        parts.Push("Player guard")
    if (g_FriendGuard)
        parts.Push("Friend guard")
    if (g_WatchedPlayers.Length)
        parts.Push(Format("Watching {}", g_WatchedPlayers.Length))
    if (g_AutoSellAt != AUTO_SELL_OFF)
        parts.Push(g_AutoSellAt = AUTO_SELL_FULL ? "Sell when full" : Format("Sell at {}", g_AutoSellAt))
    if (g_AutoHorn != "")
        parts.Push(Format("Horn {}", g_AutoHorn (g_AutoHornCombo != "" ? " + " g_AutoHornCombo : "")))
    else if (g_HornSkipStorms)
        parts.Push("Skip rain")
    if (g_GearWhile != "")
        parts.Push(Format("Gear {}", g_GearWhile))
    if (g_AutoTotemOn && g_AutoTotems.Length)
        parts.Push(Format("Totems {}", g_AutoTotems.Length))
    if (g_WantedRarities.Length)
        parts.Push(Format(g_WantedRarities.Length = 1 ? "Only {} rarity" : "Only {} rarities", g_WantedRarities.Length))
    if (g_FastFinish != FAST_FINISH_OFF)
        parts.Push("Fast finish")
    return parts
}

ShowUpdateButton(control, shown) {
    if (shown)
        SetShownText(control, Format("Update {}", g_NewerRelease.version))
    if (g_DigWindow.shown.Get("update", false) = shown)
        return
    g_DigWindow.shown["update"] := shown
    control.Visible := shown
}

; Shows while the run is learning how long to wait before the first click.
ShowAdapting(controls, adapting) {
    if (g_DigWindow.shown.Get("adapting", false) = adapting)
        return
    g_DigWindow.shown["adapting"] := adapting
    controls.adapting.Visible := adapting
}

; Returns whether the offsets check is shown.
ShowOffsetsProgress(controls) {
    progress := g_OffsetsProgress
    shown := progress.state != "" && (progress.state != OFFSETS_READY || A_TickCount - progress.at < DIG_OFFSETS_READY_SHOW_MS)
    finding := shown && progress.state = OFFSETS_FINDING
    if (shown) {
        look := DIG_OFFSETS_PROGRESS[progress.state]
        SetShownText(controls.offsets, finding ? look.text : look.glyph " " look.text)
        SetShownColor(controls.offsets, ThemeColor(look.color))
    }
    if (g_DigWindow.shown.Get("offsets", false) != shown) {
        g_DigWindow.shown["offsets"] := shown
        controls.offsets.Visible := shown
    }
    ShowOffsetsSpinner(controls, finding)
    return shown
}

; The text is right-aligned, so the arrow goes where it starts.
ShowOffsetsSpinner(controls, finding) {
    if (g_DigWindow.shown.Get("offsetsSpin", false) = finding)
        return
    g_DigWindow.shown["offsetsSpin"] := finding
    SetTimer(TurnOffsetsSpinner, finding ? OFFSETS_SPIN_FRAME_MS : 0)
    if (finding) {
        controls.offsets.GetPos(&x, &y, &width)
        controls.offsetsSpin.Move(x + width - TextWidth(controls.offsets) - OFFSETS_SPIN_GAP - OFFSETS_SPIN_SIZE, y)
        TurnOffsetsSpinner()
    }
    controls.offsetsSpin.Visible := finding
}

TurnOffsetsSpinner() {
    static frame := 0
    frames := OffsetsSpinnerFrames()
    frame := Mod(frame, frames.Length) + 1
    g_DigWindow.controls.dig.offsetsSpin.Value := "HBITMAP:*" frames[frame]
}

OffsetsSpinnerFrames() {
    static frames := []
    if (frames.Length)
        return frames
    StartGdiplus()
    pixels := Round(OFFSETS_SPIN_SIZE * A_ScreenDPI / 96)
    background := WindowBackgroundArgb()
    Loop OFFSETS_SPIN_FRAMES
        frames.Push(DrawSpinnerFrame(pixels, (A_Index - 1) * 360 / OFFSETS_SPIN_FRAMES, background))
    return frames
}

; An arc from angle round OFFSETS_SPIN_SWEEP degrees clockwise, with a head.
DrawSpinnerFrame(pixels, angle, background) {
    graphics := NewImageGraphics(pixels, pixels, &bitmap)
    radius := pixels * 0.28
    centre := pixels / 2
    DllCall(GdipProc("GdipDrawArc"), "Ptr", graphics, "Ptr", GdipPen(AccentArgb(), pixels / 8)
        , "Float", centre - radius, "Float", centre - radius, "Float", 2 * radius, "Float", 2 * radius, "Float", angle, "Float", OFFSETS_SPIN_SWEEP)
    FillSpinnerHead(graphics, centre, radius, (angle + OFFSETS_SPIN_SWEEP) * 0.0174532925)
    DllCall(GdipProc("GdipDeleteGraphics"), "Ptr", graphics)
    DllCall(GdipProc("GdipCreateHBITMAPFromBitmap"), "Ptr", bitmap, "Ptr*", &hbitmap := 0, "UInt", background)
    DllCall(GdipProc("GdipDisposeImage"), "Ptr", bitmap)
    return hbitmap
}

; A triangle across the arc's end, pointing on round the circle.
FillSpinnerHead(graphics, centre, radius, endRadians) {
    endX := centre + radius * Cos(endRadians)
    endY := centre + radius * Sin(endRadians)
    half := radius * 0.7
    points := [[endX + Cos(endRadians) * half, endY + Sin(endRadians) * half]
        , [endX - Cos(endRadians) * half, endY - Sin(endRadians) * half]
        , [endX - Sin(endRadians) * half * 1.2, endY + Cos(endRadians) * half * 1.2]]
    DllCall(GdipProc("GdipFillPolygon"), "Ptr", graphics, "Ptr", GdipBrush(AccentArgb()), "Ptr", PointsBuffer(points), "Int", 3, "Int", 0)
}

; How wide the control's text is in its font, in the window's units.
TextWidth(control) {
    dc := DllCall("GetDC", "Ptr", control.Hwnd, "Ptr")
    previous := DllCall("SelectObject", "Ptr", dc, "Ptr", SendMessage(WM_GETFONT, 0, 0, control), "Ptr")
    size := Buffer(8)
    text := control.Text
    DllCall("GetTextExtentPoint32W", "Ptr", dc, "WStr", text, "Int", StrLen(text), "Ptr", size)
    DllCall("SelectObject", "Ptr", dc, "Ptr", previous)
    DllCall("ReleaseDC", "Ptr", control.Hwnd, "Ptr", dc)
    return NumGet(size, 0, "Int") * 96 / A_ScreenDPI
}

; g_OffsetsProgressSink. What is being checked goes in the status line and the
; offsets log. A search can hold the script for seconds, so the window is drawn
; at each step.
OnOffsetsProgress(progress, detail) {
    global g_OffsetsProgress

    LogOffsetsStep(progress, detail)
    wasChecking := g_OffsetsProgress.state != OFFSETS_READY
    g_OffsetsProgress := { state: progress, at: A_TickCount }
    if (progress = OFFSETS_FINDING)
        ShowDigStatus(detail)
    else if (progress = OFFSETS_INCOMPLETE)
        ShowDigProblem(Format("Offsets not found: {}.", detail))
    else if (progress = OFFSETS_READY && wasChecking)
        ShowDigStatus("Offsets ready.")
    if (!g_DigWindow)
        return
    RefreshDigWindow()
    DllCall("UpdateWindow", "Ptr", g_DigWindow.gui.Hwnd)
}

; Showing a minimized window restores it, so the height waits until it is back.
SetWindowHeight(height) {
    if (g_DigWindow.shown["height"] = height || IsDigWindowMinimized())
        return
    g_DigWindow.shown["height"] := height
    g_DigWindow.gui.Show(Format("w{} h{} NoActivate", DIG_WINDOW_WIDTH, height))
}

IsDigWindowMinimized() {
    return WinGetMinMax(g_DigWindow.gui) = -1
}

; Setting a control's text redraws it, so it is only set when it changed.
SetShownText(control, text) {
    if (g_DigWindow.shown.Get(control.Hwnd, "") == text)
        return
    g_DigWindow.shown[control.Hwnd] := text
    control.Text := text
}

SetShownVisible(control, visible) {
    key := "visible" control.Hwnd
    if (g_DigWindow.shown.Get(key, true) = visible)
        return
    g_DigWindow.shown[key] := visible
    control.Visible := visible
}

SetShownColor(control, color) {
    key := "color" control.Hwnd
    if (g_DigWindow.shown.Get(key, "") == color)
        return
    g_DigWindow.shown[key] := color
    control.SetFont(color)
}

FormatDigStats(run) {
    return Format("Done {} · Lost {} · Skipped {} · Sold {}", run.completed, run.lost, run.skipped, run.sold)
}

FormatAreaLabel(area) {
    if (!area)
        return "Area: none"
    return Format("Area: {:.0f} × {:.0f} studs", area.halfWidth * 2, area.halfDepth * 2)
}

; Starting needs Roblox in front, and the click on the button has just taken it
; away.
OnStartClicked() {
    if (g_BackgroundControl || DigRun || ChiselRun) {
        ToggleActiveMode()
        return
    }
    if (FocusRoblox())
        ToggleActiveMode()
}

; F1 and the Start button act on the mode the window shows.
ToggleActiveMode() {
    if (g_Updating)
        return
    if (g_BackgroundControl)
        ToggleBackgroundSession()
    else if (g_DigWindow.mode = DIG_MODE_CHISEL)
        ToggleChisel()
    else
        ToggleDigMacro()
}

FocusRoblox() {
    hwnd := WinExist("ahk_exe " ROBLOX_INSTANCE)
    if (!hwnd) {
        ShowDigProblem("Roblox is not open.")
        return false
    }
    WinActivate(hwnd)
    return WinWaitActive(hwnd, , DIG_FOCUS_TIMEOUT_S) != 0
}

IsDigHotkeyWindowActive() {
    return WinActive("ahk_exe " ROBLOX_INSTANCE) || WinActive("ahk_pid " ProcessExist())
}

; A click in the window pauses a running macro, so Roblox gets the focus back.
RunAndRefocus(action) {
    action()
    if (DigRun)
        FocusRoblox()
}

; The settings, and the instructions under Info. The macro window waits until it
; closes, so only one is open at a time.
ShowDigSettings() {
    owner := g_DigWindow.gui
    dialog := DigGui("+AlwaysOnTop -MinimizeBox +Owner" owner.Hwnd, DIG_SETTINGS_WINDOW)
    dialog.SetFont("s9", "Segoe UI")
    tabs := dialog.AddTab3("w" DIG_SETTINGS_TAB_WIDTH " h" DIG_SETTINGS_TAB_HEIGHT, DIG_SETTINGS_TABS)
    tabs.Choose(SettingsTabIndex(g_SettingsTab))
    dialog.tabs := tabs
    tabs.UseTab()
    closeSettings := (*) => CloseDigSettings(dialog)
    closeButton := dialog.AddButton("w" DIG_SETTINGS_BUTTON_WIDTH " Default", "Close")
    closeButton.OnEvent("Click", (*) => OnSettingsDefault(dialog))
    tabs.GetPos(&tabsX, , &tabsWidth)
    closeButton.Move(tabsX + tabsWidth - DIG_SETTINGS_BUTTON_WIDTH)
    dialog.OnEvent("Close", closeSettings)
    dialog.OnEvent("Escape", closeSettings)
    owner.Opt("+Disabled")
    dialog.Show()
    AddSettingsScroll(dialog)
    fillers := SettingsTabFillers()
    tabs.OnEvent("Change", (*) => OnSettingsTabChanged(dialog, tabs, fillers))
    FillShownSettingsTab(dialog, tabs, fillers)
    FitSettingsScroll(dialog)
}

OnSettingsTabChanged(dialog, tabs, fillers) {
    global g_SettingsTab

    g_SettingsTab := tabs.Text
    ScrollSettingsTo(dialog, 0)
    FillShownSettingsTab(dialog, tabs, fillers)
    FitSettingsScroll(dialog)
}

SettingsTabIndex(name) {
    for tabName in DIG_SETTINGS_TABS {
        if (tabName = name)
            return A_Index
    }
    return 1
}

LoadSettingsTab(saved) {
    global g_SettingsTab

    if (saved.HasOwnProp("settingsTab") && HasName(DIG_SETTINGS_TABS, saved.settingsTab))
        g_SettingsTab := saved.settingsTab
}

; Enter in a field of usernames shows who they are; anywhere else, and a click
; on Close, it closes Settings.
OnSettingsDefault(dialog) {
    field := dialog.FocusedCtrl
    if (field && field.HasOwnProp("isUsernames"))
        ConfirmPlayers(dialog, field)
    else
        CloseDigSettings(dialog)
}

; A tab is filled the first time it is shown, so Settings opens without
; building, and reading Roblox for, the tabs nobody looks at. Critical: a click
; on another tab or on Close during the fill waits for it to end. Drawing waits
; too, as text added to a tab already on screen was left unpainted.
FillShownSettingsTab(dialog, tabs, fillers) {
    name := tabs.Text
    if (!fillers.Has(name))
        return
    fill := fillers[name]
    fillers.Delete(name)
    Critical
    SendMessage(WM_SETREDRAW, false, 0, dialog)
    try {
        tabs.UseTab(name, true)
        fill(dialog)
        tabs.UseTab()
        ThemeControls(dialog)
    } finally {
        SendMessage(WM_SETREDRAW, true, 0, dialog)
        DllCall("RedrawWindow", "Ptr", dialog.Hwnd, "Ptr", 0, "Ptr", 0, "UInt", RDW_REPAINT_ALL)
        Critical("Off")
    }
}

SettingsTabFillers() {
    return Map(
        "Dig", AddDiggingSettings,
        "Guard", AddGuardSettings,
        "Servers", AddServerHopSettings,
        "Items", (dialog) => (AddAutoSellSettings(dialog), AddFavoriteSettings(dialog)),
        "Events", (dialog) => (AddAutoHornSettings(dialog), AddTotemSettings(dialog), AddGearSettings(dialog)),
        "Alerts", AddClipSettings,
        "Discord", (dialog) => (AddDiscordSettings(dialog), AddDiscordBotSettings(dialog)),
        "Display", (dialog) => (AddOverlayLayerSettings(dialog), AddOnScreenSettings(dialog)),
        "Background", AddBackgroundSettings,
        "History", AddHistorySettings,
        "Info", AddInfoSettings
    )
}

; One box per totem, side by side: pick a totem from the hotbar or type its name.
AddTotemSettings(dialog) {
    group := AddSettingsGroup(dialog, NextGroupPosition(), "Auto Totem")
    toggle := dialog.AddCheckbox(FirstGroupRow() " w" DIG_GROUP_INNER_WIDTH (g_AutoTotemOn ? " Checked" : ""), DIG_TOTEMS_TOGGLE_TEXT)
    offered := TotemNamesToOffer()
    boxes := []
    boxWidth := (DIG_GROUP_INNER_WIDTH - DIG_GROUP_INDENT - (TOTEM_MAX - 1) * DIG_COLUMN_GAP) // TOTEM_MAX
    Loop TOTEM_MAX {
        position := (A_Index = 1) ? "xs+" (DIG_GROUP_PADDING + DIG_GROUP_INDENT) " y+6" : "x+" DIG_COLUMN_GAP " yp"
        box := dialog.AddComboBox(position " w" boxWidth " R" DIG_SETTINGS_LIST_ROWS (g_AutoTotemOn ? "" : " Disabled"), offered)
        box.Text := (A_Index <= g_AutoTotems.Length) ? g_AutoTotems[A_Index] : ""
        boxes.Push(box)
    }
    for box in boxes
        box.OnEvent("Change", (*) => OnTotemChanged(boxes))
    toggle.OnEvent("Click", (control, *) => OnAutoTotemClicked(control, boxes))
    FitSettingsGroup(group, dialog.AddText(GroupRow(6) " w" DIG_GROUP_INNER_WIDTH " " ThemeColor("note"), DIG_TOTEMS_TEXT))
}

OnAutoTotemClicked(control, boxes) {
    global g_AutoTotemOn

    g_AutoTotemOn := control.Value = 1
    for box in boxes
        box.Enabled := g_AutoTotemOn
    SaveDigSettings()
    RefreshDigWindow()
}

; The chosen totems and, when Roblox can be read, the totems in the hotbar.
TotemNamesToOffer() {
    offered := g_AutoTotems.Clone()
    for name in HotbarTotemNames() {
        if (!HasName(offered, name))
            offered.Push(name)
    }
    return offered
}

HotbarTotemNames() {
    names := []
    if (!IsRobloxInDig())
        return names
    try {
        AttachForDig()
        hotbar := ReadHotbar()
    } catch {
        return names
    }
    for slot in hotbar {
        if (SubStr(slot.name, -6) = " Totem")
            names.Push(slot.name)
    }
    return names
}

; Read between digs, so it can change while digging.
OnTotemChanged(boxes) {
    global g_AutoTotems

    names := []
    for box in boxes
        names.Push(box.Text)
    g_AutoTotems := CleanTotemChoices(names)
    SaveDigSettings()
}

AddOnScreenSettings(dialog) {
    group := AddSettingsGroup(dialog, NextGroupPosition(), "On screen")
    showcase := dialog.AddCheckbox(FirstGroupRow() " w" DIG_GROUP_INNER_WIDTH (g_Showcase ? " Checked" : ""), DIG_SHOWCASE_TEXT)
    showcase.OnEvent("Click", (control, *) => OnShowcaseClicked(control))
    summary := AddSummarySettings(dialog)
    summary.Move(, , DIG_GROUP_INNER_WIDTH - THEME_ROW_WIDTH)
    FitSettingsGroup(group, AddThemeChoice(dialog))
}

AddInfoSettings(dialog) {
    dialog.AddText("Section w" DIG_SETTINGS_TEXT_WIDTH, DIG_HELP_TEXT)
    zipButton := dialog.AddButton("xs y+12 w" DIG_SETTINGS_BUTTON_WIDTH, "Zip logs")
    zipButton.OnEvent("Click", (*) => ZipLogs())
    dialog.AddText("x+8 yp+5 w" (DIG_SETTINGS_TEXT_WIDTH - DIG_SETTINGS_BUTTON_WIDTH - 8), DIG_ZIP_LOGS_TEXT)
    AddVersionInfo(dialog)
    AddChangelogButton(dialog)
    dialog.AddText("xs y+16 w" DIG_SETTINGS_TEXT_WIDTH " " ThemeColor("note"), DIG_SPANISH_ENDED_TEXT)
}

AddDiggingSettings(dialog) {
    AddClickSettings(dialog)
    AddRarityChoices(dialog)
    AddDigInPlaceSettings(dialog)
    AddMovementSettings(dialog)
}

; Read as a run starts, so it cannot change during one.
AddMovementSettings(dialog) {
    group := AddSettingsGroup(dialog, NextGroupPosition(), "Movement (experimental)")
    box := dialog.AddCheckbox(FirstGroupRow() " w" DIG_GROUP_INNER_WIDTH (g_TurnWithMouse ? " Checked" : "") (DigRun ? " Disabled" : ""), DIG_MOUSE_TURN_TEXT)
    box.OnEvent("Click", (control, *) => OnTurnWithMouseClicked(control))
    human := dialog.AddCheckbox(GroupRow(6) " w" DIG_GROUP_INNER_WIDTH (g_HumanMove ? " Checked" : "") (DigRun ? " Disabled" : ""), HUMAN_MOVE_TEXT)
    human.OnEvent("Click", (control, *) => OnHumanMoveClicked(control))
    FitSettingsGroup(group, AddHumanStyleChoice(dialog))
}

OnTurnWithMouseClicked(control) {
    global g_TurnWithMouse

    g_TurnWithMouse := control.Value = 1
    SaveDigSettings()
    RefreshDigWindow()
}

; A titled box; the first control inside goes at FirstGroupRow(), the others at
; GroupRow(gap). A control inside must not start a Section, or the next box
; would line up with it.
AddSettingsGroup(dialog, position, title) {
    return dialog.AddGroupBox(position " w" DIG_SETTINGS_TEXT_WIDTH " h" DIG_GROUP_TITLE_HEIGHT, title)
}

FirstGroupRow() {
    return "xp+" DIG_GROUP_PADDING " yp+" DIG_GROUP_TITLE_HEIGHT
}

GroupRow(gap) {
    return "xs+" DIG_GROUP_PADDING " y+" gap
}

; Stretches the box down to the last control inside it.
FitSettingsGroup(box, lastControl) {
    box.GetPos(, &boxY)
    lastControl.GetPos(, &lastY, , &lastHeight)
    box.Move(, , , lastY + lastHeight + DIG_GROUP_PADDING - boxY)
}

NextGroupPosition() {
    return "xs y+" (DIG_GROUP_PADDING + DIG_GROUP_GAP)
}

AddClickSettings(dialog) {
    box := AddSettingsGroup(dialog, "Section", "Clicks")
    quickNormal := dialog.AddCheckbox(FirstGroupRow() " w" DIG_GROUP_INNER_WIDTH (g_QuickNormalClick ? " Checked" : ""), DIG_QUICK_NORMAL_TEXT)
    quickNormal.OnEvent("Click", (control, *) => OnQuickNormalClicked(control))
    calibration := dialog.AddCheckbox(GroupRow(6) " w" DIG_GROUP_INNER_WIDTH (g_DigCalibrating ? " Checked" : ""), DIG_CALIBRATION_TEXT)
    calibration.OnEvent("Click", (*) => ToggleDigCalibration())
    FitSettingsGroup(box, AddFastFinishSettings(dialog))
}

; Dig in place is read as a run starts, so it cannot change during one.
AddDigInPlaceSettings(dialog) {
    box := AddSettingsGroup(dialog, NextGroupPosition(), "Dig in place (experimental)")
    inPlace := dialog.AddCheckbox(FirstGroupRow() " w" DIG_GROUP_INNER_WIDTH (g_DigInPlace ? " Checked" : "") (DigRun ? " Disabled" : ""), DIG_IN_PLACE_TEXT)
    skipBox := dialog.AddCheckbox("xp+" DIG_GROUP_INDENT " y+6 w" (DIG_GROUP_INNER_WIDTH - DIG_GROUP_INDENT) (g_SkipBannerRarities ? " Checked" : "") (g_DigInPlace && !DigRun ? "" : " Disabled"), DIG_SKIP_BANNERS_TEXT)
    skipBox.OnEvent("Click", (control, *) => OnSkipBannersClicked(control))
    inPlace.OnEvent("Click", (control, *) => OnDigInPlaceClicked(control, dialog, skipBox))
    FitSettingsGroup(box, dialog.AddText(GroupRow(8) " w" DIG_GROUP_INNER_WIDTH " " ThemeColor("problem"), DIG_IN_PLACE_WARNING))
}

; Returns the last control, the note under the choices.
AddFastFinishSettings(dialog) {
    labels := []
    chosen := 1
    for choice in FAST_FINISH_CHOICES {
        labels.Push(choice.label)
        if (choice.mode = g_FastFinish)
            chosen := A_Index
    }
    dialog.AddText(GroupRow(12) " w" DIG_SETTINGS_LABEL_WIDTH, "Fast finish:")
    fastFinish := dialog.AddDropDownList("x+6 yp-3 w" DIG_GROUP_FIELD_WIDTH " Choose" chosen, labels)
    fastFinish.OnEvent("Change", (control, *) => OnFastFinishChanged(control))
    shovels := ShovelNamesToOffer(g_FastFinishShovel)
    shovels.InsertAt(1, DIG_FAST_FINISH_ANY_SHOVEL)
    dialog.AddText(GroupRow(10) " w" DIG_SETTINGS_LABEL_WIDTH, "With shovel:")
    shovel := dialog.AddDropDownList("x+6 yp-3 w" DIG_GROUP_FIELD_WIDTH " R" DIG_SETTINGS_LIST_ROWS, shovels)
    shovel.Text := (g_FastFinishShovel = "") ? DIG_FAST_FINISH_ANY_SHOVEL : g_FastFinishShovel
    shovel.OnEvent("Change", (control, *) => OnFastFinishShovelChanged(control))
    return dialog.AddText(GroupRow(6) " w" DIG_GROUP_INNER_WIDTH " " ThemeColor("note"), Format(DIG_FAST_FINISH_TEXT, DIG_FAST_FINISH_DEPTH))
}

; Shows the ZIP in Explorer, ready to drag into a chat. The saved offsets go
; with the logs: an offset that reads wrong on one PC is in that copy. The
; background session's logs go in a background folder inside it.
ZipLogs() {
    if (!FileExist(DIG_LOG_DIR "\*") && !FileExist(BACKGROUND_LOG_DIR "\*")) {
        ShowDigProblem("There are no logs yet.")
        return
    }
    ShowDigStatus("Zipping the logs...")
    zipPath := DIG_SHARE_DIR "\logs-" FormatTime(, "yyyyMMdd-HHmmss") ".zip"
    try {
        DirCreate(DIG_SHARE_DIR)
        zipped := RunPowerShell(ZipLogsCommand(zipPath)) = 0
    } catch as err {
        ShowDigProblem(Format("Could not zip the logs: {}", err.Message))
        return
    }
    if (!zipped) {
        ShowDigProblem("Could not zip the logs.")
        return
    }
    ShowDigStatus("Logs zipped.")
    Run('explorer.exe /select,"' zipPath '"')
}

; The background logs are copied to a folder named background first, so the
; ZIP keeps them apart from this session's logs of the same name.
ZipLogsCommand(zipPath) {
    return Format("$items = @(Get-ChildItem -LiteralPath {1} -File -ErrorAction SilentlyContinue) + @(Get-Item -LiteralPath {2} -ErrorAction SilentlyContinue); "
        . "$stage = Join-Path $env:TEMP ('dig-macro-zip-' + $PID); "
        . "if (Test-Path -LiteralPath {3}) { $copy = Join-Path $stage 'background'; New-Item -ItemType Directory -Force $copy | Out-Null; "
        . "Get-ChildItem -LiteralPath {3} -File | Copy-Item -Destination $copy; $items += Get-Item -LiteralPath $copy }; "
        . "$items | Compress-Archive -DestinationPath {4}; $zipped = $?; "
        . "Remove-Item -LiteralPath $stage -Recurse -Force -ErrorAction SilentlyContinue; if (-not $zipped) { exit 1 }"
        , QuoteForPowerShell(DIG_LOG_DIR), QuoteForPowerShell(OFFSETS_PATH), QuoteForPowerShell(BACKGROUND_LOG_DIR), QuoteForPowerShell(zipPath))
}

CloseDigSettings(dialog) {
    g_DigWindow.gui.Opt("-Disabled")
    dialog.Destroy()
    SaveDigSettings()
    RestartBotIfChanged()
    RefreshDigWindow()
    if (DigRun)
        FocusRoblox()
}

OnShowcaseClicked(control) {
    if (control.Value)
        StartShowcase()
    else
        StopShowcase()
    SaveDigSettings()
}

; Ticking Passive starts a passive run at once; unticking it stops the run.
OnPassiveClicked(control) {
    if (DigRun) {
        StopDigMacro()
        return
    }
    if (!FocusRoblox() || !StartPassiveDig())
        control.Value := 0
}

; Skipping Divine and Prismatic digs only applies while digging in place.
OnDigInPlaceClicked(control, dialog, skipBox) {
    global g_DigInPlace

    g_DigInPlace := control.Value = 1
    skipBox.Enabled := g_DigInPlace
    SaveDigSettings()
    RefreshDigWindow()
    if (g_DigInPlace)
        OfferPlayerGuard(dialog)
}

OnSkipBannersClicked(control) {
    global g_SkipBannerRarities

    g_SkipBannerRarities := control.Value = 1
    SaveDigSettings()
    RefreshDigWindow()
}

OnQuickNormalClicked(control) {
    global g_QuickNormalClick

    g_QuickNormalClick := control.Value = 1
    SaveDigSettings()
}

OnFastFinishChanged(control) {
    global g_FastFinish

    g_FastFinish := FAST_FINISH_CHOICES[control.Value].mode
    SaveDigSettings()
}

OnFastFinishShovelChanged(control) {
    global g_FastFinishShovel

    g_FastFinishShovel := (control.Value = 1) ? "" : control.Text
    SaveDigSettings()
}

; Saved as 1 before it had modes; that was clicking anywhere.
ReadSavedFastFinish(saved) {
    if (!saved.HasOwnProp("fastFinish"))
        return FAST_FINISH_OFF
    if (saved.fastFinish = 1)
        return FAST_FINISH_ANYWHERE
    for choice in FAST_FINISH_CHOICES {
        if (choice.mode = saved.fastFinish)
            return choice.mode
    }
    return FAST_FINISH_OFF
}

AddRarityChoices(dialog) {
    box := AddSettingsGroup(dialog, NextGroupPosition(), "Rarity filter")
    dialog.AddText(FirstGroupRow() " w" DIG_GROUP_INNER_WIDTH, DIG_RARITIES_TEXT)
    AddRarityBoxes(dialog, g_WantedRarities, SetWantedRarities)
    FitSettingsGroup(box, AddSkipWhileChoice(dialog))
}

; One row of the rarities that have a cutscene, those in chosen ticked.
; Each click hands onChange the ticked names.
AddRarityBoxes(dialog, chosen, onChange) {
    AddNameBoxes(dialog, DIG_CUTSCENE_RARITIES, { chosen: chosen, onChange: onChange, columns: DIG_CUTSCENE_RARITIES.Length })
}

; A box for each of names, choice.columns to a row, those in choice.chosen
; ticked. Each click hands choice.onChange the ticked names. Returns the boxes.
AddNameBoxes(dialog, names, choice) {
    width := (DIG_GROUP_INNER_WIDTH - (choice.columns - 1) * DIG_COLUMN_GAP) // choice.columns
    boxes := []
    for name in names {
        position := Mod(A_Index - 1, choice.columns) ? "x+" DIG_COLUMN_GAP " yp" : GroupRow(4)
        boxes.Push(dialog.AddCheckbox(position " w" width (HasName(choice.chosen, name) ? " Checked" : ""), name))
    }
    ; Called through a local: choice.onChange(...) would pass choice as a first argument.
    onChange := choice.onChange
    for box in boxes
        box.OnEvent("Click", (*) => onChange(TickedNames(boxes, names)))
    return boxes
}

TickedNames(boxes, names) {
    ticked := []
    for box in boxes {
        if (box.Value)
            ticked.Push(names[A_Index])
    }
    return ticked
}

; Always, or one of the weathers and events. Returns the list.
AddSkipWhileChoice(dialog) {
    labels := ["Always"]
    chosen := 1
    for condition in WORLD_CONDITIONS {
        labels.Push(condition.label)
        if (condition.name = g_SkipWhile)
            chosen := A_Index + 1
    }
    dialog.AddText(GroupRow(12) " w" DIG_SETTINGS_LABEL_WIDTH, DIG_SKIP_WHILE_TEXT)
    skipWhile := dialog.AddDropDownList("x+6 yp-3 w" DIG_GROUP_FIELD_WIDTH " Choose" chosen, labels)
    skipWhile.OnEvent("Change", (control, *) => OnSkipWhileChanged(control))
    return skipWhile
}

; Read as each dig opens, so it can change while digging.
OnSkipWhileChanged(control) {
    global g_SkipWhile

    g_SkipWhile := (control.Value > 1) ? WORLD_CONDITIONS[control.Value - 1].name : ""
    SaveDigSettings()
}

; Read on every dig, so it can change while digging.
SetWantedRarities(rarities) {
    global g_WantedRarities

    g_WantedRarities := rarities
    SaveDigSettings()
}

; The list saved under key, keeping only names the game has a cutscene for.
ReadSavedRarities(saved, key) {
    kept := []
    if (!saved.HasOwnProp(key) || !(saved.%key% is Array))
        return kept
    for name in DIG_CUTSCENE_RARITIES {
        if (HasName(saved.%key%, name))
            kept.Push(name)
    }
    return kept
}

; On the first start that finds no DIG_DATA_DIR, an earlier version's settings
; and logs are copied there; they stay in place so that version still has them.
CopyLegacyUserFiles() {
    if (DIG_DATA_DIR = DIG_ROOT_DIR || DirExist(DIG_DATA_DIR))
        return
    try {
        DirCreate(DIG_DATA_DIR)
        for name in LEGACY_USER_DIRS {
            if (DirExist(DIG_ROOT_DIR "\" name))
                DirCopy(DIG_ROOT_DIR "\" name, DIG_DATA_DIR "\" name)
        }
    } catch as err {
        MsgBox(Format("Could not copy your settings and logs to {}: {}", DIG_DATA_DIR, err.Message), "DIG Macro", "Icon! " DIG_MSGBOX_OPTIONS)
    }
}

LoadDigSettings() {
    global g_AutoSellAt, g_DigWindowPos, g_ChiselBudget, g_AutoHorn, g_AutoHornCombo, g_HornSkipStorms, g_FastFinish, g_FastFinishShovel, g_DigInPlace, g_TurnWithMouse, g_SkipBannerRarities, g_QuickNormalClick, g_WantedRarities, g_SkipWhile, g_AutoTotems, g_AutoTotemOn, g_DiscordWebhook, g_DiscordReportMinutes

    if (!FileExist(SETTINGS_FILE))
        return
    try {
        saved := JSON.parse(FileRead(SETTINGS_FILE, "UTF-8"), false, false)
    } catch {
        return
    }
    if (saved.HasOwnProp("autoSellAt") && (saved.autoSellAt = AUTO_SELL_FULL || IsInteger(saved.autoSellAt)))
        g_AutoSellAt := saved.autoSellAt
    if (saved.HasOwnProp("windowX") && saved.HasOwnProp("windowY") && IsOnAnyMonitor(saved.windowX, saved.windowY))
        g_DigWindowPos := { x: saved.windowX, y: saved.windowY }
    if (saved.HasOwnProp("chiselBudget") && IsInteger(saved.chiselBudget) && saved.chiselBudget > 0)
        g_ChiselBudget := saved.chiselBudget
    if (saved.HasOwnProp("autoHorn"))
        g_AutoHorn := ReadSavedHornGoal(saved.autoHorn)
    if (saved.HasOwnProp("autoHornCombo") && IsComboFor(g_AutoHorn, saved.autoHornCombo))
        g_AutoHornCombo := saved.autoHornCombo
    g_HornSkipStorms := saved.HasOwnProp("hornSkipStorms") && saved.hornSkipStorms = 1
    g_FastFinish := ReadSavedFastFinish(saved)
    if (saved.HasOwnProp("fastFinishShovel"))
        g_FastFinishShovel := Trim(String(saved.fastFinishShovel))
    g_DigInPlace := saved.HasOwnProp("digInPlace") && saved.digInPlace = 1
    g_TurnWithMouse := saved.HasOwnProp("turnWithMouse") && saved.turnWithMouse = 1
    LoadHumanMoveSettings(saved)
    LoadHumanStyleSettings(saved)
    g_SkipBannerRarities := saved.HasOwnProp("skipBannerRarities") && saved.skipBannerRarities = 1
    g_QuickNormalClick := saved.HasOwnProp("quickNormalClick") && saved.quickNormalClick = 1
    LoadPlayerGuardSettings(saved)
    LoadServerGuardSettings(saved)
    LoadWatcherGuardSettings(saved)
    LoadFollowerGuardSettings(saved)
    LoadStaffGuardSettings(saved)
    LoadChatGuardSettings(saved)
    LoadBlockHopSettings(saved)
    LoadServerHopSettings(saved)
    LoadSummarySettings(saved)
    LoadOverlayLayerSettings(saved)
    LoadSellMethodSettings(saved)
    LoadClipSettings(saved)
    LoadFavoriteSettings(saved)
    LoadBackgroundSettings(saved)
    g_WantedRarities := ReadSavedRarities(saved, "rarities")
    if (saved.HasOwnProp("skipWhile") && IsKnownCondition(saved.skipWhile))
        g_SkipWhile := saved.skipWhile
    if (saved.HasOwnProp("autoTotems") && saved.autoTotems is Array)
        g_AutoTotems := CleanTotemChoices(saved.autoTotems)
    if (saved.HasOwnProp("autoTotemOn"))
        g_AutoTotemOn := saved.autoTotemOn = 1
    LoadGearSettings(saved)
    LoadChangelogSettings(saved)
    LoadDiscordSettings(saved)
    LoadDiscordBotSettings(saved)
    LoadSettingsTab(saved)
    LoadGuardSection(saved)
    LoadThemeSettings(saved)
    if (saved.HasOwnProp("showcase") && saved.showcase = 1)
        StartShowcase()
}

SaveDigSettings() {
    global g_DigWindowPos

    if (g_DigWindow && WinExist(g_DigWindow.gui) && !IsDigWindowMinimized()) {
        WinGetPos(&windowX, &windowY, , , g_DigWindow.gui)
        g_DigWindowPos := { x: windowX, y: windowY }
    }
    SplitPath(SETTINGS_FILE, , &settingsDir)
    DirCreate(settingsDir)
    settingsFile := FileOpen(SETTINGS_FILE, "w", "UTF-8")
    settingsFile.Write(JSON.stringify({
        autoSellAt: g_AutoSellAt, sellMethod: g_SellMethod,autoHorn: g_AutoHorn, autoHornCombo: g_AutoHornCombo, hornSkipStorms: g_HornSkipStorms ? 1 : 0, chiselBudget: g_ChiselBudget, showcase: g_Showcase ? 1 : 0, fastFinish: g_FastFinish, fastFinishShovel: g_FastFinishShovel, digInPlace: g_DigInPlace ? 1 : 0, turnWithMouse: g_TurnWithMouse ? 1 : 0, humanMove: g_HumanMove ? 1 : 0, humanStyle: g_HumanStyle, skipBannerRarities: g_SkipBannerRarities ? 1 : 0, quickNormalClick: g_QuickNormalClick ? 1 : 0, playerGuard: g_PlayerGuard ? 1 : 0, playerGuardFilter: g_PlayerGuardFilter, playerGuardLook: g_PlayerGuardLook ? 1 : 0, guardsOff: g_GuardsOff ? 1 : 0, friendGuard: g_FriendGuard ? 1 : 0, friendFilter: g_FriendFilter, watchedPlayers: g_WatchedPlayers, serverGuardAction: g_ServerGuardAction, watcherGuard: g_WatcherGuard ? 1 : 0, watcherMinutes: g_WatcherMinutes, followerGuard: g_FollowerGuard ? 1 : 0, staffGuard: g_StaffGuard ? 1 : 0, chatGuard: g_ChatGuard ? 1 : 0, chatWords: g_ChatWords, blockHop: g_BlockHop, serverHopMinutes: g_ServerHopMinutes, serverHopTarget: g_ServerHopTarget, summaryWindow: g_SummaryWindow ? 1 : 0, overlayLayers: g_OverlayLayers, overlayOffAtStart: g_OverlayOffAtStart ? 1 : 0, changelogSeen: g_ChangelogSeen,
        rarities: g_WantedRarities, clipRarities: g_ClipRarities, favoriteRarities: g_FavoriteRarities, favoriteMutations: g_FavoriteMutations, favoriteShiny: g_FavoriteShiny ? 1 : 0, favoriteAncient: g_FavoriteAncient ? 1 : 0, clipHotkey: g_ClipHotkey, clipOnProblem: g_ClipOnProblem ? 1 : 0, backgroundDeclinedVersion: g_BackgroundDeclinedVersion, backgroundControl: g_BackgroundControl ? 1 : 0, backgroundAutoStart: g_BackgroundAutoStart ? 1 : 0, privateServerLink: g_PrivateServerLink, skipWhile: g_SkipWhile, autoTotems: g_AutoTotems, autoTotemOn: g_AutoTotemOn ? 1 : 0,
        gearWhile: g_GearWhile, gearShovel: g_GearShovel, gearLoadout: g_GearLoadout, gearBefore: g_GearBefore,
        discordWebhook: g_DiscordWebhook, discordBotToken: g_DiscordBotToken, discordBotChannel: g_DiscordBotChannel, discordReportMinutes: g_DiscordReportMinutes, discordNotify: g_DiscordNotify, discordRarities: g_DiscordRarities, settingsTab: g_SettingsTab, guardSection: g_GuardSection, theme: g_ThemeChoice, windowX: g_DigWindowPos.x, windowY: g_DigWindowPos.y
    }))
    settingsFile.Close()
}

; A saved position from a monitor that is no longer connected would put the
; window out of reach.
IsOnAnyMonitor(x, y) {
    if (!IsInteger(x) || !IsInteger(y))
        return false
    Loop MonitorGetCount() {
        MonitorGetWorkArea(A_Index, &left, &top, &right, &bottom)
        if (x >= left && x < right && y >= top && y < bottom)
            return true
    }
    return false
}

; The overlay's lines of text (holes nearby, the area, the next spot) go in the
; window instead of over the game.
PutOverlayLinesInWindow(lines) {
    if (!g_DigWindow)
        return
    text := ""
    for line in lines
        text .= (A_Index > 1 ? "`n" : "") line
    SetShownText(g_DigWindow.controls.dig.overlayInfo, text)
}

ShowOverlayPanel(controls, visible) {
    if (g_DigWindow.shown.Get("overlayPanel", false) != visible) {
        g_DigWindow.shown["overlayPanel"] := visible
        controls.overlayInfo.Visible := visible
    }
}

IsMouseOverDigWindow() {
    MouseGetPos(, , &windowUnderMouse)
    return g_DigWindow && windowUnderMouse = g_DigWindow.gui.Hwnd
}
