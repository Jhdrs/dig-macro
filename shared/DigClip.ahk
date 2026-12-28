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
global DIG_CLIP_HOLD_MS := 50
global DIG_CLIP_NOT_SENT := "not sent, Roblox was not in front"
global DIG_CLIP_TEXT := "Press your recorder's clip key after these rarities:"
global DIG_CLIP_PROBLEM_TEXT := "And when digging stops with a problem"
global DIG_CLIP_SET_WIDTH := 64
global DIG_CLIP_WAITING_TEXT := "Press the keys..."
global DIG_CLIP_PICK_HELP := "After Set, Esc cancels and Backspace clears the key."
global DIG_CLIP_PICK_TIMEOUT_S := 10
; Shown in this order, as Windows names its shortcuts ("Win+Alt+G").
global DIG_CLIP_MODIFIERS := [["#", "Win"], ["^", "Ctrl"], ["!", "Alt"], ["+", "Shift"]]
global DIG_CLIP_MODIFIER_KEYS := "{LCtrl}{RCtrl}{LAlt}{RAlt}{LShift}{RShift}{LWin}{RWin}"
global DIG_CLIP_MODIFIER_KEY_NAMES := Map("#", "LWin", "^", "LCtrl", "!", "LAlt", "+", "LShift")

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
    logText := ClipLogText(DigRun)
    SetTimer(() => PressRarityClip(rarity, logText), -DIG_CLIP_AFTER_MS)
}

; Called as a run stops with a problem, before the macro's windows come back and
; can take Roblox's place in front. The game's inputs are let go first.
ClipIfProblem(run) {
    if (g_ClipHotkey = "" || !g_ClipOnProblem)
        return
    ReleaseGameInputs()
    if (!PressClipAndLog("problem"))
        return
    logText := ClipLogText(run)
    ; The run's last count update would cover the note, so it waits for the run to end.
    SetTimer(() => ShowDigStatsNote(logText), -1)
}

PressRarityClip(rarity, logText) {
    if (PressClipAndLog(rarity))
        ShowMiniStatusNote(logText)
}

PressClipAndLog(reason) {
    sent := PressClipHotkey()
    LogDigEvent("clip", "", [reason, sent ? "sent" : DIG_CLIP_NOT_SENT])
    return sent
}

ClipLogText(run) {
    SplitPath(run.logPath, &logName)
    return Format(DIG_CLIP_LOG_TEXT, logName)
}

; Only into Roblox: in another window the key could type or trigger something.
; Held a moment, as some recorders check the keyboard now and then and miss a
; press that goes down and up at once.
PressClipHotkey() {
    if (!WinActive("ahk_exe " ROBLOX_INSTANCE))
        return false
    keys := ClipKeyNames(g_ClipHotkey)
    for key in keys
        Send("{Blind}{" key " down}")
    Sleep(DIG_CLIP_HOLD_MS)
    Loop keys.Length
        Send("{Blind}{" keys[keys.Length - A_Index + 1] " up}")
    return true
}

; The modifiers, then the key, in the order they go down by hand.
ClipKeyNames(hotkey) {
    RegExMatch(hotkey, "^([\^!+#]*)(\w+)$", &parts)
    names := []
    for symbol in StrSplit(parts[1])
        names.Push(DIG_CLIP_MODIFIER_KEY_NAMES[symbol])
    names.Push(parts[2])
    return names
}
