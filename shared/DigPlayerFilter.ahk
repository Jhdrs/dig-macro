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

; Which players a guard counts: everyone, everyone except some usernames, or
; only some. A filter is { mode, names }, edited in place from the Guard tab.

global PLAYER_FILTER_ALL := "all"
global PLAYER_FILTER_EXCEPT := "except"
global PLAYER_FILTER_ONLY := "only"
global PLAYER_FILTER_MODES := [PLAYER_FILTER_ALL, PLAYER_FILTER_EXCEPT, PLAYER_FILTER_ONLY]
global USERNAMES_EXAMPLE := "@example, @example"
global CONFIRM_PLAYERS_WIDTH := 300
global CONFIRM_PLAYERS_PICTURE := 48
global CONFIRM_PLAYERS_BUTTON_WIDTH := 120
; A link's blue, as a click copies the id.
global EM_SETCUEBANNER := 0x1501

NewPlayerFilter() {
    return { mode: PLAYER_FILTER_ALL, names: [] }
}

IsPlayerIncluded(filter, name) {
    if (filter.mode = PLAYER_FILTER_EXCEPT)
        return !HasName(filter.names, name)
    if (filter.mode = PLAYER_FILTER_ONLY)
        return HasName(filter.names, name)
    return true
}

; The usernames of everyone in the server.
PlayerNamesInServer() {
    names := []
    players := GetPlayers()
    if (!players)
        return names
    for player in ReadChildren(players)
        names.Push(ReadInstanceName(player))
    return names
}

; Of names, those in the server, as they were typed.
NamesInServer(names, inServer) {
    present := []
    for name in names {
        if (HasName(inServer, name))
            present.Push(name)
    }
    return present
}

; noun names who is counted: "players" or "friends". Returns the last control,
; the usernames.
AddPlayerFilterSettings(dialog, filter, noun) {
    labels := [("All " noun), ("All " noun " except these"), ("Only these " noun)]
    chosen := 1
    for mode in PLAYER_FILTER_MODES {
        if (mode = filter.mode)
            chosen := A_Index
    }
    indented := "xs+" (DIG_GROUP_PADDING + DIG_GROUP_INDENT)
    width := DIG_GROUP_INNER_WIDTH - DIG_GROUP_INDENT
    mode := dialog.AddDropDownList(indented " y+6 w" width " Choose" chosen, labels)
    names := AddUsernamesEdit(dialog, indented " y+4 w" width, filter.names)
    names.Enabled := filter.mode != PLAYER_FILTER_ALL
    mode.OnEvent("Change", (control, *) => OnPlayerFilterModeChanged(control, filter, names))
    names.OnEvent("Change", (control, *) => OnPlayerFilterNamesChanged(control, filter))
    return names
}

; A field of usernames with a grey example while it is empty.
AddUsernamesEdit(dialog, options, names) {
    field := dialog.AddEdit(options, JoinNames(names))
    SendMessage(EM_SETCUEBANNER, true, StrPtr(USERNAMES_EXAMPLE), field)
    field.isUsernames := true
    return field
}

OnPlayerFilterModeChanged(control, filter, names) {
    filter.mode := PLAYER_FILTER_MODES[control.Value]
    names.Enabled := filter.mode != PLAYER_FILTER_ALL
    SaveDigSettings()
}

OnPlayerFilterNamesChanged(control, filter) {
    filter.names := ParsePlayerNames(control.Text)
    SaveDigSettings()
}

; The filter a saved setting holds, or one counting everyone.
ReadSavedPlayerFilter(saved) {
    filter := NewPlayerFilter()
    if (!IsObject(saved) || !saved.HasOwnProp("mode") || !saved.HasOwnProp("names") || !(saved.names is Array))
        return filter
    if (!HasName(PLAYER_FILTER_MODES, saved.mode))
        return filter
    filter.mode := saved.mode
    filter.names := ParsePlayerNames(JoinNames(saved.names))
    return filter
}

; Usernames hold letters, digits and underscores only, so anything else (an @
; copied from a profile, commas, spaces) separates them.
ParsePlayerNames(text) {
    names := []
    for name in StrSplit(RegExReplace(text, "[^A-Za-z0-9_]+", ","), ",") {
        if (name != "" && !HasName(names, name))
            names.Push(name)
    }
    return names
}

JoinNames(names) {
    text := ""
    for name in names
        text .= (A_Index = 1 ? "" : ", ") name
    return text
}

; Shows who the usernames in field are, from Roblox, so the player can check
; them. Yes closes Settings; No goes back to the field.
ConfirmPlayers(settings, field) {
    players := []
    for name in ParsePlayerNames(field.Text)
        players.Push({ name: name, displayName: "", userId: "" })
    if (!players.Length)
        return
    LookUpMissingIds(players)
    dialog := DigGui("+AlwaysOnTop -MinimizeBox +Owner" settings.Hwnd, "Check the players")
    dialog.SetFont("s9", "Segoe UI")
    dialog.AddText("w" CONFIRM_PLAYERS_WIDTH, players.Length = 1 ? "Is this the player?" : "Are these the players?")
    AddConfirmPlayerRows(dialog, players)
    backToField := (*) => (EndConfirmPlayers(settings, dialog), field.Focus())
    yes := dialog.AddButton("xm y+16 w" CONFIRM_PLAYERS_BUTTON_WIDTH " Default", "Yes, it's them")
    yes.OnEvent("Click", (*) => (EndConfirmPlayers(settings, dialog), CloseDigSettings(settings)))
    no := dialog.AddButton("x+8 w" CONFIRM_PLAYERS_BUTTON_WIDTH, "No, it's not them")
    no.OnEvent("Click", backToField)
    dialog.OnEvent("Close", backToField)
    dialog.OnEvent("Escape", backToField)
    settings.Opt("+Disabled")
    dialog.Show()
}

; A headshot (an empty frame without one) and who it is, a row each.
AddConfirmPlayerRows(dialog, players) {
    pictures := DownloadAvatars(players)
    textWidth := CONFIRM_PLAYERS_WIDTH - CONFIRM_PLAYERS_PICTURE - 10
    for seen in players {
        picture := pictures.Get(seen.userId, "")
        size := " w" CONFIRM_PLAYERS_PICTURE " h" CONFIRM_PLAYERS_PICTURE
        if (picture != "")
            dialog.AddPicture("xm y+10" size, picture)
        else
            dialog.AddText("xm y+10 Border" size)
        AddConfirmPlayerText(dialog, seen, textWidth)
    }
}

; "@Electrolucent", "Electro_nochat" and "User ID 2004137573", the id a click
; copies.
AddConfirmPlayerText(dialog, seen, width) {
    if (seen.userId = "") {
        dialog.AddText("x+10 yp+2 w" width, "@" seen.name "`nNot found on Roblox")
        return
    }
    dialog.AddText("x+10 yp+2 w" width, "@" seen.name "`n" seen.displayName)
    userId := dialog.AddText("xp y+0 " ThemeColor("accent"), "User ID " seen.userId)
    userId.OnEvent("Click", (*) => CopyWithNote(String(seen.userId)))
}

EndConfirmPlayers(settings, dialog) {
    settings.Opt("-Disabled")
    dialog.Destroy()
}
