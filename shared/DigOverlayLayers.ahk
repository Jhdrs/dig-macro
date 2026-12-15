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

; The overlay layers chosen under Display in Settings (g_OverlayLayers): a dot over
; every other player with its distance and username, boxes round the minigame's parts, and what the run is
; doing (totems, the next spot, the hotbar item in use, the Dig in place spots).

global OVERLAY_LAYERS_TITLE := "Overlay (F3)"
global OVERLAY_OFF_AT_START_TEXT := "Keep the overlay off while digging"
global g_OverlayOffAtStart := false
global OVERLAY_LAYER_CHOICES := [
    { name: "area", section: "Digging", label: "The dig area" },
    { name: "holes", section: "Digging", label: "Holes and places where digging is refused" },
    { name: "players", section: "Players", label: "A dot over every other player, green far away and red close, at the edge when off screen" },
    { name: "playerStuds", section: "Players", label: "Each player's distance in studs, over their dot" },
    { name: "playerNames", section: "Players", label: "Each player's username, between their distance and their dot" },
    { name: "merchant", section: "Server", label: "The Traveling Merchant, where it is and when it leaves" },
    { name: "meteor", section: "Server", label: "The meteor in a Meteor Shower, where it fell and what it holds" },
    { name: "minigame", section: "Run", label: "Boxes round the minigame's parts" },
    { name: "automation", section: "Run", label: "Totems, the next spot, the hotbar item in use and the Dig in place spots" }
]
global OVERLAY_SECTION_GAP := 10

; A player's dot is red at the distance where Player guard pauses, or closer,
; and green at this many times that distance, or farther.
global OVERLAY_PLAYER_FAR_TIMES := 2
global OVERLAY_PLAYER_NEAR_RGB := [255, 60, 60]
global OVERLAY_PLAYER_FAR_RGB := [60, 240, 110]
global OVERLAY_PLAYER_OUTLINE := { color: 0xD0000000, width: 2 }
; The dot stands this far over the root part, above a standing character's head.
global OVERLAY_PLAYER_ABOVE_STUDS := 4
global OVERLAY_PLAYER_DOT_STUDS := 0.6
global OVERLAY_PLAYER_STUDS_PIXELS := 13
global OVERLAY_PLAYER_STUDS_GAP := 3
; A player off the screen: their dot sits this far in from its edge, leaving room
; for the arrow outside it.
global OVERLAY_EDGE_DOT_PIXELS := 8
global OVERLAY_EDGE_ARROW_GAP := 3
global OVERLAY_EDGE_ARROW_LENGTH := 12
global OVERLAY_EDGE_ARROW_HALF_WIDTH := 7
global OVERLAY_EDGE_INSET := 28
global OVERLAY_PLAYER_DOT_PIXELS := [5, 14]
global OVERLAY_KEY_STUDS := 0.5

global OVERLAY_MINIGAME_BOXES := [
    { part: "holder", label: "Holder", color: 0xFFFFFFFF, below: false },
    { part: "hit", label: "Normal Spot", color: 0xFFFFD040, below: false },
    { part: "strong", label: "Sweet Spot", color: 0xFF40F070, below: true },
    { part: "playerBar", label: "Bar", color: 0xFFFF5050, below: true },
    { part: "healthBar", label: "Endurance", color: 0xFF50C0FF, below: false },
    { part: "depth", label: "Depth", color: 0xFFC080FF, below: false }
]
global OVERLAY_BOX_WIDTH := 2

global OVERLAY_TOTEM_PEN := { color: 0xC0C080FF, width: 2 }
global OVERLAY_TOTEM_COLOR := 0xFFC080FF
global OVERLAY_ROUTE_PEN := { color: 0xE0FFFFFF, width: 2.5 }
global OVERLAY_HOTBAR_PEN := { color: 0xFF40F070, width: 3 }
global OVERLAY_ANCHOR_STYLE := { fill: 0xD0FFD040, stripe: 0, edge: 0xFFFFFFFF, edgeWidth: 2, stripeStuds: 0, label: 0xFFFFD040 }
global OVERLAY_FREE_GROUND_STYLE := { fill: 0xD050C0FF, stripe: 0, edge: 0xFFFFFFFF, edgeWidth: 2, stripeStuds: 0, label: 0xFF50C0FF }
global OVERLAY_LABEL_ABOVE_STUDS := 3

; The horn or totem the run is using, shown while it is in hand.
global g_HotbarItemInUse := ""

AddOverlayLayers() {
    g_OverlayExtraLayers.Push({ draw: DrawPlayersLayer, key: PlayersLayerKey })
    g_OverlayExtraLayers.Push({ draw: DrawMerchantLayer, key: MerchantLayerKey })
    g_OverlayExtraLayers.Push({ draw: DrawMeteorLayer, key: MeteorLayerKey })
    g_OverlayExtraLayers.Push({ draw: DrawMinigameLayer, key: MinigameLayerKey })
    g_OverlayExtraLayers.Push({ draw: DrawAutomationLayer, key: AutomationLayerKey })
}

; Using an item holds the thread, so the overlay is drawn at once rather than
; on its timer.
ShowHotbarItemInUse(item) {
    global g_HotbarItemInUse

    g_HotbarItemInUse := item
    if (g_OverlayLayers.automation)
        DrawOverlayFrame()
}

DrawPlayersLayer(painter) {
    if (!IsPlayersLayerOn())
        return
    me := ReadPartFrame(GetRootPart(GetCharacter()))
    nearStuds := PlayerGuardStuds()
    for other in ReadOtherPlayers() {
        studs := me ? StudsBetween(other.position, me.position) : ""
        text := PlayerMarkText(other.name, studs)
        point := [other.position[1], other.position[2] + OVERLAY_PLAYER_ABOVE_STUDS, other.position[3]]
        DrawWorldMark(painter, point, { color: PlayerDotColor(studs, nearStuds), dot: g_OverlayLayers.players, text: text })
    }
}

IsPlayersLayerOn() {
    return g_OverlayLayers.players || g_OverlayLayers.playerStuds || g_OverlayLayers.playerNames
}

; The lines over a player's dot: their distance, then their username nearest it.
PlayerMarkText(name, studs) {
    text := (g_OverlayLayers.playerStuds && studs != "") ? Round(studs) " studs" : ""
    if (!g_OverlayLayers.playerNames)
        return text
    return text = "" ? name : text "`n" name
}

; The distance at which Player guard pauses: the running guard's, or the one it
; would use now.
PlayerGuardStuds() {
    if (DigRun && DigRun.guard)
        return DigRun.guard.studs
    return ReadMaxZoomStuds().studs + PLAYER_GUARD_VIEW_MARGIN_STUDS
}

; A dot over a world point and, over the dot, its text. mark is { color, dot,
; text }: dot says whether the dot is drawn, and text is "" for none. A point
; off the screen, or behind the camera, is shown at the screen's edge with an
; arrow its way.
DrawWorldMark(painter, point, mark) {
    lens := ViewLens(painter.view)
    seen := SeeFromCamera(lens, [point])[1]
    at := seen[3] >= VIEW_NEAR_STUDS ? SeenToClient(lens, seen) : ""
    if (!at || !IsNearClient(painter.view, at, 0)) {
        DrawOffscreenMark(painter, seen, mark)
        return
    }
    radius := Min(Max(lens.scaleY / seen[3] * OVERLAY_PLAYER_DOT_STUDS, OVERLAY_PLAYER_DOT_PIXELS[1]), OVERLAY_PLAYER_DOT_PIXELS[2])
    DrawMarkDotAndLabel(painter, at, radius, mark)
}

DrawMarkDotAndLabel(painter, at, radius, mark) {
    if (mark.dot)
        DrawOverlayDot(painter, at, radius, mark.color, OVERLAY_PLAYER_OUTLINE)
    if (mark.text = "")
        return
    label := TextImage(mark.text, OVERLAY_PLAYER_STUDS_PIXELS, OVERLAY_TEXT_COLOR)
    x := Min(Max(at[1] - label.width / 2, 0), painter.view.clientWidth - label.width)
    y := at[2] - radius - OVERLAY_PLAYER_STUDS_GAP - label.height
    if (y < 0)
        y := at[2] + radius + OVERLAY_PLAYER_STUDS_GAP
    DrawImageAt(painter, label, x, y)
}

; seen is the point in camera space: its right and up say which way to look,
; in front of the camera or behind it.
DrawOffscreenMark(painter, seen, mark) {
    view := painter.view
    direction := EdgeDirection(seen)
    reach := Min((view.clientWidth / 2 - OVERLAY_EDGE_INSET) / Max(Abs(direction[1]), 0.0001)
        , (view.clientHeight / 2 - OVERLAY_EDGE_INSET) / Max(Abs(direction[2]), 0.0001))
    at := [view.clientWidth / 2 + direction[1] * reach, view.clientHeight / 2 + direction[2] * reach]
    DrawEdgeArrow(painter, at, direction, mark.color)
    DrawMarkDotAndLabel(painter, at, OVERLAY_EDGE_DOT_PIXELS, mark)
}

; A unit [x, y] on screen, y down, towards a camera space point. Straight behind
; the camera points down.
EdgeDirection(seen) {
    x := seen[1]
    y := -seen[2]
    length := Sqrt(x * x + y * y)
    return length < 0.0001 ? [0, 1] : [x / length, y / length]
}

; A triangle just past the dot at, pointing along direction.
DrawEdgeArrow(painter, at, direction, color) {
    base := OVERLAY_EDGE_DOT_PIXELS + OVERLAY_EDGE_ARROW_GAP
    tip := base + OVERLAY_EDGE_ARROW_LENGTH
    side := [-direction[2] * OVERLAY_EDGE_ARROW_HALF_WIDTH, direction[1] * OVERLAY_EDGE_ARROW_HALF_WIDTH]
    points := [[at[1] + direction[1] * tip, at[2] + direction[2] * tip]
        , [at[1] + direction[1] * base + side[1], at[2] + direction[2] * base + side[2]]
        , [at[1] + direction[1] * base - side[1], at[2] + direction[2] * base - side[2]]]
    DllCall(GdipProc("GdipFillPolygon"), "Ptr", painter.g, "Ptr", GdipBrush(color), "Ptr", PointsBuffer(points), "Int", points.Length, "Int", 0)
    DrawOverlayOutline(painter, points, OVERLAY_PLAYER_OUTLINE)
}

; From red at nearStuds or closer to green at OVERLAY_PLAYER_FAR_TIMES as far,
; and green when the distance is not known ("").
PlayerDotColor(studs, nearStuds) {
    share := 1
    if (studs != "")
        share := Min(Max((studs - nearStuds) / (nearStuds * (OVERLAY_PLAYER_FAR_TIMES - 1)), 0), 1)
    color := 0xFF
    Loop 3
        color := (color << 8) | Round(OVERLAY_PLAYER_NEAR_RGB[A_Index] + (OVERLAY_PLAYER_FAR_RGB[A_Index] - OVERLAY_PLAYER_NEAR_RGB[A_Index]) * share)
    return color
}

PlayersLayerKey() {
    if (!IsPlayersLayerOn())
        return ""
    key := "players"
    me := ReadPartFrame(GetRootPart(GetCharacter()))
    if (me)
        key .= RoundedPoint(me.position)
    for other in ReadOtherPlayers()
        key .= "," other.name RoundedPoint(other.position)
    return key
}

RoundedPoint(point) {
    text := ""
    for value in point
        text .= "/" Round(value / OVERLAY_KEY_STUDS)
    return text
}

DrawMinigameLayer(painter) {
    parts := OpenMinigameParts()
    if (!parts)
        return
    for box in OVERLAY_MINIGAME_BOXES {
        rect := ReadGuiRect(parts.%box.part%)
        if (rect)
            DrawMinigameBox(painter, rect, box)
    }
}

DrawMinigameBox(painter, rect, box) {
    corners := GuiRectCorners(painter.view, rect)
    DrawOverlayOutline(painter, corners, { color: box.color, width: OVERLAY_BOX_WIDTH })
    label := TextImage(box.label, OVERLAY_TEXT_PIXELS, box.color)
    y := box.below ? corners[4][2] : corners[1][2] - label.height
    DrawImageAt(painter, label, corners[1][1], y)
}

MinigameLayerKey() {
    parts := OpenMinigameParts()
    if (!parts)
        return ""
    key := "minigame"
    for box in OVERLAY_MINIGAME_BOXES {
        rect := ReadGuiRect(parts.%box.part%)
        if (rect)
            key .= Format(",{}/{}/{}/{}", Round(rect.x), Round(rect.y), Round(rect.w), Round(rect.h))
    }
    return key
}

; The minigame's parts while it is open and its layer is chosen, or 0.
OpenMinigameParts() {
    static parts := 0
    if (!g_OverlayLayers.minigame)
        return 0
    parts := ResolveDigParts(parts)
    return parts
}

DrawAutomationLayer(painter) {
    if (!g_OverlayLayers.automation)
        return
    root := ReadPartFrame(GetRootPart(GetCharacter()))
    if (root) {
        ground := root.position[2] - DIG_ROOT_TO_GROUND
        DrawTotemCircles(painter, ground)
        DrawRouteLine(painter, [root.position[1], ground, root.position[3]])
        DrawAnchorSpots(painter, root.position, ground)
    }
    DrawHotbarItemInUse(painter)
}

; Every totem in the server, anyone's, with the circle it works in.
DrawTotemCircles(painter, ground) {
    totems := ReadTotemModels()
    if (totems = "")
        return
    for totem in totems {
        DrawWorldRing(painter, CirclePoints([totem.position[1], ground, totem.position[3]], OVERLAY_FLAT, TOTEM_RADIUS_STUDS), OVERLAY_TOTEM_PEN)
        DrawWorldLabel(painter, totem.name, [totem.position[1], totem.position[2] + OVERLAY_LABEL_ABOVE_STUDS, totem.position[3]], OVERLAY_TOTEM_COLOR)
    }
}

; From the character to the spot the run will dig next.
DrawRouteLine(painter, from) {
    if (DigRun && g_OverlayMarker)
        DrawWorldLine(painter, from, g_OverlayMarker.point, OVERLAY_ROUTE_PEN)
}

; The spot dug over and over, and the free ground turned to for each open.
DrawAnchorSpots(painter, position, ground) {
    if (!DigRun || !DigRun.anchor)
        return
    anchor := DigRun.anchor
    DrawGroundSpot(painter, DigSpotAt(position, anchor.yaw), ground, "Dig spot", OVERLAY_ANCHOR_STYLE)
    if (anchor.freeYaw != "")
        DrawGroundSpot(painter, DigSpotAt(position, anchor.freeYaw), ground, "Free ground", OVERLAY_FREE_GROUND_STYLE)
}

DrawGroundSpot(painter, spot, ground, text, style) {
    DrawPatch(painter, DiscPatch([spot[1], ground, spot[2]], OVERLAY_SPOT_RADIUS, OVERLAY_FLAT), style)
    DrawWorldLabel(painter, text, [spot[1], ground + OVERLAY_LABEL_ABOVE_STUDS / 2, spot[2]], style.label)
}

DrawHotbarItemInUse(painter) {
    item := g_HotbarItemInUse
    rect := item ? ReadGuiRect(item.button) : 0
    if (!rect)
        return
    corners := GuiRectCorners(painter.view, rect)
    DrawOverlayOutline(painter, corners, OVERLAY_HOTBAR_PEN)
    label := TextImage(Format("Using {}", item.name), OVERLAY_TEXT_PIXELS, OVERLAY_HOTBAR_PEN.color)
    DrawImageAt(painter, label, corners[1][1], corners[1][2] - label.height)
}

AutomationLayerKey() {
    if (!g_OverlayLayers.automation)
        return ""
    key := "automation"
    totems := ReadTotemModels()
    if (totems != "") {
        for totem in totems
            key .= "," totem.name RoundedPoint(totem.position)
    }
    if (g_HotbarItemInUse)
        key .= "|" g_HotbarItemInUse.name
    if (DigRun && DigRun.anchor)
        key .= "|" DigRun.anchor.yaw "/" DigRun.anchor.freeYaw
    return key
}

AddOverlayLayerSettings(dialog) {
    group := AddSettingsGroup(dialog, "Section", OVERLAY_LAYERS_TITLE)
    AddOverlayLayerChoices(dialog)
    offAtStart := dialog.AddCheckbox(GroupRow(OVERLAY_SECTION_GAP + 4) " w" DIG_GROUP_INNER_WIDTH (g_OverlayOffAtStart ? " Checked" : ""), OVERLAY_OFF_AT_START_TEXT)
    offAtStart.OnEvent("Click", (control, *) => OnOverlayOffAtStartClicked(control))
    FitSettingsGroup(group, offAtStart)
}

; Each section's title in bold, its layers indented under it.
AddOverlayLayerChoices(dialog) {
    section := ""
    for choice in OVERLAY_LAYER_CHOICES {
        if (choice.section != section) {
            position := (section = "") ? FirstGroupRow() : GroupRow(OVERLAY_SECTION_GAP)
            section := choice.section
            dialog.SetFont("bold")
            dialog.AddText(position " w" DIG_GROUP_INNER_WIDTH, section)
            dialog.SetFont("norm")
        }
        box := dialog.AddCheckbox("xs+" (DIG_GROUP_PADDING + DIG_GROUP_INDENT) " y+4 w" (DIG_GROUP_INNER_WIDTH - DIG_GROUP_INDENT) (g_OverlayLayers.%choice.name% ? " Checked" : ""), choice.label)
        box.OnEvent("Click", OnOverlayLayerClicked.Bind(choice.name))
    }
}

OnOverlayLayerClicked(name, control, *) {
    g_OverlayLayers.%name% := control.Value = 1
    SaveDigSettings()
}

OnOverlayOffAtStartClicked(control) {
    global g_OverlayOffAtStart

    g_OverlayOffAtStart := control.Value = 1
    SaveDigSettings()
}

LoadOverlayLayerSettings(saved) {
    global g_OverlayOffAtStart

    if (saved.HasOwnProp("overlayOffAtStart"))
        g_OverlayOffAtStart := saved.overlayOffAtStart = 1
    if (!saved.HasOwnProp("overlayLayers") || !IsObject(saved.overlayLayers))
        return
    for choice in OVERLAY_LAYER_CHOICES {
        if (saved.overlayLayers.HasOwnProp(choice.name))
            g_OverlayLayers.%choice.name% := saved.overlayLayers.%choice.name% = 1
    }
}
