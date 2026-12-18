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

; Players carry a Trade button (a hold-to-use proximity prompt on the root
; part), and vehicles a Driver and a Passenger button on their seats (used at
; once), which the game draws in PlayerGui/ProximityPrompts. With Shift Lock the
; game clicks at the centre of the window, so a player standing on the
; character, or a vehicle parked there, puts a button under the click and the
; button takes the dig clicks. While a button covers that point, Shift Lock
; is turned off for the clicks and the cursor is moved beside the button; the
; character keeps facing its dig spot. Shift Lock comes back before the next
; turn.

global PROMPT_BUTTONS_GUI := "ProximityPrompts"
global VEHICLES_PATH := ["Active", "Vehicles"]
global VEHICLE_SEAT_CLASSES := ["Seat", "VehicleSeat"]
; Drawn 169 x 72 GUI pixels whatever the distance. A seat's button sits up and
; to the left of the seat: its centre was 81 to 85 px left of and 34 to 38 px
; above it in five captures from 4 to 15 studs away. A player's Trade button is
; centred on the root part: in one capture the root was 60 px left of and 12 px
; below the centre of the window, which the button covered.
global PROMPT_BUTTON_HALF_WIDTH := 85
global PROMPT_BUTTON_HALF_HEIGHT := 36
global SEAT_BUTTON_OFFSET := [-83, -36]
global TRADE_BUTTON_OFFSET := [0, 0]
global PROMPT_BUTTON_MARGIN := 25
; The game's buttons reach 10 studs; a little more covers the height between
; the part and the character's root.
global PROMPT_BUTTON_REACH_STUDS := 13
; Where the cursor may go instead, as fractions of the window from its centre,
; tried in order. All are over the game world, away from the HUD.
global PROMPT_FREE_SPOTS := [[-0.25, 0], [0.25, 0], [-0.25, 0.2], [0.25, 0.2], [0, 0.25]]
global PROMPT_CHECK_AFTER_MISSES := 3
global PROMPT_BUTTON_STATUS := "A game button covers the centre. Clicking beside it."

; Moves the cursor off any player's or vehicle's button before a dig click,
; turning Shift Lock off the first time. Nothing happens while no button is
; drawn, nor in passive mode, where the player may not be using Shift Lock.
AvoidPromptButtons() {
    if (DigRun.passive || !IsPromptButtonShown())
        return
    view := ReadCameraView()
    buttons := view ? PromptButtonsOnScreen(view) : []
    if (!buttons.Length || !IsUnderPromptButton(view, buttons, ClickPointInClient(view)))
        return
    if (!DigRun.freeCursor) {
        Send("{LShift}")
        WaitUntilQpc(QpcMs() + DIG_TURN_SETTLE_MS)
        DigRun.freeCursor := true
        view := ReadCameraView()
        buttons := view ? PromptButtonsOnScreen(view) : []
    }
    spot := FreePromptSpot(view, buttons)
    if (!spot)
        return
    MoveCursorToClient(view, spot)
    LogDigEvent("prompt_button", "", [buttons.Length, Round(spot[1]), Round(spot[2])])
    ShowDigStatus(PROMPT_BUTTON_STATUS)
}

; Turns Shift Lock back on, for a turn, after AvoidPromptButtons turned it off.
RestoreShiftLock() {
    if (!DigRun.freeCursor)
        return
    DigRun.freeCursor := false
    MoveCursorToRobloxCentre()
    Send("{LShift}")
    WaitUntilQpc(QpcMs() + DIG_TURN_SETTLE_MS)
    EnsureShiftLock()
}

; Checked before every dig click, so the folder is looked up once.
IsPromptButtonShown() {
    static prompts := 0
    playerGui := FindPlayerGui()
    if (!IsCachedPath(prompts, playerGui, [PROMPT_BUTTONS_GUI]))
        prompts := FindChildByName(playerGui, PROMPT_BUTTONS_GUI)
    return prompts && ReadChildren(prompts).Length > 0
}

; Where each button within reach is drawn, as its centre in the client area.
PromptButtonsOnScreen(view) {
    centres := []
    mine := ReadRootPosition(GetCharacter())
    if (!mine)
        return centres
    scale := GuiScale(view)
    for part in PromptButtonParts() {
        if (StudsBetween(mine, part.position) > PROMPT_BUTTON_REACH_STUDS)
            continue
        point := ProjectToClient(view, part.position)
        if (point != "")
            centres.Push([point[1] + part.offset[1] * scale[1], point[2] + part.offset[2] * scale[2]])
    }
    return centres
}

; Every other player's root part and every vehicle seat, with where its button
; is drawn from it.
PromptButtonParts() {
    parts := []
    for other in ReadOtherPlayers()
        parts.Push({ position: other.position, offset: TRADE_BUTTON_OFFSET })
    vehicles := FindChildPath(GetWorkspaceRoot(), VEHICLES_PATH)
    if (!vehicles)
        return parts
    for vehicle in ReadChildren(vehicles) {
        for part in ReadChildren(vehicle) {
            seat := HasName(VEHICLE_SEAT_CLASSES, ReadClassName(part)) ? ReadPartFrame(part) : 0
            if (seat)
                parts.Push({ position: seat.position, offset: SEAT_BUTTON_OFFSET })
        }
    }
    return parts
}

; Buttons are sized in GUI pixels, which the window may scale.
GuiScale(view) {
    return [view.clientWidth / view.viewportWidth, view.clientHeight / view.viewportHeight]
}

IsUnderPromptButton(view, buttons, point) {
    scale := GuiScale(view)
    halfWidth := (PROMPT_BUTTON_HALF_WIDTH + PROMPT_BUTTON_MARGIN) * scale[1]
    halfHeight := (PROMPT_BUTTON_HALF_HEIGHT + PROMPT_BUTTON_MARGIN) * scale[2]
    for centre in buttons {
        if (Abs(point[1] - centre[1]) <= halfWidth && Abs(point[2] - centre[2]) <= halfHeight)
            return true
    }
    return false
}

; The first of PROMPT_FREE_SPOTS clear of every button, or "" when none is.
FreePromptSpot(view, buttons) {
    for fraction in PROMPT_FREE_SPOTS {
        spot := [view.clientWidth * (0.5 + fraction[1]), view.clientHeight * (0.5 + fraction[2])]
        if (!IsUnderPromptButton(view, buttons, spot))
            return spot
    }
    return ""
}

ClickPointInClient(view) {
    if (DigRun.freeCursor)
        return CursorInClient(view)
    return [view.clientWidth / 2, view.clientHeight / 2]
}

; Logs whether a button was drawn, how many were in reach, the first one's
; centre, the click point, the Windows cursor and the window size.
LogPromptCheck() {
    view := ReadCameraView()
    if (!view) {
        LogDigEvent("prompt_check", "", ["no_view"])
        return
    }
    buttons := IsPromptButtonShown() ? PromptButtonsOnScreen(view) : ""
    first := (buttons && buttons.Length) ? Round(buttons[1][1]) " " Round(buttons[1][2]) : ""
    click := ClickPointInClient(view)
    cursor := CursorInClient(view)
    LogDigEvent("prompt_check", "", [buttons ? 1 : 0, buttons ? buttons.Length : 0, first
        , Round(click[1]) " " Round(click[2]), Round(cursor[1]) " " Round(cursor[2])
        , view.clientWidth "x" view.clientHeight, DigRun.freeCursor ? 1 : 0])
}

CursorInClient(view) {
    CoordMode("Mouse", "Screen")
    MouseGetPos(&x, &y)
    return [x - view.clientX, y - view.clientY]
}

MoveCursorToClient(view, point) {
    CoordMode("Mouse", "Screen")
    MouseMove(view.clientX + Round(point[1]), view.clientY + Round(point[2]), 0)
}
