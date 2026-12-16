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

; A Settings tab taller than the window scrolls. Every tab's controls sit in one
; page window under the tabs, so scrolling moves them all alike; the page is
; scrolled back to the top before another tab is shown or filled, and the
; scroll bar is fitted to what that tab shows.

global WM_VSCROLL := 0x115
global WM_MOUSEWHEEL := 0x20A
global SB_VERT := 1
global SB_LINEUP := 0
global SB_LINEDOWN := 1
global SB_PAGEUP := 2
global SB_PAGEDOWN := 3
global SB_THUMBTRACK := 5
global SB_TOP := 6
global SB_BOTTOM := 7
global SIF_RANGE := 0x1
global SIF_PAGE := 0x2
global SIF_POS := 0x4
global SIF_TRACKPOS := 0x10
global SCROLLINFO_BYTES := 28
; Children moved, the uncovered part repainted.
global SW_SCROLL_PAGE := 0x7
global GA_ROOT := 2
global SETTINGS_SCROLL_LINE_PIXELS := 30
global SETTINGS_SCROLL_WHEEL_LINES := 3
global SETTINGS_SCROLL_BOTTOM_PIXELS := 12
; Fields that scroll their own content keep the wheel.
global SETTINGS_SCROLL_OWN_WHEEL := "^(SysListView32|ListBox|Edit)$"

AddSettingsScroll(dialog) {
    page := DllCall("FindWindowEx", "Ptr", dialog.Hwnd, "Ptr", 0, "Str", "#32770", "Ptr", 0, "Ptr")
    dialog.scroll := { page: page, pos: 0, range: 0 }
    OnMessage(WM_VSCROLL, OnSettingsScrollBar)
    OnMessage(WM_MOUSEWHEEL, OnSettingsWheel)
}

; Fits the scroll bar to the controls the shown tab has on screen.
FitSettingsScroll(dialog) {
    scroll := dialog.scroll
    ScrollSettingsTo(dialog, 0)
    pageRect := WindowRect(scroll.page)
    pageHeight := MeasurePageHeight(scroll.page)
    bottom := pageRect.top
    for hwnd, control in dialog {
        if (DllCall("GetParent", "Ptr", hwnd, "Ptr") = scroll.page && DllCall("IsWindowVisible", "Ptr", hwnd))
            bottom := Max(bottom, WindowRect(hwnd).bottom)
    }
    contentHeight := bottom - pageRect.top + SETTINGS_SCROLL_BOTTOM_PIXELS
    scroll.range := Max(0, contentHeight - pageHeight)
    DllCall("ShowScrollBar", "Ptr", scroll.page, "Int", SB_VERT, "Int", scroll.range > 0)
    if (!scroll.range)
        return
    if (g_Theme = THEME_DARK)
        SetControlTheme(scroll.page, "DarkMode_Explorer")
    info := Buffer(SCROLLINFO_BYTES, 0)
    NumPut("UInt", SCROLLINFO_BYTES, "UInt", SIF_RANGE | SIF_PAGE | SIF_POS, "Int", 0, "Int", contentHeight - 1, "UInt", pageHeight, "Int", 0, info)
    DllCall("SetScrollInfo", "Ptr", scroll.page, "Int", SB_VERT, "Ptr", info, "Int", true)
}

ScrollSettingsTo(dialog, pos) {
    scroll := dialog.scroll
    pos := Min(Max(Round(pos), 0), scroll.range)
    if (pos = scroll.pos)
        return
    DllCall("ScrollWindowEx", "Ptr", scroll.page, "Int", 0, "Int", scroll.pos - pos, "Ptr", 0, "Ptr", 0, "Ptr", 0, "Ptr", 0, "UInt", SW_SCROLL_PAGE)
    scroll.pos := pos
    DllCall("SetScrollPos", "Ptr", scroll.page, "Int", SB_VERT, "Int", pos, "Int", true)
}

MeasurePageHeight(page) {
    rect := WindowRect(page)
    return rect.bottom - rect.top
}

WindowRect(hwnd) {
    rect := Buffer(16, 0)
    DllCall("GetWindowRect", "Ptr", hwnd, "Ptr", rect)
    return { top: NumGet(rect, 4, "Int"), bottom: NumGet(rect, 12, "Int") }
}

; The Settings dialog whose page hwnd is, or "".
SettingsDialogOfPage(hwnd) {
    dialog := GuiFromHwnd(DllCall("GetParent", "Ptr", hwnd, "Ptr"))
    return (dialog && dialog.HasOwnProp("scroll") && dialog.scroll.page = hwnd) ? dialog : ""
}

OnSettingsScrollBar(wParam, lParam, msg, hwnd) {
    dialog := SettingsDialogOfPage(hwnd)
    if (!dialog)
        return
    target := ScrollBarTarget(dialog, wParam & 0xFFFF)
    if (target != "")
        ScrollSettingsTo(dialog, target)
    return 0
}

ScrollBarTarget(dialog, code) {
    scroll := dialog.scroll
    pageHeight := MeasurePageHeight(scroll.page)
    switch code {
        case SB_LINEUP: return scroll.pos - SETTINGS_SCROLL_LINE_PIXELS
        case SB_LINEDOWN: return scroll.pos + SETTINGS_SCROLL_LINE_PIXELS
        case SB_PAGEUP: return scroll.pos - pageHeight
        case SB_PAGEDOWN: return scroll.pos + pageHeight
        case SB_THUMBTRACK: return ScrollTrackPos(scroll.page)
        case SB_TOP: return 0
        case SB_BOTTOM: return scroll.range
    }
    return ""
}

ScrollTrackPos(page) {
    info := Buffer(SCROLLINFO_BYTES, 0)
    NumPut("UInt", SCROLLINFO_BYTES, "UInt", SIF_TRACKPOS, info)
    DllCall("GetScrollInfo", "Ptr", page, "Int", SB_VERT, "Ptr", info)
    return NumGet(info, 24, "Int")
}

; The wheel anywhere over the tab scrolls it, over a closed drop-down list too,
; which would otherwise change its choice.
OnSettingsWheel(wParam, lParam, msg, hwnd) {
    root := DllCall("GetAncestor", "Ptr", hwnd, "UInt", GA_ROOT, "Ptr")
    dialog := GuiFromHwnd(root)
    if (!dialog || !dialog.HasOwnProp("scroll") || !dialog.scroll.range)
        return
    if (RegExMatch(WinGetClass(hwnd), SETTINGS_SCROLL_OWN_WHEEL))
        return
    notches := ((wParam >> 16) & 0xFFFF) << 48 >> 48
    ScrollSettingsTo(dialog, dialog.scroll.pos - notches / 120 * SETTINGS_SCROLL_WHEEL_LINES * SETTINGS_SCROLL_LINE_PIXELS)
    return 0
}
