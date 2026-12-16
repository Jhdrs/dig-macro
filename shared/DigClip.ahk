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

; Presses the clip key of a recorder the player already runs (Medal, Xbox Game
; Bar, OBS replay buffer...) after a dig of a chosen rarity, and when digging
; stops with a problem. Recorders keep the last seconds, so after a dig the key
; is pressed a while after it closes, to take in the whole dig and what it
; brought up. The run's log name is shown with each clip, to pair the two.

global g_ClipRarities := []
global g_ClipHotkey := ""
global g_ClipOnProblem := true
global DIG_CLIP_LOG_TEXT := "Clip log: {}"
global DIG_CLIP_AFTER_MS := 5000
global DIG_CLIP_TEXT := "Press your recorder's clip key after these rarities:"
global DIG_CLIP_PROBLEM_TEXT := "And when digging stops with a problem"
global DIG_CLIP_SET_WIDTH := 64
global DIG_CLIP_WAITING_TEXT := "Press the keys..."
global DIG_CLIP_PICK_HELP := "After Set, Esc cancels and Backspace clears the key."
global DIG_CLIP_PICK_TIMEOUT_S := 10
; Shown in this order, as Windows names its shortcuts ("Win+Alt+G").
global DIG_CLIP_MODIFIERS := [["#", "Win"], ["^", "Ctrl"], ["!", "Alt"], ["+", "Shift"]]
global DIG_CLIP_MODIFIER_KEYS := "{LCtrl}{RCtrl}{LAlt}{RAlt}{LShift}{RShift}{LWin}{RWin}"

AddClipSettings(dialog) {
    box := AddSettingsGroup(dialog, "Section", "Clip on high rarity")
    dialog.AddText(FirstGroupRow() " w" DIG_GROUP_INNER_WIDTH, DIG_CLIP_TEXT)
    AddRarityBoxes(dialog, g_ClipRarities, SetClipRarities)
    onProblem := dialog.AddCheckbox(GroupRow(6) " w" DIG_GROUP_INNER_WIDTH (g_ClipOnProblem ? " Checked" : ""), DIG_CLIP_PROBLEM_TEXT)
    onProblem.OnEvent("Click", (control, *) => OnClipOnProblemClicked(control))
    dialog.AddText(GroupRow(12) " w" DIG_SETTINGS_LABEL_WIDTH, "Clip key:")
    fields := {}
    fields.shown := dialog.AddEdit("x+6 yp-3 h23 ReadOnly w" (DIG_GROUP_FIELD_WIDTH - DIG_CLIP_SET_WIDTH - 6), DescribeClipHotkey(g_ClipHotkey))
    fields.pick := dialog.AddButton("x+6 yp-1 w" DIG_CLIP_SET_WIDTH, "Set")
    fields.pickHwnd := fields.pick.Hwnd
    fields.pick.OnEvent("Click", (*) => PickClipHotkey(fields))
    help := dialog.AddText(GroupRow(6) " w" DIG_GROUP_INNER_WIDTH " " ThemeColor("note"), DIG_CLIP_PICK_HELP)
    FitSettingsGroup(box, help)
}

; The Hotkey control takes neither the Win key nor F10 (Windows keeps F10 for
; menus), and recorders use both (Xbox Game Bar records with Win+Alt+G), so the
; keys are read from the keyboard hook instead.
PickClipHotkey(fields) {
    fields.pick.Enabled := false
    fields.shown.Value := DIG_CLIP_WAITING_TEXT
    hook := InputHook("T" DIG_CLIP_PICK_TIMEOUT_S)
    hook.KeyOpt("{All}", "E")
    hook.KeyOpt(DIG_CLIP_MODIFIER_KEYS, "-E")
    hook.OnEnd := (ended) => OnClipHotkeyPicked(ended, fields)
    hook.Start()
}

; The settings window may have closed while the keys were awaited.
OnClipHotkeyPicked(hook, fields) {
    global g_ClipHotkey

    if (hook.EndReason = "EndKey" && hook.EndKey = "Backspace")
        g_ClipHotkey := ""
    else if (hook.EndReason = "EndKey" && hook.EndKey != "Escape")
        g_ClipHotkey := ClipModifiers(hook.EndMods) ClipKeyName(hook.EndKey)
    SaveDigSettings()
    if (!DllCall("IsWindow", "Ptr", fields.pickHwnd))
        return
    fields.pick.Enabled := true
    fields.shown.Value := DescribeClipHotkey(g_ClipHotkey)
}

; EndMods marks sides ("<^>!"); a hotkey takes either side.
ClipModifiers(endMods) {
    modifiers := ""
    for modifier in DIG_CLIP_MODIFIERS {
        if (InStr(endMods, modifier[1]))
            modifiers .= modifier[1]
    }
    return modifiers
}

; A key whose name is a symbol ("-", "`") is kept by scan code, so the saved
; hotkey stays modifiers and a word.
ClipKeyName(key) {
    return RegExMatch(key, "^\w+$") ? key : Format("sc{:03X}", GetKeySC(key))
}

; "Win+Alt+G" for "#!g".
DescribeClipHotkey(hotkey) {
    if (!RegExMatch(hotkey, "^([\^!+#]*)(\w+)$", &parts))
        return ""
    text := ""
    for modifier in DIG_CLIP_MODIFIERS {
        if (InStr(parts[1], modifier[1]))
            text .= modifier[2] "+"
    }
    name := GetKeyName(parts[2])
    return text (StrLen(name) = 1 ? StrUpper(name) : name)
}

SetClipRarities(rarities) {
    global g_ClipRarities

    g_ClipRarities := rarities
    SaveDigSettings()
}

OnClipOnProblemClicked(control) {
    global g_ClipOnProblem

    g_ClipOnProblem := control.Value = 1
    SaveDigSettings()
}

LoadClipSettings(saved) {
    global g_ClipRarities, g_ClipHotkey, g_ClipOnProblem

    g_ClipRarities := ReadSavedRarities(saved, "clipRarities")
    if (saved.HasOwnProp("clipHotkey") && IsClipHotkey(saved.clipHotkey))
        g_ClipHotkey := saved.clipHotkey
    if (saved.HasOwnProp("clipOnProblem"))
        g_ClipOnProblem := saved.clipOnProblem = 1
}

; Modifiers (^ ! + #) and one key name.
IsClipHotkey(value) {
    return !IsObject(value) && RegExMatch(value, "^[\^!+#]*\w+$")
}

; Called as a dig closes, with the rarity whose cutscene showed in it.
ClipIfChosen(rarity) {
    if (g_ClipHotkey = "" || !HasName(g_ClipRarities, rarity))
        return
    LogDigEvent("clip", "", [rarity])
    logText := ClipLogText(DigRun)
    SetTimer(() => PressRarityClip(logText), -DIG_CLIP_AFTER_MS)
}

; Called as a run stops with a problem. The key goes once the run has let go of
; the game's inputs, while the moments that led to the problem are still in the
; recorder.
ClipIfProblem() {
    if (g_ClipHotkey = "" || !g_ClipOnProblem)
        return
    LogDigEvent("clip", "", ["problem"])
    logText := ClipLogText(DigRun)
    SetTimer(() => PressProblemClip(logText), -1)
}

PressRarityClip(logText) {
    if (PressClipHotkey())
        ShowMiniStatusNote(logText)
}

; The run has ended, so the log name goes under the problem in the main window.
PressProblemClip(logText) {
    if (PressClipHotkey())
        ShowDigStatsNote(logText)
}

ClipLogText(run) {
    SplitPath(run.logPath, &logName)
    return Format(DIG_CLIP_LOG_TEXT, logName)
}

; Only into Roblox: in another window the key could type or trigger something.
PressClipHotkey() {
    if (!WinActive("ahk_exe " ROBLOX_INSTANCE) || !RegExMatch(g_ClipHotkey, "^([\^!+#]*)(\w+)$", &parts))
        return false
    Send(parts[1] "{" parts[2] "}")
    return true
}
