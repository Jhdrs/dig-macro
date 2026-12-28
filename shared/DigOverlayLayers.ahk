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
; every other player with its distance, location and username, boxes round the minigame's parts, and what the run is
; doing (totems, the next spot, the hotbar item in use, the Dig in place spots).

global OVERLAY_LAYERS_TITLE := "Overlay (F3)"
global OVERLAY_OFF_AT_START_TEXT := "Keep the overlay off while digging"
global g_OverlayOffAtStart := false
global OVERLAY_LAYER_CHOICES := [
    { name: "area", section: "Digging", label: "The dig area" },
    { name: "holes", section: "Digging", label: "Holes and places where digging is refused" },
    { name: "players", section: "Players", label: "A dot over every other player, green far away and red close, at the edge when off screen" },
    { name: "playerStuds", section: "Players", label: "Each player's distance in studs, over their dot" },
    { name: "playerLocations", section: "Players", label: "Each player's location on the map, under their distance" },
    { name: "playerNames", section: "Players", label: "Each player's username, just over their dot" },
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
global OVERLAY_LOCATION_RECHECK_STUDS := 4
; A player off the screen: their dot sits this far in from its edge, leaving room
; for the arrow outside it.
global OVERLAY_EDGE_DOT_PIXELS := 8
global OVERLAY_EDGE_ARROW_GAP := 3
global OVERLAY_EDGE_ARROW_LENGTH := 12
global OVERLAY_EDGE_ARROW_HALF_WIDTH := 7
global OVERLAY_EDGE_INSET := 28
global OVERLAY_PLAYER_DOT_PIXELS := [5, 14]
; A label that would cover another player's dot or label moves out to the first
; free place around its dot, trying these line lengths in pixels and, for each,
; these angles in degrees clockwise from the right, upwards first.
global OVERLAY_LEADER_REACHES := [18, 40, 64]
global OVERLAY_LEADER_ANGLES := [-90, -45, -135, 0, 180, 45, 135, 90]
; Off-screen players' labels: the axis across each side and the one along it,
; and which way is inwards.
global OVERLAY_EDGE_SIDES := [{ across: 1, along: 2, inward: 1 }, { across: 1, along: 2, inward: -1 }
    , { across: 2, along: 1, inward: 1 }, { across: 2, along: 1, inward: -1 }]
global OVERLAY_EDGE_LABEL_REACH := 26
global OVERLAY_EDGE_LABEL_GAP := 4
global OVERLAY_LEADER_SIDE := 0.3
global OVERLAY_LEADER_WIDTH := 2
global OVERLAY_LEADER_OUTLINE := { color: 0xD0000000, width: 4 }
global OVERLAY_LEADER_FRAME_PAD := 4
global OVERLAY_LEADER_FRAME_FILL := 0x90000000
global OVERLAY_RADIANS_PER_DEGREE := 0.0174532925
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
    marks := []
    for other in ReadOtherPlayers() {
        studs := me ? StudsBetween(other.position, me.position) : ""
        mark := { color: PlayerDotColor(studs, nearStuds), dot: g_OverlayLayers.players, text: PlayerMarkText(other, studs) }
        PlaceWorldMark(painter, [other.position[1], other.position[2] + OVERLAY_PLAYER_ABOVE_STUDS, other.position[3]], mark)
        DrawMarkDot(painter, mark)
        marks.Push(mark)
    }
    DrawSpreadLabels(painter, marks)
}

IsPlayersLayerOn() {
    return g_OverlayLayers.players || g_OverlayLayers.playerStuds || g_OverlayLayers.playerLocations || g_OverlayLayers.playerNames
}

; The lines over a player's dot: their distance, their location, then their
; username nearest it.
PlayerMarkText(other, studs) {
    lines := []
    if (g_OverlayLayers.playerStuds && studs != "")
        lines.Push(Round(studs) " studs")
    if (g_OverlayLayers.playerLocations)
        lines.Push(PlayerLocationName(other))
    if (g_OverlayLayers.playerNames)
        lines.Push(other.name)
    text := ""
    for line in lines {
        if (line != "")
            text .= (text = "" ? "" : "`n") line
    }
    return text
}

; Looked up again only once the player has moved OVERLAY_LOCATION_RECHECK_STUDS,
; as a lookup takes about 1 ms on one PC.
PlayerLocationName(other) {
    static known := Map()
    if (known.Has(other.name) && StudsBetween(known[other.name].position, other.position) < OVERLAY_LOCATION_RECHECK_STUDS)
        return known[other.name].name
    name := LocationNameAt(other.position)
    known[other.name] := { position: other.position, name: name }
    return name
}

; The distance at which Player guard pauses: the running guard's, or the one it
; would use now.
PlayerGuardStuds() {
    if (DigRun && DigRun.guard)
        return DigRun.guard.studs
    return ReadMaxZoomStuds().studs + PLAYER_GUARD_VIEW_MARGIN_STUDS
}

; A dot over a world point and, over the dot, its text. mark is { color, dot,
; text }: dot says whether the dot is drawn, and text is "" for none.
DrawWorldMark(painter, point, mark) {
    PlaceWorldMark(painter, point, mark)
    DrawMarkDot(painter, mark)
    if (mark.text = "")
        return
    mark.label := MarkLabelImage(mark)
    spot := LabelSpotAbove(painter.view, mark)
    DrawImageAt(painter, mark.label, spot.x, spot.y)
}

; Sets the mark's client pixel at, its dot's radius and, for a point off the
; screen or behind the camera, edge: the way to it from the screen's edge, where
; the mark is then shown.
PlaceWorldMark(painter, point, mark) {
    lens := ViewLens(painter.view)
    seen := SeeFromCamera(lens, [point])[1]
    at := seen[3] >= VIEW_NEAR_STUDS ? SeenToClient(lens, seen) : ""
    if (at && IsNearClient(painter.view, at, 0)) {
        mark.at := at
        mark.radius := Min(Max(lens.scaleY / seen[3] * OVERLAY_PLAYER_DOT_STUDS, OVERLAY_PLAYER_DOT_PIXELS[1]), OVERLAY_PLAYER_DOT_PIXELS[2])
        mark.edge := ""
        return
    }
    mark.edge := EdgeDirection(seen)
    mark.at := EdgePoint(painter.view, mark.edge)
    mark.radius := OVERLAY_EDGE_DOT_PIXELS
}

EdgePoint(view, direction) {
    reach := Min((view.clientWidth / 2 - OVERLAY_EDGE_INSET) / Max(Abs(direction[1]), 0.0001)
        , (view.clientHeight / 2 - OVERLAY_EDGE_INSET) / Max(Abs(direction[2]), 0.0001))
    return [view.clientWidth / 2 + direction[1] * reach, view.clientHeight / 2 + direction[2] * reach]
}

DrawMarkDot(painter, mark) {
    if (mark.edge)
        DrawEdgeArrow(painter, mark.at, mark.edge, mark.color)
    if (mark.dot)
        DrawOverlayDot(painter, mark.at, mark.radius, mark.color, OVERLAY_PLAYER_OUTLINE)
}

; A text image can be freed by the next one made, once the cache is full, so
; each is drawn before the next is made.
MarkLabelImage(mark) {
    return TextImage(mark.text, OVERLAY_PLAYER_STUDS_PIXELS, OVERLAY_TEXT_COLOR)
}

; Players off the screen have their labels lined up along their side first.
; Every other label goes over its dot unless its dot touches another or the
; label would cover another dot or label; then it moves out to the first free
; place around the dot, framed and joined to it by a line in the dot's colour.
DrawSpreadLabels(painter, marks) {
    taken := []
    for mark in marks {
        if (mark.dot)
            taken.Push(MarkDotBox(mark))
        if (mark.edge)
            taken.Push(EdgeArrowBox(mark))
    }
    for side in OVERLAY_EDGE_SIDES {
        for box in DrawEdgeLabels(painter, EdgeMarksOnSide(painter.view, marks, side), side)
            taken.Push(box)
    }
    for mark in marks
        mark.crowded := mark.dot && IsDotTouchingAnother(mark, marks)
    for mark in marks {
        if (mark.text = "" || mark.HasOwnProp("edgeSide"))
            continue
        mark.label := MarkLabelImage(mark)
        spot := FreeLabelSpot(painter.view, mark, taken)
        if (spot.leader)
            DrawLeaderAndFrame(painter, spot, mark)
        DrawImageAt(painter, mark.label, spot.x + spot.pad, spot.y + spot.pad)
        taken.Push(MarkLabelBox(spot, mark.label))
    }
}

; The labels of the players off one side of the screen stand in a column (a row
; at the top or bottom) a little in from it, in the order of their dots, each
; framed and joined to its dot. Returns the frames' boxes.
DrawEdgeLabels(painter, group, side) {
    for mark in group
        mark.label := MarkLabelImage(mark)
    starts := EdgeLabelStarts(painter.view, group, side)
    boxes := []
    for mark in group {
        spot := EdgeLabelSpot(mark, side, starts[A_Index])
        DrawLeaderAndFrame(painter, spot, mark)
        ; Made again: the image measured above may have been freed since.
        DrawImageAt(painter, MarkLabelImage(mark), spot.x + spot.pad, spot.y + spot.pad)
        boxes.Push(MarkLabelBox(spot, mark.label))
    }
    return boxes
}

; The players with a label whose dot sits on this side's edge, in order along it.
; A dot in a corner goes with the first side that takes it.
EdgeMarksOnSide(view, marks, side) {
    border := side.inward > 0 ? OVERLAY_EDGE_INSET : ViewSize(view, side.across) - OVERLAY_EDGE_INSET
    group := []
    for mark in marks {
        if (!mark.edge || mark.text = "" || mark.HasOwnProp("edgeSide") || Abs(mark.at[side.across] - border) >= 1)
            continue
        mark.edgeSide := side
        InsertByPosition(group, mark, side.along)
    }
    return group
}

InsertByPosition(group, mark, axis) {
    for other in group {
        if (mark.at[axis] < other.at[axis]) {
            group.InsertAt(A_Index, mark)
            return
        }
    }
    group.Push(mark)
}

ViewSize(view, axis) {
    return axis = 1 ? view.clientWidth : view.clientHeight
}

; Where each frame starts along the side: centred on its dot where it can be,
; pushed along past the one before, and back from the screen's end.
EdgeLabelStarts(view, group, side) {
    starts := []
    next := 0
    for mark in group {
        start := Max(mark.at[side.along] - EdgeFrameLength(mark, side) / 2, next)
        starts.Push(start)
        next := start + EdgeFrameLength(mark, side) + OVERLAY_EDGE_LABEL_GAP
    }
    limit := ViewSize(view, side.along)
    Loop group.Length {
        index := group.Length - A_Index + 1
        starts[index] := Max(Min(starts[index], limit - EdgeFrameLength(group[index], side)), 0)
        limit := starts[index] - OVERLAY_EDGE_LABEL_GAP
    }
    return starts
}

EdgeFrameLength(mark, side) {
    size := side.along = 1 ? mark.label.width : mark.label.height
    return size + 2 * OVERLAY_LEADER_FRAME_PAD
}

; The frame stands OVERLAY_EDGE_LABEL_REACH in from the dot, and the line meets
; the middle of its side facing the dot.
EdgeLabelSpot(mark, side, start) {
    pad := OVERLAY_LEADER_FRAME_PAD
    across := side.across = 1 ? mark.label.width + 2 * pad : mark.label.height + 2 * pad
    near := mark.at[side.across] + side.inward * (mark.radius + OVERLAY_EDGE_LABEL_REACH)
    corner := side.inward > 0 ? near : near - across
    end := []
    end.Length := 2
    end[side.across] := near
    end[side.along] := start + EdgeFrameLength(mark, side) / 2
    if (side.across = 1)
        return { x: corner, y: start, pad: pad, leader: [mark.at, end] }
    return { x: start, y: corner, pad: pad, leader: [mark.at, end] }
}

; { x, y, pad, leader }: where the label's top left goes with the room round it
; for a frame, and the line from the dot to it, or "" when it sits over the dot.
; Over the dot, covering others, when no place around it is free.
FreeLabelSpot(view, mark, taken) {
    above := LabelSpotAbove(view, mark)
    if (!mark.crowded && !IsBoxTaken(MarkLabelBox(above, mark.label), taken))
        return above
    for reach in OVERLAY_LEADER_REACHES {
        for angle in OVERLAY_LEADER_ANGLES {
            spot := LeaderLabelSpot(mark, angle, reach)
            box := MarkLabelBox(spot, mark.label)
            if (IsBoxOnClient(view, box) && !IsBoxTaken(box, taken))
                return spot
        }
    }
    return above
}

; Over the dot, or under it at the top of the screen.
LabelSpotAbove(view, mark) {
    x := Min(Max(mark.at[1] - mark.label.width / 2, 0), view.clientWidth - mark.label.width)
    y := mark.at[2] - mark.radius - OVERLAY_PLAYER_STUDS_GAP - mark.label.height
    if (y < 0)
        y := mark.at[2] + mark.radius + OVERLAY_PLAYER_STUDS_GAP
    return { x: x, y: y, pad: 0, leader: "" }
}

; angle is in degrees clockwise from the right, and reach the line's length
; past the dot. The label's frame meets the line's end with its nearest side.
LeaderLabelSpot(mark, angle, reach) {
    direction := [Cos(angle * OVERLAY_RADIANS_PER_DEGREE), Sin(angle * OVERLAY_RADIANS_PER_DEGREE)]
    start := [mark.at[1] + direction[1] * mark.radius, mark.at[2] + direction[2] * mark.radius]
    end := [start[1] + direction[1] * reach, start[2] + direction[2] * reach]
    pad := OVERLAY_LEADER_FRAME_PAD
    x := end[1] + LabelShift(direction[1], mark.label.width + 2 * pad)
    y := end[2] + LabelShift(direction[2], mark.label.height + 2 * pad)
    return { x: x, y: y, pad: pad, leader: [mark.at, end] }
}

; How far back from the line's end the label starts along one axis.
LabelShift(component, size) {
    if (component > OVERLAY_LEADER_SIDE)
        return 0
    if (component < -OVERLAY_LEADER_SIDE)
        return -size
    return -size / 2
}

MarkDotBox(mark) {
    return [mark.at[1] - mark.radius, mark.at[2] - mark.radius, mark.radius * 2, mark.radius * 2]
}

; Round the arrow past a dot at the screen's edge.
EdgeArrowBox(mark) {
    along := OVERLAY_EDGE_DOT_PIXELS + OVERLAY_EDGE_ARROW_GAP + OVERLAY_EDGE_ARROW_LENGTH / 2
    half := Max(OVERLAY_EDGE_ARROW_LENGTH / 2, OVERLAY_EDGE_ARROW_HALF_WIDTH)
    centre := [mark.at[1] + mark.edge[1] * along, mark.at[2] + mark.edge[2] * along]
    return [centre[1] - half, centre[2] - half, half * 2, half * 2]
}

IsDotTouchingAnother(mark, marks) {
    for other in marks {
        if (other != mark && other.dot && IsBoxTaken(MarkDotBox(mark), [MarkDotBox(other)]))
            return true
    }
    return false
}

MarkLabelBox(spot, label) {
    return [spot.x, spot.y, label.width + 2 * spot.pad, label.height + 2 * spot.pad]
}

IsBoxOnClient(view, box) {
    return box[1] >= 0 && box[2] >= 0 && box[1] + box[3] <= view.clientWidth && box[2] + box[4] <= view.clientHeight
}

IsBoxTaken(box, taken) {
    for other in taken {
        if (box[1] < other[1] + other[3] && other[1] < box[1] + box[3] && box[2] < other[2] + other[4] && other[2] < box[2] + box[4])
            return true
    }
    return false
}

; The line runs from the dot's centre, and the dot is drawn again over it and
; over any dot that covered it.
DrawLeaderAndFrame(painter, spot, mark) {
    leader := spot.leader
    box := MarkLabelBox(spot, mark.label)
    DllCall(GdipProc("GdipFillRectangle"), "Ptr", painter.g, "Ptr", GdipBrush(OVERLAY_LEADER_FRAME_FILL), "Float", box[1], "Float", box[2], "Float", box[3], "Float", box[4])
    for pen in [OVERLAY_LEADER_OUTLINE, { color: mark.color, width: OVERLAY_LEADER_WIDTH }] {
        DllCall(GdipProc("GdipDrawLine"), "Ptr", painter.g, "Ptr", GdipPen(pen.color, pen.width)
            , "Float", leader[1][1], "Float", leader[1][2], "Float", leader[2][1], "Float", leader[2][2])
        DllCall(GdipProc("GdipDrawRectangle"), "Ptr", painter.g, "Ptr", GdipPen(pen.color, pen.width), "Float", box[1], "Float", box[2], "Float", box[3], "Float", box[4])
    }
    if (mark.dot)
        DrawOverlayDot(painter, mark.at, mark.radius, mark.color, OVERLAY_PLAYER_OUTLINE)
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
