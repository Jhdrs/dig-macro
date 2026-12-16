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

; Check boxes are drawn smooth at any display scale, where Windows stretches a
; small image. Box and gap keep Windows' own sizes, so no layout moves.
global CHECKBOX_SIZE := 13
global CHECKBOX_TEXT_GAP := 3
global CHECKBOX_ROUNDING := 3
global CHECKBOX_LOOKS := Map(
    THEME_LIGHT, { fill: 0xFFFFFF, hot: 0xF0F0F0, pressed: 0xE0E0E0, border: 0x868686, checked: 0x005FB8, checkedHot: 0x1A6FC0, mark: 0xFFFFFF, disabled: 0xBFBFBF, text: 0x000000, disabledText: 0x6D6D6D },
    THEME_DARK, { fill: 0x272727, hot: 0x323232, pressed: 0x1E1E1E, border: 0x9A9A9A, checked: 0x4CC2FF, checkedHot: 0x47B1E8, mark: 0x000000, disabled: 0x5A5A5A, text: DARK_TEXT, disabledText: DARK_TEXT_DISABLED })
global BS_MULTILINE := 0x2000
global DT_SINGLE_LINE_LEFT := 0x24
global DT_WRAPPED_LEFT := 0x10
global DT_CALCRECT := 0x400
global GDIP_ANTIALIAS := 4
global WM_CTLCOLORSTATIC := 0x138
global BST_FOCUS := 0x8
global WM_QUERYUISTATE := 0x129
global UISF_HIDEFOCUS := 0x1

DrawOwnCheckbox(control) {
    StartGdiplus()
    Subclass(control.Hwnd, SUBCLASS_CHECKBOX, 0)
}

PaintCheckbox(hwnd, dc) {
    client := ClientBox(hwnd)
    FillBehindCheckbox(hwnd, dc, client)
    size := Round(CHECKBOX_SIZE * A_ScreenDPI / 96)
    top := (client[4] - size) // 2
    look := CHECKBOX_LOOKS[g_Theme]
    state := SendMessage(BM_GETSTATE, 0, 0, hwnd)
    enabled := DllCall("IsWindowEnabled", "Ptr", hwnd)
    DrawCheckboxBox(dc, [0, top, size], CheckboxColors(look, state, enabled))
    label := TextLabel(hwnd, ControlGetText(hwnd), DT_SINGLE_LINE_LEFT)
    label.color := enabled ? look.text : look.disabledText
    textLeft := size + Round(CHECKBOX_TEXT_GAP * A_ScreenDPI / 96)
    textBox := [textLeft, 0, client[3], client[4]]
    if (ControlGetStyle(hwnd) & BS_MULTILINE)
        DrawWrappedLabel(dc, label, textBox)
    else
        DrawLabel(dc, label, textBox)
    if (state & BST_FOCUS && !(SendMessage(WM_QUERYUISTATE, 0, 0, hwnd) & UISF_HIDEFOCUS))
        DllCall("DrawFocusRect", "Ptr", dc, "Ptr", RectBuffer(textBox))
}

; The window gives the brush for what lies behind its controls: its colour, or
; the tab page's in the light theme.
FillBehindCheckbox(hwnd, dc, client) {
    parent := DllCall("GetParent", "Ptr", hwnd, "Ptr")
    brush := DllCall("SendMessage", "Ptr", parent, "UInt", WM_CTLCOLORSTATIC, "Ptr", dc, "Ptr", hwnd, "Ptr")
    if (brush)
        DllCall("FillRect", "Ptr", dc, "Ptr", RectBuffer(client), "Ptr", brush)
}

; Like Windows 11: an outlined box that darkens under the mouse, filled with
; the accent and a tick when checked.
CheckboxColors(look, state, enabled) {
    checked := state & BST_CHECKED
    if (!enabled)
        return { fill: checked ? look.disabled : look.fill, border: look.disabled, tick: checked, mark: look.fill }
    if (checked) {
        fill := state & BST_HOT ? look.checkedHot : look.checked
        return { fill: fill, border: fill, tick: true, mark: look.mark }
    }
    return { fill: UncheckedFill(look, state), border: look.border, tick: false, mark: 0 }
}

UncheckedFill(look, state) {
    if (state & BST_PUSHED)
        return look.pressed
    if (state & BST_HOT)
        return look.hot
    return look.fill
}

; place is [left, top, size].
DrawCheckboxBox(dc, place, colors) {
    DllCall(GdipProc("GdipCreateFromHDC"), "Ptr", dc, "Ptr*", &graphics := 0)
    DllCall(GdipProc("GdipSetSmoothingMode"), "Ptr", graphics, "Int", GDIP_ANTIALIAS)
    scale := A_ScreenDPI / 96
    path := RoundedPath([place[1] + 0.5, place[2] + 0.5, place[3] - 1], CHECKBOX_ROUNDING * scale)
    DllCall(GdipProc("GdipFillPath"), "Ptr", graphics, "Ptr", GdipBrush(0xFF000000 | colors.fill), "Ptr", path)
    DllCall(GdipProc("GdipDrawPath"), "Ptr", graphics, "Ptr", GdipPen(0xFF000000 | colors.border, scale), "Ptr", path)
    DllCall(GdipProc("GdipDeletePath"), "Ptr", path)
    if (colors.tick)
        DrawTick(graphics, place, colors.mark)
    DllCall(GdipProc("GdipDeleteGraphics"), "Ptr", graphics)
}

DrawTick(graphics, place, color) {
    left := place[1], top := place[2], size := place[3]
    points := [[left + size * 0.24, top + size * 0.52], [left + size * 0.43, top + size * 0.70], [left + size * 0.77, top + size * 0.32]]
    pen := GdipPen(0xFF000000 | color, Max(1.5, size / 9))
    DllCall(GdipProc("GdipDrawLines"), "Ptr", graphics, "Ptr", pen, "Ptr", PointsBuffer(points), "Int", 3)
}

; A square, [left, top, side], with rounded corners.
RoundedPath(square, radius) {
    left := square[1], top := square[2], side := square[3]
    DllCall(GdipProc("GdipCreatePath"), "Int", 0, "Ptr*", &path := 0)
    diameter := radius * 2
    far := side - diameter
    DllCall(GdipProc("GdipAddPathArc"), "Ptr", path, "Float", left, "Float", top, "Float", diameter, "Float", diameter, "Float", 180, "Float", 90)
    DllCall(GdipProc("GdipAddPathArc"), "Ptr", path, "Float", left + far, "Float", top, "Float", diameter, "Float", diameter, "Float", 270, "Float", 90)
    DllCall(GdipProc("GdipAddPathArc"), "Ptr", path, "Float", left + far, "Float", top + far, "Float", diameter, "Float", diameter, "Float", 0, "Float", 90)
    DllCall(GdipProc("GdipAddPathArc"), "Ptr", path, "Float", left, "Float", top + far, "Float", diameter, "Float", diameter, "Float", 90, "Float", 90)
    DllCall(GdipProc("GdipClosePathFigure"), "Ptr", path)
    return path
}

; Wrapped text is measured first, to stand in the middle like one line does.
DrawWrappedLabel(dc, label, box) {
    font := DllCall("SelectObject", "Ptr", dc, "Ptr", label.font, "Ptr")
    measured := RectBuffer(box)
    DllCall("DrawText", "Ptr", dc, "Str", label.text, "Int", -1, "Ptr", measured, "UInt", DT_WRAPPED_LEFT | DT_CALCRECT)
    DllCall("SelectObject", "Ptr", dc, "Ptr", font)
    height := NumGet(measured, 12, "Int") - NumGet(measured, 4, "Int")
    top := (box[4] - height) // 2
    label.format := DT_WRAPPED_LEFT
    DrawLabel(dc, label, [box[1], top, box[3], top + height])
}
