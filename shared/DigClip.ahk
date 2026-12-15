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
; brought up. With the recorder's clips folder chosen, each new clip is moved
; into a folder for its session, with the session's log.

global g_ClipRarities := []
global g_ClipHotkey := ""
global g_ClipOnProblem := true
global g_ClipFolder := ""
; Clips pressed for and not yet found in the clips folder, oldest first.
global g_ClipWatches := []
; Medal saves a clip some seconds after the key; Xbox Game Bar and OBS at once.
global DIG_CLIP_WATCH_MS := 60000
global DIG_CLIP_POLL_MS := 1000
global DIG_CLIP_VIDEO_EXTENSIONS := "i)^(mp4|mkv|mov|webm|flv|avi)$"
global DIG_CLIP_SESSION_PATTERN := "^\S+ (\d+) \d{4}-\d\d-\d\d "
global DIG_CLIP_FOLDER_HELP := "Choose the folder your recorder saves clips in, and each clip goes into a folder for its session, with the session's log."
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
    dialog.AddText(GroupRow(6) " w" DIG_GROUP_INNER_WIDTH " " ThemeColor("note"), DIG_CLIP_PICK_HELP)
    FitSettingsGroup(box, AddClipFolderRow(dialog))
}

; Returns the last control, the note under the row.
AddClipFolderRow(dialog) {
    dialog.AddText(GroupRow(12) " w" DIG_SETTINGS_LABEL_WIDTH, "Clips folder:")
    folder := dialog.AddEdit("x+6 yp-3 h23 w" (DIG_GROUP_FIELD_WIDTH - DIG_CLIP_SET_WIDTH - 6), g_ClipFolder)
    folder.OnEvent("Change", (control, *) => OnClipFolderChanged(control.Text))
    browse := dialog.AddButton("x+6 yp-1 w" DIG_CLIP_SET_WIDTH, "Browse")
    browse.OnEvent("Click", (*) => BrowseClipFolder(folder))
    return dialog.AddText(GroupRow(6) " w" DIG_GROUP_INNER_WIDTH " " ThemeColor("note"), DIG_CLIP_FOLDER_HELP)
}

BrowseClipFolder(field) {
    field.Gui.Opt("+OwnDialogs")
    chosen := DirSelect("*" g_ClipFolder, 3, "Choose the folder your recorder saves clips in.")
    if (chosen = "")
        return
    field.Value := chosen
    OnClipFolderChanged(chosen)
}

; A folder that does not exist (yet, while it is typed) is not kept.
OnClipFolderChanged(text) {
    global g_ClipFolder

    path := RTrim(Trim(text), "\")
    if (path != "" && !DirExist(path))
        return
    g_ClipFolder := path
    SaveDigSettings()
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
    global g_ClipRarities, g_ClipHotkey, g_ClipOnProblem, g_ClipFolder

    g_ClipRarities := ReadSavedRarities(saved, "clipRarities")
    if (saved.HasOwnProp("clipHotkey") && IsClipHotkey(saved.clipHotkey))
        g_ClipHotkey := saved.clipHotkey
    if (saved.HasOwnProp("clipOnProblem"))
        g_ClipOnProblem := saved.clipOnProblem = 1
    if (saved.HasOwnProp("clipFolder") && !IsObject(saved.clipFolder))
        g_ClipFolder := saved.clipFolder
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
    session := DigRun.clips
    SetTimer(() => PressClipHotkey(session, rarity), -DIG_CLIP_AFTER_MS)
}

; Called as a run stops with a problem. The key goes once the run has let go of
; the game's inputs, while the moments that led to the problem are still in the
; recorder.
ClipIfProblem() {
    if (g_ClipHotkey = "" || !g_ClipOnProblem)
        return
    LogDigEvent("clip", "", ["problem"])
    session := DigRun.clips
    SetTimer(() => PressClipHotkey(session, "Problem"), -1)
}

; Only into Roblox: in another window the key could type or trigger something.
; label names the clip file: a rarity, or "Problem".
PressClipHotkey(session, label) {
    if (!WinActive("ahk_exe " ROBLOX_INSTANCE) || !RegExMatch(g_ClipHotkey, "^([\^!+#]*)(\w+)$", &parts))
        return
    Send(parts[1] "{" parts[2] "}")
    if (g_ClipFolder = "")
        return
    g_ClipWatches.Push({ session: session, label: label, folder: g_ClipFolder, since: A_Now, until: A_TickCount + DIG_CLIP_WATCH_MS })
    SetTimer(CheckClipWatches, DIG_CLIP_POLL_MS)
}

; Kept in DigRun.clips; the session folder is made with the first clip.
NewClipSession() {
    return { startedClock: A_Now, folder: "", logPath: "" }
}

; A clip may still be on its way; the log is copied again when it lands.
EndClipSession(run) {
    run.clips.logPath := run.logPath
    try {
        CopySessionLog(run.clips)
    } catch as err {
        ShowDigProblem(Format("Could not copy the log to the clips folder: {}", err.Message))
    }
}

; One clip at a time, in the order the key was pressed, so each clip file goes
; to the press it came from.
CheckClipWatches() {
    while (g_ClipWatches.Length) {
        watch := g_ClipWatches[1]
        clip := FindNewClip(watch)
        if (clip = "" && A_TickCount < watch.until)
            return
        g_ClipWatches.RemoveAt(1)
        if (clip != "")
            FileClip(watch, clip)
    }
    SetTimer(CheckClipWatches, 0)
}

; The oldest video made since the key was pressed, once the recorder has
; finished writing it.
FindNewClip(watch) {
    found := ""
    Loop Files watch.folder "\*.*" {
        if (!RegExMatch(A_LoopFileExt, DIG_CLIP_VIDEO_EXTENSIONS) || A_LoopFileTimeCreated < watch.since)
            continue
        if (found = "" || A_LoopFileTimeCreated < foundCreated) {
            found := A_LoopFileFullPath
            foundCreated := A_LoopFileTimeCreated
        }
    }
    return (found != "" && IsClipWritten(found)) ? found : ""
}

; A recorder still writing the file keeps it open, so it cannot be opened alone.
IsClipWritten(path) {
    try {
        FileOpen(path, "r -rwd").Close()
    } catch {
        return false
    }
    return FileGetSize(path) > 0
}

FileClip(watch, clip) {
    try {
        folder := SessionFolder(watch.session, watch.folder)
        SplitPath(clip, , , &extension)
        FileMove(clip, folder "\" watch.label " " FormatTime(watch.since, "HH-mm-ss") "." extension)
        CopySessionLog(watch.session)
    } catch as err {
        ShowDigProblem(Format("Could not move the clip: {}", err.Message))
    }
}

; "Session 4 2026-12-03 02-55", numbered after the sessions already there.
SessionFolder(session, clipsFolder) {
    if (session.folder != "")
        return session.folder
    highest := 0
    Loop Files clipsFolder "\*", "D" {
        if (RegExMatch(A_LoopFileName, DIG_CLIP_SESSION_PATTERN, &found))
            highest := Max(highest, Integer(found[1]))
    }
    session.folder := clipsFolder "\" Format("Session {} {}", highest + 1, FormatTime(session.startedClock, "yyyy-MM-dd HH-mm"))
    DirCreate(session.folder)
    return session.folder
}

; Known once the run has ended.
CopySessionLog(session) {
    if (session.folder = "" || session.logPath = "")
        return
    SplitPath(session.logPath, &name)
    FileCopy(session.logPath, session.folder "\" name, 1)
}
