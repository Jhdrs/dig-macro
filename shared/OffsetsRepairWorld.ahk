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

; The checks of OffsetsRepair for the players, the camera, the character's parts
; and the game's rule values. Measured on version-2c6fd5e09aaf4cfa, each pointer
; check and the root part's size passed at one offset only, the feed's; a
; rotation matrix passed at five offsets of the camera and two of a part's
; primitive, so those take the one nearest the feed's.

; A CFrame is a 3x3 rotation, row by row, then the position.
global OFFSETS_CFRAME_POSITION_AFTER := 36
global OFFSETS_ROTATION_TOLERANCE := 0.01
global OFFSETS_MAX_COORDINATE := 1e7
; Every Roblox character's HumanoidRootPart is a 2 x 2 x 1 block.
global OFFSETS_ROOT_PART_SIZE := [2, 2, 1]
global OFFSETS_SIZE_TOLERANCE := 0.001
global OFFSETS_PART_TYPE_BLOCK := 1
global OFFSETS_PART_TYPE_LAST := 4
; Parts read from the workspace to tell Shape from its neighbours.
global OFFSETS_SHAPE_SAMPLE_PARTS := 300
global OFFSETS_SHAPE_SAMPLE_DEPTH := 6
global OFFSETS_VIEWPORT_TOLERANCE := 1
global OFFSETS_MAX_VIEWPORT_PIXELS := 16384
global OFFSETS_UNSCALED_DPI := 96
; How far a size, scaled back to screen pixels, may be from a whole number.
global OFFSETS_WHOLE_PIXEL_SLACK := 0.01
; The Focus sits on the character's head, 1.5 studs above its root part. The
; camera looked at the root within 4 degrees from 12.8 studs away (one PC).
global OFFSETS_CAMERA_MIN_STUDS := 3
global OFFSETS_CAMERA_MIN_AIM := 0.9
; FieldOfView is kept in radians, and Roblox allows 1 to 120 degrees.
global OFFSETS_MIN_FOV := 0.0174
global OFFSETS_MAX_FOV := 2.0944
global OFFSETS_MIN_WALK_SPEED := 0.01
global OFFSETS_MAX_WALK_SPEED := 1000
; From WalkSpeed to its copy, WalkspeedCheck, on version-2c6fd5e09aaf4cfa and
; version-a6be0dc9d0dd480e.
global OFFSETS_WALK_SPEED_COPY_GAP := 0x1D4
global OFFSETS_MAX_RULE_NUMBER := 1e12
global OFFSETS_RULE_SCAN_BYTES := 0x200
; Player.MaxZoomDistance is followed by MinZoomDistance, 0.5 in DIG as in Roblox's
; defaults. On version-70bb79661b974de9 the pair moved from 0x370 to 0x3A0, and
; 0x380 held another pair (54, 1) nearer the old place, so the minimum is matched
; exactly. Without a match the guards use Roblox's default zoom.
global OFFSETS_MIN_ZOOM_STUDS := 0.5

; Applies the feed as it goes: each step reads through the ones before it.
RepairWorldOffsets(parsed) {
    section := FeedSection(parsed)
    players := GetPlayers()
    RepairPointerField(section, { category: "Player", field: "LocalPlayer", owner: players }
        , (target) => ReadParent(target) = players && FindChildByClass(target, "PlayerGui"))
    if (!FeedValue(section, "Player", "LocalPlayer"))
        throw Error("Cannot find your player in the game. Wait until you have joined a server.")
    ApplyParsedOffsets(parsed)
    RepairCharacterPointer(section, GetLocalPlayer())
    RepairBlockField(section, { category: "Player", field: "MaxZoomDistance", owner: GetLocalPlayer() }, IsZoomRangeAt)
    workspace := GetWorkspaceRoot()
    RepairPointerField(section, { category: "Workspace", field: "CurrentCamera", owner: workspace }
        , (target) => ReadParent(target) = workspace && ReadClassName(target) = "Camera")
    ApplyParsedOffsets(parsed)
    character := GetCharacter()
    RepairPartOffsets(section, GetRootPart(character))
    ApplyParsedOffsets(parsed)
    RepairCameraOffsets(section, GetCurrentCamera(), ReadRootPosition(character))
    RepairHumanoidOffsets(section, character ? FindChildByClass(character, "Humanoid") : 0)
    RepairRuleValueOffset(section, FindChildPath(GetDataModel(), WORLD_RULES_PATH))
    ApplyParsedOffsets(parsed)
}

; The character's root part position, or "" when it cannot be read.
ReadRootPosition(character) {
    rootPart := GetRootPart(character)
    if (!rootPart || !OFFSETS.Has("PartPrimitive") || !OFFSETS.Has("PrimitivePosition"))
        return ""
    rootPrimitive := ReadPointer(rootPart + (OFFSETS["PartPrimitive"] + 0))
    block := IsValidUserPointer(rootPrimitive) ? ReadBytes(rootPrimitive + (OFFSETS["PrimitivePosition"] + 0), 12) : 0
    if (!block)
        return ""
    return [NumGet(block, 0, "Float"), NumGet(block, 4, "Float"), NumGet(block, 8, "Float")]
}

RepairCharacterPointer(section, player) {
    name := player ? ReadInstanceName(player) : ""
    RepairPointerField(section, { category: "Player", field: "ModelInstance", owner: player }
        , (target) => ReadInstanceName(target) = name && FindChildByClass(target, "Humanoid"))
}

RepairPartOffsets(section, rootPart) {
    if (!rootPart)
        return
    pointerPlace := { category: "BasePart", field: "Primitive", owner: rootPart }
    before := FeedValue(section, "BasePart", "Primitive")
    RepairPointerField(section, pointerPlace, IsRootPrimitive)
    RepairPartShape(section, rootPart, FieldShift(section, pointerPlace, before))
    primitiveOffset := FeedValue(section, "BasePart", "Primitive")
    rootPrimitive := primitiveOffset ? ReadPointer(rootPart + primitiveOffset) : 0
    if (!IsValidUserPointer(rootPrimitive))
        return
    RepairBlockField(section, { category: "Primitive", field: "Size", owner: rootPrimitive }, IsRootPartSizeAt)
    RepairFrameFields(section, "Primitive", rootPrimitive)
}

; Shape kept its place next to Primitive until version-70bb79661b974de9 moved it
; from 0x1A0 to 0x1C0 alone. When it is not where Primitive says, it is
; searched for: the root part is a Block, and across the world's parts only a
; PartType takes values past 0 and 1 and none past CornerWedge. There, 1500
; parts read Block, Cylinder or Wedge at 0x1C0 and no other offset passed.
RepairPartShape(section, rootPart, shift) {
    known := FeedValue(section, "BasePart", "Shape")
    CheckBlockField(section, { category: "BasePart", field: "Shape", owner: rootPart, shift: shift }
        , (block, offset) => NumGet(block, offset, "UChar") = OFFSETS_PART_TYPE_BLOCK)
    if (FeedValue(section, "BasePart", "Shape"))
        return
    rootBlock := ReadBytes(rootPart, OFFSETS_SCAN_BYTES)
    if (!rootBlock)
        return
    blocks := []
    for part in SampleWorldParts(GetWorkspaceRoot(), OFFSETS_SHAPE_SAMPLE_DEPTH, [])
        if (block := ReadBytes(part, OFFSETS_SCAN_BYTES))
            blocks.Push(block)
    found := []
    Loop (OFFSETS_SCAN_BYTES - OFFSETS_CHECK_BYTES) // 4 {
        offset := (A_Index - 1) * 4
        if (NumGet(rootBlock, offset, "UChar") = OFFSETS_PART_TYPE_BLOCK && IsPartTypeColumn(blocks, offset))
            found.Push(offset)
    }
    FeedCategory(section, "BasePart")["Shape"] := NearestOffset(found, known)
}

; Up to OFFSETS_SHAPE_SAMPLE_PARTS Parts under node, depth levels down.
SampleWorldParts(node, depth, parts) {
    if (!node || depth = 0)
        return parts
    for child in ReadChildren(node) {
        if (parts.Length >= OFFSETS_SHAPE_SAMPLE_PARTS)
            break
        if (ReadClassName(child) = "Part")
            parts.Push(child)
        SampleWorldParts(child, depth - 1, parts)
    }
    return parts
}

IsPartTypeColumn(blocks, offset) {
    pastBoolean := false
    for block in blocks {
        value := NumGet(block, offset, "UChar")
        if (value > OFFSETS_PART_TYPE_LAST)
            return false
        if (value > 1)
            pastBoolean := true
    }
    return pastBoolean
}

IsRootPrimitive(target) {
    block := ReadBytes(target, OFFSETS_SCAN_BYTES)
    return block && HasOffsetPassing(block, IsRootPartSizeAt) && HasOffsetPassing(block, IsFrameAt)
}

HasOffsetPassing(block, test) {
    Loop (OFFSETS_SCAN_BYTES - OFFSETS_CHECK_BYTES) // 4 {
        if (test(block, (A_Index - 1) * 4))
            return true
    }
    return false
}

IsRootPartSizeAt(block, offset) {
    for size in OFFSETS_ROOT_PART_SIZE {
        if (Abs(NumGet(block, offset + (A_Index - 1) * 4, "Float") - size) > OFFSETS_SIZE_TOLERANCE)
            return false
    }
    return true
}

; Rotation and Position of a CFrame field. A rotation found again brings the
; position that follows it. Returns how far the rotation moved.
RepairFrameFields(section, categoryName, owner) {
    category := FeedCategory(section, categoryName)
    place := { category: categoryName, field: "Rotation", owner: owner }
    before := category.Get("Rotation", 0)
    RepairBlockField(section, place, IsFrameAt)
    rotation := category.Get("Rotation", 0)
    if (rotation != before)
        category["Position"] := rotation ? rotation + OFFSETS_CFRAME_POSITION_AFTER : 0
    return FieldShift(section, place, before)
}

; Each row of a rotation matrix has length 1 and is at right angles to the
; others; the position after it is a finite point.
IsFrameAt(block, offset) {
    rows := []
    Loop 3 {
        row := offset + (A_Index - 1) * 12
        rows.Push([NumGet(block, row, "Float"), NumGet(block, row + 4, "Float"), NumGet(block, row + 8, "Float")])
    }
    for pair in [[1, 1], [2, 2], [3, 3], [1, 2], [1, 3], [2, 3]] {
        expected := pair[1] = pair[2] ? 1 : 0
        if (!(Abs(DotProduct(rows[pair[1]], rows[pair[2]]) - expected) < OFFSETS_ROTATION_TOLERANCE))
            return false
    }
    Loop 3 {
        coordinate := NumGet(block, offset + OFFSETS_CFRAME_POSITION_AFTER + (A_Index - 1) * 4, "Float")
        if (!(Abs(coordinate) < OFFSETS_MAX_COORDINATE))
            return false
    }
    return true
}

DotProduct(a, b) {
    return a[1] * b[1] + a[2] * b[2] + a[3] * b[3]
}

; ViewportSize is the game view's size, which is Roblox's client area.
; rootPosition is the character's, or "" when it has none.
RepairCameraOffsets(section, camera, rootPosition) {
    if (!camera)
        return
    shift := RepairFrameFields(section, "Camera", camera)
    if (!FeedValue(section, "Camera", "Rotation") && rootPosition != "")
        FindCameraFrame(section, camera, rootPosition)
    RepairViewportSize(section, camera)
    CheckBlockField(section, { category: "Camera", field: "FieldOfView", owner: camera, shift: shift }
        , (block, offset) => IsFloatBetween(NumGet(block, offset, "Float"), OFFSETS_MIN_FOV, OFFSETS_MAX_FOV))
}

; With no earlier offset to go by, the camera's CFrame is told from its Focus
; and from copies of both: it is the first CFrame some way from the character
; that looks at it. On version-a6be0dc9d0dd480e the CFrame was at 0xC0 with
; copies at 0x17C and 0x23C, and the Focus at 0xF0 on the character. In first
; person no CFrame qualifies, and the camera waits for the next check.
FindCameraFrame(section, camera, rootPosition) {
    block := ReadBytes(camera, OFFSETS_SCAN_BYTES)
    if (!block)
        return
    Loop (OFFSETS_SCAN_BYTES - OFFSETS_CHECK_BYTES) // 4 {
        offset := (A_Index - 1) * 4
        if (!IsFrameAt(block, offset) || !IsLookingAt(block, offset, rootPosition))
            continue
        category := FeedCategory(section, "Camera")
        category["Rotation"] := offset
        category["Position"] := offset + OFFSETS_CFRAME_POSITION_AFTER
        return
    }
}

; A CFrame looks down its rotation's third column, negated.
IsLookingAt(block, offset, target) {
    at := offset + OFFSETS_CFRAME_POSITION_AFTER
    toTarget := [target[1] - NumGet(block, at, "Float"), target[2] - NumGet(block, at + 4, "Float"), target[3] - NumGet(block, at + 8, "Float")]
    distance := Sqrt(DotProduct(toTarget, toTarget))
    if (distance < OFFSETS_CAMERA_MIN_STUDS)
        return false
    look := [-NumGet(block, offset + 8, "Float"), -NumGet(block, offset + 20, "Float"), -NumGet(block, offset + 32, "Float")]
    return DotProduct(look, toTarget) / distance >= OFFSETS_CAMERA_MIN_AIM
}

; Not checked while Roblox is minimized, when its client area has no size. The
; game's size can trail the window's: on a tester's PC it read 1128x586 while
; the window was 1128x563, then 1128x638. The known offset stands when one side
; matches; one searched for must match both.
RepairViewportSize(section, camera) {
    hwnd := WinExist("ahk_exe " ROBLOX_INSTANCE)
    if (!hwnd)
        return
    WinGetClientPos(, , &clientWidth, &clientHeight, hwnd)
    if (clientWidth <= 0 || clientHeight <= 0)
        return
    client := ClientInGameUnits(clientWidth, clientHeight)
    known := FeedValue(section, "Camera", "ViewportSize")
    RepairBlockField(section, { category: "Camera", field: "ViewportSize", owner: camera }
        , (block, offset) => (known && offset = known) ?IsSizeWithSideAt(block, offset, client) : IsSizeAt(block, offset, client))
    if (!FeedValue(section, "Camera", "ViewportSize"))
        NoteViewportMismatch(hwnd, camera, known)
}

; Roblox measures its view in unscaled pixels, whatever its own DPI: on a 150%
; screen with scaling off for Roblox it read 1280x649 where this script saw
; 1920x973, and on a 125% screen with scaling on, 1536x864 for 1920x1080.
ClientInGameUnits(clientWidth, clientHeight) {
    scale := OFFSETS_UNSCALED_DPI / A_ScreenDPI
    return { width: Round(clientWidth * scale), height: Round(clientHeight * scale) }
}

; What the failed check compared, for the offsets log: on a tester's PC it
; failed and passed by turns on one Roblox build.
NoteViewportMismatch(hwnd, camera, offset) {
    shown := offset ? ReadFloats(camera + offset, 2) : [0, 0]
    WinGetClientPos(, , &clientWidth, &clientHeight, hwnd)
    NoteOffsetsProgress(OFFSETS_FINDING, Format("Camera.ViewportSize at 0x{:X} reads {}x{}, the window '{}' is {}x{} (DPI {}, script {})."
        , offset, Round(shown[1]), Round(shown[2]), WinGetClass(hwnd), clientWidth, clientHeight
        , DllCall("GetDpiForWindow", "Ptr", hwnd, "UInt"), A_ScreenDPI))
}

IsSizeAt(block, offset, client) {
    return Abs(NumGet(block, offset, "Float") - client.width) <= OFFSETS_VIEWPORT_TOLERANCE
        && Abs(NumGet(block, offset + 4, "Float") - client.height) <= OFFSETS_VIEWPORT_TOLERANCE
}

; Two sizes in range that are whole screen pixels, one of them the window's.
IsSizeWithSideAt(block, offset, client) {
    width := NumGet(block, offset, "Float")
    height := NumGet(block, offset + 4, "Float")
    if (!IsPixelCount(width) || !IsPixelCount(height))
        return false
    return Abs(width - client.width) <= OFFSETS_VIEWPORT_TOLERANCE
        || Abs(height - client.height) <= OFFSETS_VIEWPORT_TOLERANCE
}

; Whole once scaled back to the screen: on a 150% screen a 974 pixel tall window
; read 649.333.
IsPixelCount(value) {
    screenPixels := value * A_ScreenDPI / OFFSETS_UNSCALED_DPI
    return value >= 1 && value <= OFFSETS_MAX_VIEWPORT_PIXELS
        && Abs(screenPixels - Round(screenPixels)) <= OFFSETS_WHOLE_PIXEL_SLACK
}

IsZoomRangeAt(block, offset) {
    return NumGet(block, offset + 4, "Float") = OFFSETS_MIN_ZOOM_STUDS
        && IsFloatBetween(NumGet(block, offset, "Float"), OFFSETS_MIN_ZOOM_STUDS, PLAYER_GUARD_MAX_ZOOM_LIMIT_STUDS)
}

IsFloatBetween(value, low, high) {
    return value >= low && value <= high
}

RepairHumanoidOffsets(section, humanoid) {
    if (!humanoid)
        return
    speedPlace := { category: "Humanoid", field: "Walkspeed", owner: humanoid }
    before := FeedValue(section, "Humanoid", "Walkspeed")
    RepairBlockField(section, speedPlace, IsCopiedSpeedAt)
    CheckBlockField(section, { category: "Humanoid", field: "AutoRotate", owner: humanoid, shift: FieldShift(section, speedPlace, before) }
        , (block, offset) => NumGet(block, offset, "UChar") <= 1)
}

; The Humanoid keeps its WalkSpeed twice, OFFSETS_WALK_SPEED_COPY_GAP apart. A
; copy anywhere further on was not enough: MaxHealth's 100 shows up again too,
; and a PC here kept MaxHealth's offset, reading 100 for a speed of 7 (DIG slows
; a full inventory). 1 is left out, as plenty of fields hold it, and so are the
; tiny numbers that runs of boolean bytes read as.
IsCopiedSpeedAt(block, offset) {
    copyAt := offset + OFFSETS_WALK_SPEED_COPY_GAP
    if (copyAt + 4 > OFFSETS_SCAN_BYTES)
        return false
    speed := NumGet(block, offset, "Float")
    if (!IsFloatBetween(speed, OFFSETS_MIN_WALK_SPEED, OFFSETS_MAX_WALK_SPEED) || speed = 1)
        return false
    return NumGet(block, copyAt, "Float") = speed
}

; ValueBase.Value sits at one offset for every kind of value: the one where all
; of DIG's rules read as their kind, with at least one StringValue's text.
RepairRuleValueOffset(section, rules) {
    NoteOffsetCheck("Misc", "Value")
    if (!rules)
        return
    values := ReadChildren(rules)
    category := FeedCategory(section, "Misc")
    current := category.Get("Value", 0)
    if (current && AreRuleValuesAt(values, current))
        return
    found := []
    Loop OFFSETS_RULE_SCAN_BYTES // A_PtrSize {
        if (AreRuleValuesAt(values, A_Index * A_PtrSize))
            found.Push(A_Index * A_PtrSize)
    }
    category["Value"] := NearestOffset(found, current)
}

AreRuleValuesAt(values, offset) {
    texts := 0
    for value in values {
        className := ReadClassName(value)
        if (className = "StringValue") {
            text := ReadString(value + offset)
            if (text = "" && ReadInt(value + offset + (OFFSETS["StringLength"] + 0)) != 0)
                return false
            texts += text != ""
        } else if (className = "BoolValue" && ReadByte(value + offset) > 1) {
            return false
        } else if (className = "NumberValue" && !(Abs(ReadDouble(value + offset)) < OFFSETS_MAX_RULE_NUMBER)) {
            return false
        }
    }
    return texts > 0
}
