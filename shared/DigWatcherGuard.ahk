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

; Watcher guard (Guard tab): a player who stands still near you, without a
; shovel in hand, for the chosen minutes. Players digging nearby hold a shovel
; and are left out. Once watching, a player counts until they move out of
; WATCHER_NEAR_STUDS or leave. The server guard's action applies to them, and
; each one is logged and sent to Discord. Checked with the server guard, every
; SERVER_GUARD_CHECK_MS. The distances are a first guess, not measured.

global WATCHER_NEAR_STUDS := 60
global WATCHER_STILL_STUDS := 12
global WATCHER_MINUTE_CHOICES := [1, 2, 3, 5]
global WATCHER_GUARD_TEXT := "Watch for a player who stands still near you, without a shovel, for:"
global WATCHER_MINUTES_WIDTH := 70

global g_WatcherGuard := false
global g_WatcherMinutes := 2

; guard.near maps each player standing near you to { since, spot }: since when
; they have stood within WATCHER_STILL_STUDS of spot.
NoteWatchers(guard) {
    me := g_WatcherGuard ? ReadPartFrame(GetRootPart(GetCharacter())) : ""
    if (!me) {
        guard.near := Map()
        NoteWatching(guard, [])
        return
    }
    near := Map()
    for other in ReadOtherPlayers() {
        if (StudsBetween(other.position, me.position) > WATCHER_NEAR_STUDS || IsHoldingShovel(other.player))
            continue
        if (HasName(guard.watching, other.name))
            near[other.name] := guard.near[other.name]
        else
            near[other.name] := StillSince(guard.near.Get(other.name, ""), other.position)
    }
    guard.near := near
    NoteWatching(guard, WatchingNames(near))
}

StillSince(before, position) {
    if (before && StudsBetween(before.spot, position) <= WATCHER_STILL_STUDS)
        return before
    return { since: A_TickCount, spot: position }
}

WatchingNames(near) {
    names := []
    for name, still in near {
        if (A_TickCount - still.since >= g_WatcherMinutes * 60000)
            names.Push(name)
    }
    return names
}

NoteWatching(guard, watching) {
    for name in NamesNotIn(watching, guard.watching)
        NoteServerChange("watcher_start", Format("{} has stood still near you for {} min.", name, g_WatcherMinutes))
    for name in NamesNotIn(guard.watching, watching)
        NoteServerChange("watcher_end", Format("{} is no longer watching you.", name))
    guard.watching := watching
}

IsHoldingShovel(player) {
    character := ReadPointer(player + (OFFSETS["Character"] + 0))
    if (!IsValidUserPointer(character))
        return false
    for child in ReadChildren(character) {
        if (ReadClassName(child) = "Tool" && IsShovelName(ReadInstanceName(child)))
            return true
    }
    return false
}

AddWatcherGuardSettings(dialog) {
    box := dialog.AddCheckbox(GroupRow(14) " w" (DIG_GROUP_INNER_WIDTH - WATCHER_MINUTES_WIDTH - 6) (g_WatcherGuard ? " Checked" : ""), WATCHER_GUARD_TEXT)
    box.OnEvent("Click", (control, *) => OnWatcherGuardClicked(control))
    labels := []
    chosen := 1
    for minutes in WATCHER_MINUTE_CHOICES {
        labels.Push(minutes " min")
        if (minutes = g_WatcherMinutes)
            chosen := A_Index
    }
    minutesList := dialog.AddDropDownList("x+6 yp-3 w" WATCHER_MINUTES_WIDTH " Choose" chosen, labels)
    minutesList.OnEvent("Change", (control, *) => OnWatcherMinutesChanged(control))
}

OnWatcherGuardClicked(control) {
    global g_WatcherGuard

    g_WatcherGuard := control.Value = 1
    SaveDigSettings()
    RefreshDigWindow()
}

OnWatcherMinutesChanged(control) {
    global g_WatcherMinutes

    g_WatcherMinutes := WATCHER_MINUTE_CHOICES[control.Value]
    SaveDigSettings()
}

LoadWatcherGuardSettings(saved) {
    global g_WatcherGuard, g_WatcherMinutes

    g_WatcherGuard := saved.HasOwnProp("watcherGuard") && saved.watcherGuard = 1
    if (saved.HasOwnProp("watcherMinutes") && HasName(WATCHER_MINUTE_CHOICES, saved.watcherMinutes))
        g_WatcherMinutes := Integer(saved.watcherMinutes)
}
