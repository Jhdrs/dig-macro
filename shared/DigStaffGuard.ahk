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

; Staff guard (Guard tab): a member of DIG's Roblox group (DIG Development)
; with a role of STAFF_MIN_RANK or more, from QA Tester up to the owner (ranks
; seen on 2026-12-12). Content Creators (48) and Contributors (49) are left
; out. The members of those roles come from Roblox's public groups service,
; about ten requests, once a day: the list is saved and used until it is
; STAFF_REFRESH_HOURS old. When it cannot be fetched, the saved list stays in
; use, or the guard sees no one this run. The server guard's action applies.

global DIG_GROUP_ID := 35289532
global STAFF_MIN_RANK := 50
global STAFF_REFRESH_HOURS := 24
global STAFF_ROLES_URL := "https://groups.roblox.com/v1/groups/{}/roles"
global STAFF_ROLE_USERS_URL := "https://groups.roblox.com/v1/groups/{}/roles/{}/users?limit=100&sortOrder=Asc&cursor={}"
global STAFF_PATH := DIG_DATA_DIR "\settings\dig-staff.json"
global STAFF_GUARD_TEXT := "Watch for DIG staff in the server (testers, moderators, admins, developers)"

global g_StaffGuard := false

NoteStaff(guard, inServer) {
    if (!g_StaffGuard) {
        NoteStaffIn(guard, [])
        return
    }
    if (guard.staff = "")
        guard.staff := LoadStaff()
    found := []
    for member in guard.staff {
        if (HasName(inServer, member.name))
            found.Push(member.name " (" member.role ")")
    }
    NoteStaffIn(guard, found)
}

NoteStaffIn(guard, staffIn) {
    for name in NamesNotIn(staffIn, guard.staffIn)
        NoteServerChange("staff_join", Format("DIG staff joined the server: {}.", name))
    for name in NamesNotIn(guard.staffIn, staffIn)
        NoteServerChange("staff_leave", Format("DIG staff left the server: {}.", name))
    guard.staffIn := staffIn
}

; The saved list while it is fresh, else a new one from Roblox, else the saved
; one however old, else none.
LoadStaff() {
    saved := ReadSavedStaff()
    if (saved && UnixNow() - saved.at < STAFF_REFRESH_HOURS * 3600)
        return saved.staff
    fetched := FetchStaff()
    if (fetched is Array) {
        SaveStaff(fetched)
        return fetched
    }
    LogDigEvent("staff_list_failed")
    return saved ? saved.staff : []
}

; [{ name, role }], or "" when Roblox could not be reached.
FetchStaff() {
    staff := []
    try {
        for role in GetJson(Format(STAFF_ROLES_URL, DIG_GROUP_ID))["roles"] {
            if (role["rank"] >= STAFF_MIN_RANK)
                AddRoleMembers(staff, role)
        }
    } catch {
        ; Best effort: the saved list, if any, stays in use.
        return ""
    }
    return staff
}

AddRoleMembers(staff, role) {
    cursor := ""
    loop {
        page := GetJson(Format(STAFF_ROLE_USERS_URL, DIG_GROUP_ID, role["id"], cursor))
        for user in page["data"]
            staff.Push({ name: user["username"], role: role["name"] })
        cursor := page["nextPageCursor"]
    } until (!cursor)
}

GetJson(url) {
    request := SendHttpRequest("GET", url)
    if (request.Status != 200)
        throw Error(Format("HTTP {} from {}", request.Status, url))
    return JSON.parse(request.ResponseText)
}

; { at, staff } or "" when there is no readable list.
ReadSavedStaff() {
    if (!FileExist(STAFF_PATH))
        return ""
    try {
        saved := JSON.parse(FileRead(STAFF_PATH, "UTF-8"), false, false)
    } catch {
        return ""
    }
    if (!saved.HasOwnProp("at") || !IsNumber(saved.at) || !saved.HasOwnProp("staff") || !(saved.staff is Array))
        return ""
    return saved
}

SaveStaff(staff) {
    SplitPath(STAFF_PATH, , &settingsDir)
    DirCreate(settingsDir)
    staffFile := FileOpen(STAFF_PATH, "w", "UTF-8")
    staffFile.Write(JSON.stringify({ at: UnixNow(), staff: staff }))
    staffFile.Close()
}

AddStaffGuardSettings(dialog) {
    box := dialog.AddCheckbox(GroupRow(10) " w" DIG_GROUP_INNER_WIDTH (g_StaffGuard ? " Checked" : ""), STAFF_GUARD_TEXT)
    box.OnEvent("Click", (control, *) => OnStaffGuardClicked(control))
}

OnStaffGuardClicked(control) {
    global g_StaffGuard

    g_StaffGuard := control.Value = 1
    SaveDigSettings()
    RefreshDigWindow()
}

LoadStaffGuardSettings(saved) {
    global g_StaffGuard

    g_StaffGuard := saved.HasOwnProp("staffGuard") && saved.staffGuard = 1
}
