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

; The dark theme draws every window of the macro like the light one, in dark
; colours. Windows darkens title bars, fields, scroll bars and menus when asked;
; tabs, group boxes and buttons it leaves light, so they are drawn here.
global THEME_LIGHT := "light"
global THEME_DARK := "dark"
; g_Theme is what this run draws with; a new choice applies from the next start.
global g_Theme := THEME_LIGHT
global g_ThemeChoice := THEME_LIGHT
global THEME_LABELS := Map(THEME_LIGHT, "Light", THEME_DARK, "Dark")
global THEME_LABEL_WIDTH := 50
global THEME_FIELD_WIDTH := 100
global THEME_GAP := 6
; The theme sits at the end of the row before it.
global THEME_ROW_WIDTH := THEME_LABEL_WIDTH + THEME_FIELD_WIDTH + 2 * THEME_GAP
global THEME_RESTART_TEXT := "Restart now to apply the theme?"
global THEME_NOTE_TEXT := "The theme applies on the next start."
global THEME_COLORS := Map(
    THEME_LIGHT, { text: "cDefault", note: "cGray", problem: "cB00000", running: "c107C10", accent: "c0067C0" },
    THEME_DARK, { text: "cFFFFFF", note: "c9D9D9D", problem: "cFF6B6B", running: "c6CCB5F", accent: "c4CC2FF" })
global DARK_WINDOW := 0x202020
global DARK_PAGE := 0x2B2B2B
global DARK_FIELD := 0x1C1C1C
global DARK_LINE := 0x4A4A4A
global DARK_TAB := 0x262626
global DARK_TEXT := 0xFFFFFF
global DARK_TEXT_DISABLED := 0x787878
global DARK_ACCENT := 0x4CC2FF
global DARK_BUTTON := 0x2D2D2D
global DARK_BUTTON_HOT := 0x383838
global DARK_BUTTON_PRESSED := 0x252525
global DARK_BUTTON_CHOSEN := 0x3A3A3A
global DARK_BUTTON_DISABLED := 0x2A2A2A
global DARK_BUTTON_BORDER := 0x555555
global DARK_BUTTON_ROUNDING := 6
global COLOR_3DFACE := 15
; uxtheme exports these by ordinal only.
global UXTHEME_SET_APP_MODE := 135
global UXTHEME_FLUSH_MENUS := 136
global UXTHEME_ALLOW_DARK_WINDOW := 133
global APP_MODE_FORCE_DARK := 2
global DWMWA_USE_IMMERSIVE_DARK_MODE := 20
global WM_PAINT := 0x0F
global WM_ERASEBKGND := 0x14
global WM_NCPAINT := 0x85
global WM_CTLCOLORLISTBOX := 0x134
global TCM_GETITEMRECT := 0x130A
global TCM_GETCURSEL := 0x130B
global TCM_GETITEMCOUNT := 0x1304
global TCM_GETITEM := 0x133C
global TCIF_TEXT := 1
global LVM_GETHEADER := 0x101F
global LM_SETITEM := 0x702
global LITEM_SIZE := 16 + 2 * (48 + 2083)
global LIF_INDEX_AND_STATE := 3
global LIS_DEFAULTCOLORS := 0x10
global SS_TYPE_MASK := 0x1F
global SS_ETCHEDHORZ := 0x10
global DT_TAB_LABEL := 0x25
global DT_GROUP_LABEL := 0x20
global DT_HIDEPREFIX := 0x100000
global UISF_HIDEACCEL := 0x2
global SUBCLASS_TABS := 1
global SUBCLASS_GROUP := 2
global SUBCLASS_FIELD_BORDER := 3
global SUBCLASS_BUTTON := 4
global SUBCLASS_LINE := 5
global SUBCLASS_LIST := 6
global SUBCLASS_CHECKBOX := 7
global SUBCLASS_MESSAGE_BOX := 8
global OWN_PAINTED := Map(SUBCLASS_TABS, true, SUBCLASS_GROUP, true, SUBCLASS_BUTTON, true, SUBCLASS_LINE, true, SUBCLASS_CHECKBOX, true, SUBCLASS_MESSAGE_BOX, true)
global WM_NOTIFY := 0x4E
global NM_CUSTOMDRAW := -12
global CDDS_PREPAINT := 0x1
global CDDS_ITEMPREPAINT := 0x10001
global CDRF_NOTIFYITEMDRAW := 0x20
global BM_GETSTATE := 0xF2
global BST_CHECKED := 0x1
global BST_PUSHED := 0x4
global BST_HOT := 0x200
global BS_TYPE_MASK := 0xF
global BS_DEFPUSHBUTTON := 0x1
global BS_PUSHLIKE := 0x1000
; A button is drawn here, so whatever can change how it looks redraws it:
; state, check, style, focus, enable, text, the mouse moving on or off.
global BUTTON_REDRAW_MESSAGES := Map(0xF1, true, 0xF3, true, 0xF4, true, 0x07, true, 0x08, true, 0x0A, true, 0x0C, true, 0x128, true, 0x200, true, 0x2A3, true)
; These change the look without changing the button's state.
global ALWAYS_REDRAWN := Map(0x0A, true, 0x0C, true, 0x128, true, 0xF4, true)
global DRAWN_BUTTONS := Map(SUBCLASS_BUTTON, true, SUBCLASS_CHECKBOX, true)
global RDW_INVALIDATE_NOW := 0x101
global GWL_STYLE := -16
global WS_VISIBLE := 0x10000000
global g_PaintControl := CallbackCreate(PaintControl, , 6)
DllCall("uxtheme\BufferedPaintInit")
global g_DarkFieldBrush := 0
global g_DarkPageBrush := 0
; Message boxes are Windows' own windows, so they are darkened as each comes up.
global WH_CBT := 5
global HCBT_ACTIVATE := 5
global MESSAGE_BOX_TEXT_ID := 0xFFFF
global MESSAGE_BOX_COLOR_MESSAGES := Map(0x136, true, 0x138, true)
global GW_CHILD := 5
global GW_HWNDNEXT := 2
global g_MessageBoxHook := 0
; The script's variables are gone while its windows close at exit, so the
; drawing is taken off every control first.
global g_Painted := Map()
OnExit((*) => StopPainting())

; Every window of the macro is one of these, so it is themed when it is made
; and its controls when it is shown.
class DigGui extends Gui {
    themed := Map()

    __New(options := "", title := A_ScriptName) {
        super.__New(options, title)
        SetTitleBarIcon(this)
        if (g_Theme = THEME_DARK)
            DarkenWindow(this)
    }

    Show(options := "") {
        ThemeControls(this)
        super.Show(options)
    }
}

ThemeColor(name) => THEME_COLORS[g_Theme].%name%

; The colour behind controls, for GDI+ drawings over the window.
WindowBackgroundArgb() {
    if (g_Theme = THEME_DARK)
        return 0xFF000000 | DARK_WINDOW
    bgr := DllCall("GetSysColor", "Int", COLOR_3DFACE, "UInt")
    return 0xFF000000 | ((bgr & 0xFF) << 16) | (bgr & 0xFF00) | ((bgr >> 16) & 0xFF)
}

AccentArgb() => 0xFF000000 | Integer("0x" SubStr(ThemeColor("accent"), 2))

LoadThemeSettings(saved) {
    global g_Theme, g_ThemeChoice

    if (!saved.HasOwnProp("theme") || saved.theme != THEME_DARK)
        return
    g_Theme := THEME_DARK
    g_ThemeChoice := THEME_DARK
    StartDarkMode()
}

StartDarkMode() {
    global g_DarkFieldBrush, g_DarkPageBrush, g_MessageBoxHook

    uxtheme := DllCall("LoadLibrary", "Str", "uxtheme", "Ptr")
    DllCall(DllCall("GetProcAddress", "Ptr", uxtheme, "Ptr", UXTHEME_SET_APP_MODE, "Ptr"), "Int", APP_MODE_FORCE_DARK)
    DllCall(DllCall("GetProcAddress", "Ptr", uxtheme, "Ptr", UXTHEME_FLUSH_MENUS, "Ptr"))
    g_DarkFieldBrush := DllCall("CreateSolidBrush", "UInt", Bgr(DARK_FIELD), "Ptr")
    OnMessage(WM_CTLCOLORLISTBOX, ColorDarkDropDown)
    g_DarkPageBrush := DllCall("CreateSolidBrush", "UInt", Bgr(DARK_PAGE), "Ptr")
    thread := DllCall("GetCurrentThreadId", "UInt")
    g_MessageBoxHook := DllCall("SetWindowsHookEx", "Int", WH_CBT, "Ptr", CallbackCreate(DarkenMessageBoxes, , 3), "Ptr", 0, "UInt", thread, "Ptr")
    OnExit((*) => StopDarkeningMessageBoxes())
}

DarkenWindow(window) {
    window.BackColor := HexColor(DARK_WINDOW)
    window.SetFont("c" HexColor(DARK_TEXT))
    DllCall("dwmapi\DwmSetWindowAttribute", "Ptr", window.Hwnd, "Int", DWMWA_USE_IMMERSIVE_DARK_MODE, "Int*", 1, "Int", 4)
    uxtheme := DllCall("GetModuleHandle", "Str", "uxtheme", "Ptr")
    DllCall(DllCall("GetProcAddress", "Ptr", uxtheme, "Ptr", UXTHEME_ALLOW_DARK_WINDOW, "Ptr"), "Ptr", window.Hwnd, "Int", true)
}

; Controls added after the window is shown, as Settings does for each tab,
; are themed by calling this again; a control is themed once. Check boxes are
; drawn here in both themes: Windows stretches its small check box image.
ThemeControls(window) {
    for hwnd, control in window {
        if (window.themed.Has(hwnd))
            continue
        window.themed[hwnd] := true
        if (control.Type = "Checkbox")
            DrawOwnCheckbox(control)
        else if (g_Theme = THEME_DARK)
            DarkenControl(window, control)
    }
}

DarkenControl(window, control) {
    switch control.Type {
        case "Tab3":
            control.Opt("Background" HexColor(DARK_PAGE))
            Subclass(control.Hwnd, SUBCLASS_TABS, 0)
        case "GroupBox":
            Subclass(control.Hwnd, SUBCLASS_GROUP, BackgroundBehind(window, control))
        case "Edit", "ListBox":
            control.Opt("Background" HexColor(DARK_FIELD))
            SetControlTheme(control.Hwnd, "DarkMode_Explorer")
            Subclass(control.Hwnd, SUBCLASS_FIELD_BORDER, 0)
        case "DDL", "ComboBox":
            control.Opt("Background" HexColor(DARK_FIELD))
            SetControlTheme(control.Hwnd, "DarkMode_CFD")
        case "ListView":
            control.Opt("Background" HexColor(DARK_FIELD))
            SetControlTheme(control.Hwnd, "DarkMode_Explorer")
            SetControlTheme(SendMessage(LVM_GETHEADER, 0, 0, control), "DarkMode_ItemsView")
            Subclass(control.Hwnd, SUBCLASS_LIST, 0)
        case "Button":
            DarkenButton(window, control)
        case "Radio":
            DarkenRadio(window, control)
        case "Text":
            DarkenLine(control)
        case "Link":
            UseTextColorForLinks(control)
        case "Pic":
            return
        default:
            SetControlTheme(control.Hwnd, "DarkMode_Explorer")
    }
}

DarkenButton(window, control) {
    SetControlTheme(control.Hwnd, "DarkMode_Explorer")
    Subclass(control.Hwnd, SUBCLASS_BUTTON, BackgroundBehind(window, control))
}

; A radio drawn as a button, as the main window's modes are, is drawn like one.
DarkenRadio(window, control) {
    if (ControlGetStyle(control) & BS_PUSHLIKE)
        DarkenButton(window, control)
    else
        SetControlTheme(control.Hwnd, "DarkMode_Explorer")
}

; A line drawn etched would show white on dark, so it is a plain fill instead.
DarkenLine(control) {
    if ((ControlGetStyle(control) & SS_TYPE_MASK) = SS_ETCHEDHORZ)
        Subclass(control.Hwnd, SUBCLASS_LINE, 0)
}

BackgroundBehind(window, control) {
    parent := DllCall("GetParent", "Ptr", control.Hwnd, "Ptr")
    return parent = window.Hwnd ? DARK_WINDOW : DARK_PAGE
}

; A link keeps its own dark blue, unreadable on dark; it takes the text colour instead.
UseTextColorForLinks(link) {
    item := Buffer(LITEM_SIZE, 0)
    NumPut("UInt", LIF_INDEX_AND_STATE, item, 0)
    NumPut("UInt", LIS_DEFAULTCOLORS, "UInt", LIS_DEFAULTCOLORS, item, 8)
    index := 0
    loop {
        NumPut("Int", index, item, 4)
        if !SendMessage(LM_SETITEM, 0, item.Ptr, link)
            return
        index++
    }
}

SetControlTheme(hwnd, name) => DllCall("uxtheme\SetWindowTheme", "Ptr", hwnd, "Str", name, "Ptr", 0)

Subclass(hwnd, kind, background) {
    g_Painted[hwnd] := kind
    DllCall("comctl32\SetWindowSubclass", "Ptr", hwnd, "Ptr", g_PaintControl, "UPtr", kind, "UPtr", background)
}

StopPainting() {
    for hwnd, kind in g_Painted
        DllCall("comctl32\RemoveWindowSubclass", "Ptr", hwnd, "Ptr", g_PaintControl, "UPtr", kind)
}

ThemeToolTip(hwnd) {
    if (g_Theme = THEME_DARK && hwnd)
        SetControlTheme(hwnd, "DarkMode_Explorer")
}

ColorDarkDropDown(wParam, *) {
    DllCall("SetTextColor", "Ptr", wParam, "UInt", Bgr(DARK_TEXT))
    DllCall("SetBkColor", "Ptr", wParam, "UInt", Bgr(DARK_FIELD))
    return g_DarkFieldBrush
}

PaintControl(hwnd, msg, wParam, lParam, kind, background) {
    if (OWN_PAINTED.Has(kind) && msg = WM_PAINT) {
        PaintOwnControl(hwnd, kind, background)
        return 0
    }
    if (OWN_PAINTED.Has(kind) && msg = WM_ERASEBKGND)
        return 1
    if (kind = SUBCLASS_MESSAGE_BOX && MESSAGE_BOX_COLOR_MESSAGES.Has(msg))
        return ColorMessageBoxText(wParam)
    if (kind = SUBCLASS_LINE && msg = WM_NCPAINT)
        return PaintLine(hwnd)
    if (kind = SUBCLASS_LIST && msg = WM_NOTIFY && IsHeaderDraw(hwnd, lParam))
        return LightenHeaderText(lParam)
    if (DRAWN_BUTTONS.Has(kind) && BUTTON_REDRAW_MESSAGES.Has(msg) && IsShownControl(hwnd))
        return KeepButtonFromDrawing(hwnd, msg, wParam, lParam)
    result := DllCall("comctl32\DefSubclassProc", "Ptr", hwnd, "UInt", msg, "Ptr", wParam, "Ptr", lParam, "Ptr")
    if (kind = SUBCLASS_FIELD_BORDER && msg = WM_NCPAINT)
        PaintFieldBorder(hwnd)
    return result
}

; A button draws its own look straight to the screen when its state changes,
; which flashed between the frames drawn here. It is stopped from drawing while
; Windows handles the message, then drawn here once if its look changed.
KeepButtonFromDrawing(hwnd, msg, wParam, lParam) {
    before := ButtonLookKey(hwnd)
    DllCall("SendMessage", "Ptr", hwnd, "UInt", WM_SETREDRAW, "Ptr", false, "Ptr", 0)
    result := DllCall("comctl32\DefSubclassProc", "Ptr", hwnd, "UInt", msg, "Ptr", wParam, "Ptr", lParam, "Ptr")
    DllCall("SendMessage", "Ptr", hwnd, "UInt", WM_SETREDRAW, "Ptr", true, "Ptr", 0)
    if (ButtonLookKey(hwnd) != before || ALWAYS_REDRAWN.Has(msg))
        DllCall("RedrawWindow", "Ptr", hwnd, "Ptr", 0, "Ptr", 0, "UInt", RDW_INVALIDATE_NOW)
    return result
}

; Like Windows, a button underlines its access key only once Alt is pressed.
AccessKeyFormat(hwnd) => SendMessage(WM_QUERYUISTATE, 0, 0, hwnd) & UISF_HIDEACCEL ? DT_HIDEPREFIX : 0

ButtonLookKey(hwnd) => SendMessage(BM_GETSTATE, 0, 0, hwnd) | DllCall("IsWindowEnabled", "Ptr", hwnd) << 16

; Turning drawing back on also shows a control, so a hidden one is left alone.
IsShownControl(hwnd) => DllCall("GetWindowLong", "Ptr", hwnd, "Int", GWL_STYLE) & WS_VISIBLE

; Drawn off screen and copied in one go, so a control is never seen half drawn.
; A group box is see-through and draws straight on the window.
PaintOwnControl(hwnd, kind, background) {
    paint := Buffer(A_PtrSize = 8 ? 72 : 64, 0)
    screen := DllCall("BeginPaint", "Ptr", hwnd, "Ptr", paint, "Ptr")
    buffered := 0
    if (kind != SUBCLASS_GROUP)
        buffered := DllCall("uxtheme\BeginBufferedPaint", "Ptr", screen, "Ptr", RectBuffer(ClientBox(hwnd)), "Int", 0, "Ptr", 0, "Ptr*", &offScreen := 0, "Ptr")
    DrawOwnControl(hwnd, buffered ? offScreen : screen, kind, background)
    if (buffered)
        DllCall("uxtheme\EndBufferedPaint", "Ptr", buffered, "Int", true)
    DllCall("EndPaint", "Ptr", hwnd, "Ptr", paint)
}

DrawOwnControl(hwnd, dc, kind, background) {
    switch kind {
        case SUBCLASS_TABS: PaintTabs(hwnd, dc)
        case SUBCLASS_GROUP: PaintGroupBox(hwnd, dc, background)
        case SUBCLASS_BUTTON: PaintButton(hwnd, dc, background)
        case SUBCLASS_CHECKBOX: PaintCheckbox(hwnd, dc)
        case SUBCLASS_LINE: PaintLine(hwnd)
        case SUBCLASS_MESSAGE_BOX: PaintMessageBox(hwnd, dc)
    }
}

; The dark header draws its titles too dim, so they are drawn in the text colour.
IsHeaderDraw(hwnd, notice) {
    from := NumGet(notice, 0, "Ptr")
    code := NumGet(notice, 2 * A_PtrSize, "Int")
    return code = NM_CUSTOMDRAW && from = SendMessage(LVM_GETHEADER, 0, 0, hwnd)
}

LightenHeaderText(notice) {
    stage := NumGet(notice, 3 * A_PtrSize, "UInt")
    if (stage = CDDS_PREPAINT)
        return CDRF_NOTIFYITEMDRAW
    if (stage = CDDS_ITEMPREPAINT)
        DllCall("SetTextColor", "Ptr", NumGet(notice, 4 * A_PtrSize, "Ptr"), "UInt", Bgr(DARK_TEXT))
    return 0
}

; An etched line draws its edge outside its client area, so the whole control
; is filled.
PaintLine(hwnd) {
    box := WindowBox(hwnd)
    dc := DllCall("GetWindowDC", "Ptr", hwnd, "Ptr")
    FillBox(dc, box, DARK_LINE)
    DllCall("ReleaseDC", "Ptr", hwnd, "Ptr", dc)
    return 0
}

; The client edge is two pixels: a line outside, the field's colour inside.
PaintFieldBorder(hwnd) {
    box := WindowBox(hwnd)
    dc := DllCall("GetWindowDC", "Ptr", hwnd, "Ptr")
    FrameBox(dc, box, DARK_LINE)
    FrameBox(dc, [1, 1, box[3] - 1, box[4] - 1], DARK_FIELD)
    DllCall("ReleaseDC", "Ptr", hwnd, "Ptr", dc)
}

PaintButton(hwnd, dc, background) {
    box := ClientBox(hwnd)
    look := ButtonLook(hwnd)
    FillBox(dc, box, background)
    brush := DllCall("CreateSolidBrush", "UInt", Bgr(look.fill), "Ptr")
    pen := DllCall("CreatePen", "Int", 0, "Int", 1, "UInt", Bgr(look.border), "Ptr")
    oldBrush := DllCall("SelectObject", "Ptr", dc, "Ptr", brush, "Ptr")
    oldPen := DllCall("SelectObject", "Ptr", dc, "Ptr", pen, "Ptr")
    DllCall("RoundRect", "Ptr", dc, "Int", 0, "Int", 0, "Int", box[3], "Int", box[4], "Int", DARK_BUTTON_ROUNDING, "Int", DARK_BUTTON_ROUNDING)
    DllCall("SelectObject", "Ptr", dc, "Ptr", oldBrush), DllCall("SelectObject", "Ptr", dc, "Ptr", oldPen)
    DllCall("DeleteObject", "Ptr", brush), DllCall("DeleteObject", "Ptr", pen)
    label := TextLabel(hwnd, ControlGetText(hwnd), DT_TAB_LABEL | AccessKeyFormat(hwnd))
    label.color := look.text
    DrawLabel(dc, label, box)
}

; Like the light buttons: the default one and a chosen mode have the accent
; border, a pressed one is darker and one under the mouse lighter.
ButtonLook(hwnd) {
    state := SendMessage(BM_GETSTATE, 0, 0, hwnd)
    if (!DllCall("IsWindowEnabled", "Ptr", hwnd))
        return { fill: DARK_BUTTON_DISABLED, border: DARK_LINE, text: DARK_TEXT_DISABLED }
    if (state & BST_PUSHED)
        return { fill: DARK_BUTTON_PRESSED, border: DARK_BUTTON_BORDER, text: DARK_TEXT }
    if (state & BST_CHECKED)
        return { fill: DARK_BUTTON_CHOSEN, border: DARK_ACCENT, text: DARK_TEXT }
    fill := state & BST_HOT ? DARK_BUTTON_HOT : DARK_BUTTON
    isDefault := (ControlGetStyle(hwnd) & BS_TYPE_MASK) = BS_DEFPUSHBUTTON
    return { fill: fill, border: isDefault ? DARK_ACCENT : DARK_BUTTON_BORDER, text: DARK_TEXT }
}

PaintTabs(hwnd, dc) {
    box := ClientBox(hwnd)
    FillBox(dc, box, DARK_WINDOW)
    page := [0, TabRect(hwnd, 0)[4], box[3], box[4]]
    FillBox(dc, page, DARK_PAGE)
    FrameBox(dc, page, DARK_LINE)
    selected := SendMessage(TCM_GETCURSEL, 0, 0, hwnd)
    Loop SendMessage(TCM_GETITEMCOUNT, 0, 0, hwnd) {
        index := A_Index - 1
        if (index = selected)
            PaintSelectedTab(hwnd, dc, index)
        else
            PaintTab(hwnd, dc, index)
    }
}

PaintTab(hwnd, dc, index) {
    box := TabRect(hwnd, index)
    FillBox(dc, box, DARK_TAB)
    FrameBox(dc, [box[1], box[2], box[3], box[4] + 1], DARK_LINE)
    DrawLabel(dc, TextLabel(hwnd, TabText(hwnd, index), DT_TAB_LABEL), box)
}

; The chosen tab stands two pixels taller and opens into the page below it.
PaintSelectedTab(hwnd, dc, index) {
    box := TabRect(hwnd, index)
    raised := [box[1] - 2, box[2] - 2, box[3] + 2, box[4] + 1]
    FillBox(dc, raised, DARK_PAGE)
    FrameBox(dc, raised, DARK_LINE)
    FillBox(dc, [box[1] - 1, box[4] - 1, box[3] + 1, box[4] + 1], DARK_PAGE)
    DrawLabel(dc, TextLabel(hwnd, TabText(hwnd, index), DT_TAB_LABEL), [box[1], box[2] - 2, box[3], box[4]])
}

TabRect(hwnd, index) {
    SendMessage(TCM_GETITEMRECT, index, (rect := Buffer(16)).Ptr, hwnd)
    return [NumGet(rect, 0, "Int"), NumGet(rect, 4, "Int"), NumGet(rect, 8, "Int"), NumGet(rect, 12, "Int")]
}

TabText(hwnd, index) {
    text := Buffer(512, 0)
    item := Buffer(A_PtrSize = 8 ? 40 : 28, 0)
    NumPut("UInt", TCIF_TEXT, item, 0)
    NumPut("Ptr", text.Ptr, item, A_PtrSize = 8 ? 16 : 12)
    NumPut("Int", 256, item, A_PtrSize = 8 ? 24 : 16)
    SendMessage(TCM_GETITEM, index, item.Ptr, hwnd)
    return StrGet(text)
}

; The frame runs through the middle of the title, which sits on the colour
; behind the box.
PaintGroupBox(hwnd, dc, background) {
    box := ClientBox(hwnd)
    title := ControlGetText(hwnd)
    font := DllCall("SelectObject", "Ptr", dc, "Ptr", SendMessage(WM_GETFONT, 0, 0, hwnd), "Ptr")
    DllCall("GetTextExtentPoint32", "Ptr", dc, "Str", title, "Int", StrLen(title), "Ptr", size := Buffer(8))
    DllCall("SelectObject", "Ptr", dc, "Ptr", font)
    titleWidth := NumGet(size, 0, "Int"), titleHeight := NumGet(size, 4, "Int")
    FrameBox(dc, [0, titleHeight // 2, box[3], box[4]], DARK_LINE)
    FillBox(dc, [6, 0, 12 + titleWidth, titleHeight], background)
    DrawLabel(dc, TextLabel(hwnd, title, DT_GROUP_LABEL), [8, 0, 10 + titleWidth, titleHeight])
}

TextLabel(hwnd, text, format) => { font: SendMessage(WM_GETFONT, 0, 0, hwnd), text: text, format: format, color: DARK_TEXT }

DrawLabel(dc, label, box) {
    font := DllCall("SelectObject", "Ptr", dc, "Ptr", label.font, "Ptr")
    DllCall("SetBkMode", "Ptr", dc, "Int", 1)
    DllCall("SetTextColor", "Ptr", dc, "UInt", Bgr(label.color))
    DllCall("DrawText", "Ptr", dc, "Str", label.text, "Int", -1, "Ptr", RectBuffer(box), "UInt", label.format)
    DllCall("SelectObject", "Ptr", dc, "Ptr", font)
}

WindowBox(hwnd) {
    DllCall("GetWindowRect", "Ptr", hwnd, "Ptr", rect := Buffer(16))
    return [0, 0, NumGet(rect, 8, "Int") - NumGet(rect, 0, "Int"), NumGet(rect, 12, "Int") - NumGet(rect, 4, "Int")]
}

ClientBox(hwnd) {
    DllCall("GetClientRect", "Ptr", hwnd, "Ptr", client := Buffer(16))
    return [0, 0, NumGet(client, 8, "Int"), NumGet(client, 12, "Int")]
}

FillBox(dc, box, color) {
    brush := DllCall("CreateSolidBrush", "UInt", Bgr(color), "Ptr")
    DllCall("FillRect", "Ptr", dc, "Ptr", RectBuffer(box), "Ptr", brush)
    DllCall("DeleteObject", "Ptr", brush)
}

FrameBox(dc, box, color) {
    brush := DllCall("CreateSolidBrush", "UInt", Bgr(color), "Ptr")
    DllCall("FrameRect", "Ptr", dc, "Ptr", RectBuffer(box), "Ptr", brush)
    DllCall("DeleteObject", "Ptr", brush)
}

RectBuffer(box) {
    rect := Buffer(16)
    NumPut("Int", box[1], "Int", box[2], "Int", box[3], "Int", box[4], rect)
    return rect
}

HexColor(rgb) => Format("{:06X}", rgb)

; GDI takes 0x00BBGGRR.
Bgr(rgb) => ((rgb & 0xFF) << 16) | (rgb & 0xFF00) | ((rgb >> 16) & 0xFF)

; Returns nothing: an exit callback that returns a value cancels the exit.
StopDarkeningMessageBoxes() {
    DllCall("UnhookWindowsHookEx", "Ptr", g_MessageBoxHook)
}

DarkenMessageBoxes(code, wParam, lParam) {
    if (code = HCBT_ACTIVATE && IsMessageBox(wParam) && !g_Painted.Has(wParam))
        DarkenMessageBox(wParam)
    return DllCall("CallNextHookEx", "Ptr", 0, "Int", code, "Ptr", wParam, "Ptr", lParam, "Ptr")
}

; A message box is a dialog with its text in the control Windows numbers 0xFFFF,
; which tells it from a file or folder picker.
IsMessageBox(hwnd) => WindowClass(hwnd) = "#32770" && DllCall("GetDlgItem", "Ptr", hwnd, "Int", MESSAGE_BOX_TEXT_ID, "Ptr")

DarkenMessageBox(hwnd) {
    DllCall("dwmapi\DwmSetWindowAttribute", "Ptr", hwnd, "Int", DWMWA_USE_IMMERSIVE_DARK_MODE, "Int*", 1, "Int", 4)
    Subclass(hwnd, SUBCLASS_MESSAGE_BOX, 0)
    for button in MessageBoxButtons(hwnd) {
        SetControlTheme(button, "DarkMode_Explorer")
        Subclass(button, SUBCLASS_BUTTON, DARK_WINDOW)
    }
}

MessageBoxButtons(hwnd) {
    buttons := []
    child := DllCall("GetWindow", "Ptr", hwnd, "UInt", GW_CHILD, "Ptr")
    while (child) {
        if (WindowClass(child) = "Button")
            buttons.Push(child)
        child := DllCall("GetWindow", "Ptr", child, "UInt", GW_HWNDNEXT, "Ptr")
    }
    return buttons
}

WindowClass(hwnd) {
    name := Buffer(512, 0)
    DllCall("GetClassName", "Ptr", hwnd, "Ptr", name, "Int", 256)
    return StrGet(name)
}

ColorMessageBoxText(dc) {
    DllCall("SetTextColor", "Ptr", dc, "UInt", Bgr(DARK_TEXT))
    DllCall("SetBkColor", "Ptr", dc, "UInt", Bgr(DARK_PAGE))
    return g_DarkPageBrush
}

; Like Windows' own: the message on a lighter part, the buttons on a band below.
PaintMessageBox(hwnd, dc) {
    box := ClientBox(hwnd)
    bandTop := ButtonBandTop(hwnd, box[4])
    FillBox(dc, [0, 0, box[3], bandTop], DARK_PAGE)
    FillBox(dc, [0, bandTop, box[3], box[4]], DARK_WINDOW)
}

; The band leaves as much room above the buttons as below them.
ButtonBandTop(hwnd, height) {
    top := height, bottom := 0
    for button in MessageBoxButtons(hwnd) {
        DllCall("GetWindowRect", "Ptr", button, "Ptr", rect := Buffer(16))
        DllCall("MapWindowPoints", "Ptr", 0, "Ptr", hwnd, "Ptr", rect, "UInt", 2)
        top := Min(top, NumGet(rect, 4, "Int"))
        bottom := Max(bottom, NumGet(rect, 12, "Int"))
    }
    return bottom ? top - (height - bottom) : height
}

AddThemeChoice(dialog) {
    labels := [THEME_LABELS[THEME_LIGHT], THEME_LABELS[THEME_DARK]]
    chosen := g_ThemeChoice = THEME_DARK ? 2 : 1
    left := DIG_GROUP_PADDING + DIG_GROUP_INNER_WIDTH - THEME_ROW_WIDTH + THEME_GAP
    dialog.AddText(Format("xs+{} yp w{} Right", left, THEME_LABEL_WIDTH), "Theme:")
    theme := dialog.AddDropDownList(Format("x+{} yp-3 w{} Choose{}", THEME_GAP, THEME_FIELD_WIDTH, chosen), labels)
    theme.OnEvent("Change", (control, *) => OnThemeChanged(control, dialog))
    return theme
}

; Windows already drawn keep their colours, so the new theme waits for a
; restart. A run is never cut short for it.
OnThemeChanged(control, dialog) {
    global g_ThemeChoice

    g_ThemeChoice := control.Value = 2 ? THEME_DARK : THEME_LIGHT
    SaveDigSettings()
    if (g_ThemeChoice = g_Theme)
        return
    if (DigRun || ChiselRun) {
        MsgBox(THEME_NOTE_TEXT, DIG_SETTINGS_WINDOW, "Owner" dialog.Hwnd)
        return
    }
    if (MsgBox(THEME_RESTART_TEXT, DIG_SETTINGS_WINDOW, "YesNo Owner" dialog.Hwnd) = "Yes")
        Reload()
}

; The shovel is drawn in one colour on nothing: black on a light background,
; white on a dark one. The tray and the taskbar follow the Windows taskbar
; theme; the title bar follows the theme of these windows, which can differ.
global ICON_BLACK := A_ScriptDir "\images\icon-black.ico"
global ICON_WHITE := A_ScriptDir "\images\icon-white.ico"
global TASKBAR_THEME_KEY := "HKCU\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize"
global WM_SETICON := 0x80
global ICON_SMALL := 0
global SM_CXSMICON := 49
global SM_CYSMICON := 50

; Windows made after TraySetIcon take its icon, so this runs before the first.
SetProgramIcon() {
    icon := RegRead(TASKBAR_THEME_KEY, "SystemUsesLightTheme", 0) ? ICON_BLACK : ICON_WHITE
    if (FileExist(icon))
        TraySetIcon(icon)
}

SetTitleBarIcon(window) {
    static handle := LoadTitleBarIcon()
    if (handle)
        SendMessage(WM_SETICON, ICON_SMALL, handle, window)
}

LoadTitleBarIcon() {
    icon := (g_Theme = THEME_DARK) ? ICON_WHITE : ICON_BLACK
    if (!FileExist(icon))
        return 0
    return LoadPicture(icon, "w" SysGet(SM_CXSMICON) " h" SysGet(SM_CYSMICON), &imageType)
}
