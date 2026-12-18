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

; When a feed is applied (once per Roblox update), each offset the macro reads
; is checked against the running game. One that fails is found again from how
; its value behaves, the candidate nearest the feed's value, since an update
; shifts a layout by a little; one with no clear candidate is set to 0, which
; ApplyParsedOffsets leaves out, so the feature reading it says it cannot. A
; check that needs something not there yet (the character, the GUI) keeps the
; feed's value. The fixes are written into the feed, so the saved copy carries
; them. Theo's feed, for one, sends AbsoluteSize as 0 and GuiObject.Visible at
; another field (1840 against the real 837 on version-2c6fd5e09aaf4cfa).

global OFFSETS_SCAN_BYTES := 0x1000
; The most bytes a check reads at one offset: a CFrame's 12 floats.
global OFFSETS_CHECK_BYTES := 48
; AbsoluteSize is the Vector2 right after AbsolutePosition.
global OFFSETS_VECTOR2_BYTES := 8
global OFFSETS_MIN_SCREEN_PIXELS := 100
global OFFSETS_MAX_SCREEN_PIXELS := 20000
; A ScreenGui starts at the top left corner, or above it by the top bar's inset.
global OFFSETS_MAX_GUI_INSET := 100
; Visible is a byte that is only ever 0 or 1, 1 on most GUI objects and 0 on
; some. Measured on 414 objects of DIG's PlayerGui, three bytes fit that; the one
; nearest the last good value is taken, or the value measured on that version
; when there is no earlier one.
global OFFSETS_KNOWN_VISIBLE := 837
global OFFSETS_VISIBLE_SCAN_BYTES := 2400
global OFFSETS_VISIBLE_SAMPLE := 400
global OFFSETS_VISIBLE_MIN_SAMPLE := 50
global OFFSETS_VISIBLE_MIN_HIDDEN := 0.02
global OFFSETS_GUI_OBJECT_CLASSES := "^(Frame|TextLabel|TextButton|ImageLabel|ImageButton|ScrollingFrame|TextBox|CanvasGroup)$"
; A UDim2 is { X.Scale float, X.Offset int, Y.Scale float, Y.Offset int }. Its
; field is the one that, with the parent's absolute rectangle, gives the
; object's own for most objects: measured 232 of 302 for Size and 234 for
; Position, the next best 73.
global OFFSETS_UDIM2_BYTES := 16
global OFFSETS_UDIM_MIN_SHARE := 0.5
global OFFSETS_UDIM_PIXELS := 1.5
global OFFSETS_UDIM_MAX_SCALE := 100
global OFFSETS_UDIM_MAX_OFFSET := 20000
global OFFSETS_ANCHORS := [0, 0.5, 1]
global OFFSETS_TEXT_SCAN_BYTES := 0x1000
; The fields the repair checks against the game that the macro needs, as the
; feed names them, so a build that ends without one is reported. The zoom is
; checked too but has a default.
global OFFSETS_CHECKED_FIELDS := [
    ["Player", "LocalPlayer"], ["Player", "ModelInstance"], ["Workspace", "CurrentCamera"],
    ["BasePart", "Primitive"], ["BasePart", "Shape"],
    ["Primitive", "Rotation"], ["Primitive", "Position"], ["Primitive", "Size"],
    ["Camera", "Rotation"], ["Camera", "Position"], ["Camera", "FieldOfView"], ["Camera", "ViewportSize"],
    ["Humanoid", "Walkspeed"], ["Humanoid", "AutoRotate"], ["Misc", "Value"],
    ["GuiBase2D", "AbsolutePosition"], ["GuiBase2D", "AbsoluteSize"],
    ["GuiObject", "Visible"], ["GuiObject", "Position"], ["GuiObject", "Size"], ["GuiObject", "Text"]
]

; previous is the feed that last worked, or "" when there is none.
RepairOffsets(parsed, previous) {
    section := FeedSection(parsed)
    FillMissingOffsets(section, previous)
    FillMissingOffsets(section, ReadOffsetsFile(SHIPPED_OFFSETS_PATH))
    RepairWorldOffsets(parsed)
    playerGui := FindPlayerGui()
    RepairAbsolutePosition(section, playerGui)
    RepairAbsoluteSize(section, playerGui)
    snapshots := SnapshotGuiObjects(playerGui)
    RepairVisible(section, snapshots, previous ? FeedValue(FeedSection(previous), "GuiObject", "Visible") : 0)
    RepairFrameUDims(section, snapshots)
    RepairText(section, FindMoneyLabel())
    ApplyParsedOffsets(parsed)
}

; A checked field the feed sends as 0 starts from where source, an earlier
; build, had it: an update moves few fields, and each is checked after this.
; With nothing to start from, a field with more than one candidate stays 0. The
; feed for version-a6be0dc9d0dd480e sent Camera Rotation and Position as 0,
; though they had not moved, and the camera has three CFrames. Only checked
; fields are filled: a 0 can be right, as Instance.Name is next to
; NameContainer on that version.
FillMissingOffsets(section, source) {
    if (!source)
        return
    previous := FeedSection(source)
    for checked in OFFSETS_CHECKED_FIELDS {
        category := FeedCategory(section, checked[1])
        earlier := FeedValue(previous, checked[1], checked[2])
        if (earlier && !category.Get(checked[2], 0))
            category[checked[2]] := earlier
    }
}

; Tells the window which offset is being checked.
NoteOffsetCheck(category, field) {
    NoteOffsetsProgress(OFFSETS_FINDING, Format("Checking the {}.{} offset...", category, field))
}

; A pointer field of place.owner whose target passes test(pointer).
RepairPointerField(section, place, test) {
    NoteOffsetCheck(place.category, place.field)
    if (!place.owner)
        return
    category := FeedCategory(section, place.category)
    current := category.Get(place.field, 0)
    target := current ? ReadPointer(place.owner + current) : 0
    if (IsValidUserPointer(target) && test(target))
        return
    found := PointerOffsetsPassing(place.owner, test)
    ; An empty field with nothing passing anywhere points at nothing yet, as a
    ; player's Character before it spawns (a tester on the title screen), so the
    ; feed's offset stands.
    if (!found.Length && current && !target)
        return
    category[place.field] := NearestOffset(found, current)
}

PointerOffsetsPassing(owner, test) {
    found := []
    block := ReadBytes(owner, OFFSETS_SCAN_BYTES)
    if (!block)
        return found
    at := 0
    while (at < OFFSETS_SCAN_BYTES) {
        target := NumGet(block, at, "UPtr")
        if (IsValidUserPointer(target) && test(target))
            found.Push(at)
        at += A_PtrSize
    }
    return found
}

; A field of place.owner whose bytes pass test(block, offset).
RepairBlockField(section, place, test) {
    NoteOffsetCheck(place.category, place.field)
    block := place.owner ? ReadBytes(place.owner, OFFSETS_SCAN_BYTES) : 0
    if (!block)
        return
    category := FeedCategory(section, place.category)
    current := category.Get(place.field, 0)
    if (IsCheckableOffset(current) && test(block, current))
        return
    found := []
    Loop (OFFSETS_SCAN_BYTES - OFFSETS_CHECK_BYTES) // 4 {
        if (test(block, (A_Index - 1) * 4))
            found.Push((A_Index - 1) * 4)
    }
    category[place.field] := NearestOffset(found, current)
}

; For a value with nothing to tell it from its neighbours: it moves by
; place.shift, what a sure field next to it moved by, since an update that adds
; a field moves everything after it alike; a failing one is set to 0 rather
; than guessed.
CheckBlockField(section, place, test) {
    NoteOffsetCheck(place.category, place.field)
    block := place.owner ? ReadBytes(place.owner, OFFSETS_SCAN_BYTES) : 0
    if (!block)
        return
    category := FeedCategory(section, place.category)
    current := category.Get(place.field, 0)
    if (current)
        current += place.shift
    category[place.field] := (IsCheckableOffset(current) && test(block, current)) ? current : 0
}

; How far a repair moved a field that was at before, or 0 when it did not
; move or was dropped.
FieldShift(section, place, before) {
    after := FeedValue(section, place.category, place.field)
    return (before && after) ? after - before : 0
}

IsCheckableOffset(offset) {
    return offset > 0 && offset + OFFSETS_CHECK_BYTES <= OFFSETS_SCAN_BYTES
}

; The offset nearest to near, or 0 when two are as near, or when there is no
; near to go by and more than one.
NearestOffset(offsets, near) {
    if (!near)
        return offsets.Length = 1 ? offsets[1] : 0
    best := 0
    tied := false
    for offset in offsets {
        if (best && Abs(offset - near) = Abs(best - near)) {
            tied := true
        } else if (!best || Abs(offset - near) < Abs(best - near)) {
            best := offset
            tied := false
        }
    }
    return tied ? 0 : best
}

; A ScreenGui alone passes at 0xF4 and at 0x290 on version-a6be0dc9d0dd480e,
; and a tester's PC kept 0x290, where every button reads as 0x0 and Auto Sell
; could not click. The money label, a button-sized object, tells them apart once
; the game has drawn it.
RepairAbsolutePosition(section, playerGui) {
    screenGui := playerGui ? FindChildByClass(playerGui, "ScreenGui") : 0
    label := FindMoneyLabel()
    guiBase := FeedCategory(section, "GuiBase2D")
    before := guiBase.Get("AbsolutePosition", 0)
    RepairBlockField(section, { category: "GuiBase2D", field: "AbsolutePosition", owner: screenGui }
        , (block, offset) => IsScreenCornerAt(block, offset) && IsScreenSizeAt(screenGui, offset + OFFSETS_VECTOR2_BYTES) && IsGuiRectAt(label, offset))
    if (guiBase.Get("AbsolutePosition", 0) != before)
        guiBase["AbsoluteSize"] := 0
}

; A position and a size on screen at offset in guiObject, or no guiObject to
; read. Written so that NaN, which fails every comparison, fails the check too.
IsGuiRectAt(guiObject, offset) {
    if (!guiObject)
        return true
    try {
        rect := ReadFloats(guiObject + offset, 4)
    } catch {
        return false
    }
    for index, value in rect {
        low := index <= 2 ? -OFFSETS_MAX_SCREEN_PIXELS : 1
        if (!(value >= low && value <= OFFSETS_MAX_SCREEN_PIXELS))
            return false
    }
    return true
}

IsScreenCornerAt(block, offset) {
    x := NumGet(block, offset, "Float")
    y := NumGet(block, offset + 4, "Float")
    return Abs(x) <= 1 && Abs(y) <= OFFSETS_MAX_GUI_INSET
}

; A ScreenGui passes the size check at more than one offset: on
; version-a6be0dc9d0dd480e at 0xFC and at 0x298, which reads 0x0 on every Frame,
; and a tester's PC could not find the Sell Inventory button. AbsoluteSize has
; followed AbsolutePosition on every build seen, so that place wins when it passes.
RepairAbsoluteSize(section, playerGui) {
    NoteOffsetCheck("GuiBase2D", "AbsoluteSize")
    guiBase := FeedCategory(section, "GuiBase2D")
    position := guiBase.Get("AbsolutePosition", 0)
    besidePosition := position ? position + OFFSETS_VECTOR2_BYTES : 0
    if (!guiBase.Get("AbsoluteSize", 0))
        guiBase["AbsoluteSize"] := besidePosition
    screenGui := playerGui ? FindChildByClass(playerGui, "ScreenGui") : 0
    if (!screenGui)
        return
    if (IsScreenSizeAt(screenGui, besidePosition))
        guiBase["AbsoluteSize"] := besidePosition
    else if (!IsScreenSizeAt(screenGui, guiBase.Get("AbsoluteSize", 0)))
        guiBase["AbsoluteSize"] := 0
}

; A ScreenGui covers the game's view, so its size is a screen's worth of pixels.
; Written so that NaN, which fails every comparison, fails the check too.
IsScreenSizeAt(screenGui, offset) {
    if (offset <= 0)
        return false
    try {
        size := ReadFloats(screenGui + offset, 2)
    } catch {
        return false
    }
    for pixels in size {
        if (!(pixels >= OFFSETS_MIN_SCREEN_PIXELS && pixels <= OFFSETS_MAX_SCREEN_PIXELS))
            return false
    }
    return true
}

; Without enough GUI on screen to tell, the last good value is kept.
RepairVisible(section, snapshots, previousVisible) {
    NoteOffsetCheck("GuiObject", "Visible")
    guiObject := FeedCategory(section, "GuiObject")
    if (snapshots.Length < OFFSETS_VISIBLE_MIN_SAMPLE) {
        if (previousVisible)
            guiObject["Visible"] := previousVisible
        return
    }
    if (LooksLikeVisible(snapshots, guiObject.Get("Visible", 0)))
        return
    guiObject["Visible"] := FindVisibleOffset(snapshots, previousVisible ? previousVisible : OFFSETS_KNOWN_VISIBLE)
}

FindVisibleOffset(snapshots, nearTo) {
    best := 0
    Loop OFFSETS_VISIBLE_SCAN_BYTES - 1 {
        offset := A_Index
        if (!LooksLikeVisible(snapshots, offset))
            continue
        if (!best || Abs(offset - nearTo) < Abs(best - nearTo))
            best := offset
    }
    return best
}

LooksLikeVisible(snapshots, offset) {
    if (offset <= 0 || offset >= OFFSETS_VISIBLE_SCAN_BYTES)
        return false
    shown := 0
    for snapshot in snapshots {
        value := NumGet(snapshot.own, offset, "UChar")
        if (value > 1)
            return false
        shown += value
    }
    hidden := snapshots.Length - shown
    return shown > snapshots.Length / 2 && hidden >= snapshots.Length * OFFSETS_VISIBLE_MIN_HIDDEN
}

; The first bytes of up to OFFSETS_VISIBLE_SAMPLE GUI objects under PlayerGui,
; and of each one's parent: [{ own, parent }].
SnapshotGuiObjects(playerGui) {
    snapshots := []
    pending := playerGui ? [playerGui] : []
    while (pending.Length && snapshots.Length < OFFSETS_VISIBLE_SAMPLE) {
        parent := pending.RemoveAt(1)
        parentBytes := ""
        for child in ReadChildren(parent) {
            pending.Push(child)
            if (!RegExMatch(ReadClassName(child), OFFSETS_GUI_OBJECT_CLASSES))
                continue
            if (parentBytes = "")
                parentBytes := ReadBytes(parent, OFFSETS_VISIBLE_SCAN_BYTES)
            ownBytes := ReadBytes(child, OFFSETS_VISIBLE_SCAN_BYTES)
            if (ownBytes)
                snapshots.Push({ own: ownBytes, parent: parentBytes })
        }
    }
    return snapshots
}

RepairFrameUDims(section, snapshots) {
    guiBase := FeedCategory(section, "GuiBase2D")
    rects := GuiRects(snapshots, guiBase.Get("AbsolutePosition", 0), guiBase.Get("AbsoluteSize", 0))
    if (rects.Length < OFFSETS_VISIBLE_MIN_SAMPLE)
        return
    guiObject := FeedCategory(section, "GuiObject")
    RepairUDim(guiObject, "Size", { rects: rects, fits: SizeFitsUDim })
    RepairUDim(guiObject, "Position", { rects: rects, fits: PositionFitsUDim })
}

; Each object's absolute rectangle and its parent's, with its bytes, for the
; objects whose parent has a size.
GuiRects(snapshots, positionOffset, sizeOffset) {
    rects := []
    if (!positionOffset || !sizeOffset || Max(positionOffset, sizeOffset) + OFFSETS_VECTOR2_BYTES > OFFSETS_VISIBLE_SCAN_BYTES)
        return rects
    for snapshot in snapshots {
        if (!snapshot.parent)
            continue
        rect := { own: snapshot.own, x: NumGet(snapshot.own, positionOffset, "Float"), y: NumGet(snapshot.own, positionOffset + 4, "Float")
            , w: NumGet(snapshot.own, sizeOffset, "Float"), h: NumGet(snapshot.own, sizeOffset + 4, "Float")
            , px: NumGet(snapshot.parent, positionOffset, "Float"), py: NumGet(snapshot.parent, positionOffset + 4, "Float")
            , pw: NumGet(snapshot.parent, sizeOffset, "Float"), ph: NumGet(snapshot.parent, sizeOffset + 4, "Float") }
        if (rect.pw >= 1 && rect.ph >= 1)
            rects.Push(rect)
    }
    return rects
}

RepairUDim(guiObject, field, check) {
    NoteOffsetCheck("GuiObject", field)
    current := guiObject.Get(field, 0)
    if (current > 0 && UDimShare(check, current) >= OFFSETS_UDIM_MIN_SHARE)
        return
    found := []
    Loop (OFFSETS_VISIBLE_SCAN_BYTES - OFFSETS_UDIM2_BYTES) // 4 {
        if (UDimShare(check, (A_Index - 1) * 4) >= OFFSETS_UDIM_MIN_SHARE)
            found.Push((A_Index - 1) * 4)
    }
    guiObject[field] := NearestOffset(found, current)
}

; The share of rectangles whose UDim2 at offset gives their own rectangle.
UDimShare(check, offset) {
    if (offset + OFFSETS_UDIM2_BYTES > OFFSETS_VISIBLE_SCAN_BYTES)
        return 0
    fits := check.fits
    fitting := 0
    for rect in check.rects {
        udim := UDim2InBlock(rect.own, offset)
        if (udim && fits(rect, udim))
            fitting += 1
    }
    return fitting / check.rects.Length
}

; { sx, ox, sy, oy }, or "" when the bytes are not a believable UDim2 or are
; all zero, which would fit any rectangle at its parent's corner.
UDim2InBlock(block, offset) {
    udim := { sx: NumGet(block, offset, "Float"), ox: NumGet(block, offset + 4, "Int"), sy: NumGet(block, offset + 8, "Float"), oy: NumGet(block, offset + 12, "Int") }
    if (!(Abs(udim.sx) < OFFSETS_UDIM_MAX_SCALE && Abs(udim.sy) < OFFSETS_UDIM_MAX_SCALE))
        return ""
    if (Abs(udim.ox) > OFFSETS_UDIM_MAX_OFFSET || Abs(udim.oy) > OFFSETS_UDIM_MAX_OFFSET)
        return ""
    return (udim.sx || udim.ox || udim.sy || udim.oy) ? udim : ""
}

SizeFitsUDim(rect, udim) {
    return Abs(udim.sx * rect.pw + udim.ox - rect.w) < OFFSETS_UDIM_PIXELS && Abs(udim.sy * rect.ph + udim.oy - rect.h) < OFFSETS_UDIM_PIXELS
}

; The AnchorPoint is not read, so the common ones are allowed on each axis.
PositionFitsUDim(rect, udim) {
    return IsAnchoredAt(rect.px + udim.sx * rect.pw + udim.ox, rect.x, rect.w) && IsAnchoredAt(rect.py + udim.sy * rect.ph + udim.oy, rect.y, rect.h)
}

IsAnchoredAt(placed, actual, size) {
    for anchor in OFFSETS_ANCHORS {
        if (Abs(placed - anchor * size - actual) < OFFSETS_UDIM_PIXELS)
            return true
    }
    return false
}

; The money label always shows an amount, so Text is the field that reads one.
; Text has copies a few bytes on (ContentText and others), which read the same.
RepairText(section, moneyLabel) {
    NoteOffsetCheck("GuiObject", "Text")
    if (!moneyLabel)
        return
    guiObject := FeedCategory(section, "GuiObject")
    current := guiObject.Get("Text", 0)
    if (current && ParseMoney(ReadTextAt(moneyLabel + current)) != "")
        return
    found := []
    Loop OFFSETS_TEXT_SCAN_BYTES // A_PtrSize {
        offset := (A_Index - 1) * A_PtrSize
        if (ParseMoney(ReadTextAt(moneyLabel + offset)) != "")
            found.Push(offset)
    }
    guiObject["Text"] := NearestOffset(found, current)
}

FeedSection(parsed) {
    return parsed.Has("Offsets") ? parsed["Offsets"] : parsed["offsets"]
}

FeedValue(section, category, field) {
    return section.Has(category) ? section[category].Get(field, 0) : 0
}

FeedCategory(section, category) {
    if (!section.Has(category))
        section[category] := Map()
    return section[category]
}
