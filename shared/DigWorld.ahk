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

; Reads of the 3D world around the player: camera, character and parts, and the
; connection's ping.

; Roblox's ping as Shift+F3 shows it, round trip in ms: the StatsItem
; Stats/PerformanceStats/Ping, refreshed about once a second. The feed's
; StatsItem.Value read nothing like it on version-2c6fd5e09aaf4cfa; the double at
; 0x98 tracked it (55 to 87 ms over 90 s, one PC). Whichever reads a believable
; ping is used; with neither, callers go without it.
global PING_KNOWN_VALUE_OFFSET := 0x98
global PING_MIN_MS := 1
global PING_MAX_MS := 5000

; { item, offset } that reads Roblox's ping, or "" when none reads a believable one.
FindPingReader() {
    item := FindChildPath(FindChildByName(GetDataModel(), "Stats"), ["PerformanceStats", "Ping"])
    if (!item)
        return ""
    for offset in [OFFSETS.Get("StatsItemValue", 0), PING_KNOWN_VALUE_OFFSET] {
        reader := { item: item, offset: offset }
        if (offset && ReadPingMs(reader) != "")
            return reader
    }
    return ""
}

; Milliseconds, or "" when there is no reader or the value is not believable.
ReadPingMs(reader) {
    if (!reader)
        return ""
    ping := ReadDouble(reader.item + reader.offset)
    if (!IsNumber(ping) || ping < PING_MIN_MS || ping > PING_MAX_MS)
        return ""
    return ping
}

; 1 or 0, or "" when it cannot be read.
ReadHumanoidAutoRotate(character) {
    global OFFSETS

    humanoid := character ? FindChildByClass(character, "Humanoid") : 0
    if (!humanoid || !OFFSETS.Has("HumanoidAutoRotate"))
        return ""
    return ReadByte(humanoid + (OFFSETS["HumanoidAutoRotate"] + 0)) ? 1 : 0
}

; Studs per second, or "" when it cannot be read.
ReadWalkSpeed(character) {
    global OFFSETS

    humanoid := character ? FindChildByClass(character, "Humanoid") : 0
    if (!humanoid || !OFFSETS.Has("HumanoidWalkSpeed"))
        return ""
    return ReadFloat(humanoid + (OFFSETS["HumanoidWalkSpeed"] + 0))
}

; Rotation matrix (9 floats) and position (3 floats) of the camera, or 0.
ReadCameraFrame(camera) {
    global OFFSETS

    if (!camera || !OFFSETS.Has("CameraRotation") || !OFFSETS.Has("CameraPosition"))
        return 0
    return ReadFrameAt(camera + (OFFSETS["CameraRotation"] + 0), camera + (OFFSETS["CameraPosition"] + 0))
}

; Rotation matrix and position of a BasePart, read through its Primitive, or 0.
ReadPartFrame(part) {
    global OFFSETS

    if (!part || !OFFSETS.Has("PartPrimitive") || !OFFSETS.Has("PrimitiveRotation") || !OFFSETS.Has("PrimitivePosition"))
        return 0
    primitiveAddr := ReadPointer(part + (OFFSETS["PartPrimitive"] + 0))
    if (!IsValidUserPointer(primitiveAddr))
        return 0
    return ReadFrameAt(primitiveAddr + (OFFSETS["PrimitiveRotation"] + 0), primitiveAddr + (OFFSETS["PrimitivePosition"] + 0))
}

ReadFrameAt(rotationAddr, positionAddr) {
    try {
        return { rotation: ReadFloats(rotationAddr, 9), position: ReadFloats(positionAddr, 3) }
    } catch {
        return 0
    }
}

; Size of a BasePart in studs (x, y, z), or 0.
ReadPartSize(part) {
    global OFFSETS

    if (!part || !OFFSETS.Has("PartPrimitive") || !OFFSETS.Has("PrimitiveSize"))
        return 0
    primitiveAddr := ReadPointer(part + (OFFSETS["PartPrimitive"] + 0))
    if (!IsValidUserPointer(primitiveAddr))
        return 0
    try {
        return ReadFloats(primitiveAddr + (OFFSETS["PrimitiveSize"] + 0), 3)
    } catch {
        return 0
    }
}

; Enum.PartType value of a Part (Ball 0, Block 1, Cylinder 2...), or "". It is
; one byte: the three after it belong to another field and were seen nonzero
; on version-a6be0dc9d0dd480e.
ReadPartShape(part) {
    global OFFSETS

    if (!part || !OFFSETS.Has("PartShape"))
        return ""
    return ReadByte(part + (OFFSETS["PartShape"] + 0))
}

; Rotation matrices are stored row by row, and an object looks down -Z, so its
; look vector is minus the third column. The yaw is that vector's heading in
; degrees, measured so that an object at yaw Y sees +X as sin(Y) and +Z as cos(Y).
YawFromRotation(rotation) {
    return ArcTan2(-rotation[3], -rotation[9]) * 57.29577951308232
}

ArcTan2(y, x) {
    return DllCall("msvcrt\atan2", "Double", y, "Double", x, "CDecl Double")
}

; Signed shortest turn from one heading to another, in (-180, 180].
AngleDelta(toYaw, fromYaw) {
    delta := Mod(toYaw - fromYaw, 360)
    if (delta > 180)
        delta -= 360
    else if (delta <= -180)
        delta += 360
    return delta
}

ReadCameraYaw() {
    frame := ReadCameraFrame(GetCurrentCamera())
    if (!frame)
        throw Error("Cannot read the camera.")
    return YawFromRotation(frame.rotation)
}

; Degrees above the horizon the camera looks (negative below), from the look
; vector's height as in YawFromRotation.
ReadCameraPitch() {
    frame := ReadCameraFrame(GetCurrentCamera())
    if (!frame)
        throw Error("Cannot read the camera.")
    return DllCall("msvcrt\asin", "Double", -frame.rotation[6], "CDecl Double") * 57.29577951308232
}

; The character's HumanoidRootPart frame; throws when it cannot be read.
ReadRootFrame() {
    frame := ReadPartFrame(GetRootPart(GetCharacter()))
    if (!frame)
        throw Error("Cannot read the character's position.")
    return frame
}

; Workspace/World/Zones/_NoDig holds a part for every place digging is refused,
; including the hitbox each finished dig leaves for 120 seconds.
ReadNoDigZones() {
    static folder := 0
    workspace := GetWorkspaceRoot()
    path := ["World", "Zones", "_NoDig"]
    if (!IsCachedPath(folder, workspace, path))
        folder := FindChildPath(workspace, path)
    zones := []
    if (!folder)
        return zones
    for part in ReadChildren(folder) {
        frame := ReadPartFrame(part)
        size := ReadPartSize(part)
        if (frame && size)
            zones.Push({ addr: part, name: ReadInstanceName(part), rotation: frame.rotation, position: frame.position
                , size: size, shape: ReadPartShape(part) })
    }
    return zones
}

; Workspace/World/Zones/_Ambience holds a part named after each place on the map
; (Verdant Vale, Mount Cinder, a shop), which sets its ambient sound: 116 on
; 2026-12-17. A shop's part sits inside its town's, so the smallest part holding
; a point names it. The parts do not move and are read once per server.
LocationNameAt(point) {
    best := ""
    for place in ReadLocationParts() {
        if (IsPointInPart(point, place) && (best = "" || place.volume < best.volume))
            best := place
    }
    return best = "" ? "" : best.name
}

ReadLocationParts() {
    static folder := 0, places := []
    workspace := GetWorkspaceRoot()
    path := ["World", "Zones", "_Ambience"]
    if (places.Length && IsCachedPath(folder, workspace, path))
        return places
    folder := FindChildPath(workspace, path)
    places := []
    if (!folder)
        return places
    for part in ReadChildren(folder) {
        frame := ReadPartFrame(part)
        size := ReadPartSize(part)
        if (frame && size)
            places.Push({ name: ReadInstanceName(part), rotation: frame.rotation, position: frame.position
                , half: [size[1] / 2, size[2] / 2, size[3] / 2], volume: size[1] * size[2] * size[3] })
    }
    return places
}

; part is { rotation, position, half }: the point is within half its size along
; each of its own axes, the rotation's columns.
IsPointInPart(point, part) {
    offset := [point[1] - part.position[1], point[2] - part.position[2], point[3] - part.position[3]]
    rotation := part.rotation
    Loop 3 {
        along := offset[1] * rotation[A_Index] + offset[2] * rotation[3 + A_Index] + offset[3] * rotation[6 + A_Index]
        if (Abs(along) > part.half[A_Index])
            return false
    }
    return true
}

; WORLD_RULES_PATH (in DigCore) holds the server's state as value objects: the
; weather, day or night, the weather event and whether a horn can be used now.
global WORLD_RULE_NAMES := ["World_Weather", "World_Cycle", "World_Event", "Horn_CanUse"]
global WORLD_RULES_UNREADABLE := "Cannot read the weather. Roblox may have updated."
global g_CachedWorldRules := { dataModel: 0, values: "" }
; Every weather and event, by the name the game stores: the client's
; StarterPlayerScripts/CustomClientScripts/Atmosphere_Visualize has one module
; per name (Clear, the absence of weather, has none). Sparkling Rainbow is
; stored as Rainbow. Admin weathers and the limited Blood Moon are left out.
global WORLD_CONDITIONS := [
    { label: "Clear", name: "Clear" },
    { label: "Foggy", name: "Foggy" },
    { label: "Cloudy", name: "Cloudy" },
    { label: "Rainy", name: "Rainy" },
    { label: "Stormy", name: "Stormy" },
    { label: "Clover Storm", name: "Clover Storm" },
    { label: "Sparkling Rainbow", name: "Rainbow" },
    { label: "Blue Moon", name: "Blue Moon" },
    { label: "Meteor Shower", name: "Meteor Shower" }
]

IsKnownCondition(name) {
    for condition in WORLD_CONDITIONS {
        if (condition.name = name)
            return true
    }
    return false
}

; No weather shares a name with an event, so either field can match.
IsWorldConditionActive(world, name) {
    return world.weather = name || world.event = name
}

; { weather, cycle, event, hornCanUse }; throws when the rules cannot be read.
ReadWorldRules() {
    values := WorldRuleAddresses()
    world := { weather: ReadString(values["World_Weather"]), cycle: ReadString(values["World_Cycle"])
        , event: ReadString(values["World_Event"]), hornCanUse: ReadByte(values["Horn_CanUse"]) = 1 }
    if (world.weather = "" || world.cycle = "" || world.event = "") {
        g_CachedWorldRules.dataModel := 0
        throw Error(WORLD_RULES_UNREADABLE)
    }
    return world
}

; Where each rule's value lives, found once per game session: finding them took
; 9 ms on one PC, and the window reads the weather four times a second. A new
; DataModel (a reconnect) or an unreadable value finds them again.
WorldRuleAddresses() {
    dataModel := GetDataModel()
    if (dataModel && dataModel = g_CachedWorldRules.dataModel)
        return g_CachedWorldRules.values
    g_CachedWorldRules.dataModel := 0
    g_CachedWorldRules.values := FindWorldRuleAddresses(dataModel)
    g_CachedWorldRules.dataModel := dataModel
    return g_CachedWorldRules.values
}

FindWorldRuleAddresses(dataModel) {
    global OFFSETS

    rules := FindChildPath(dataModel, WORLD_RULES_PATH)
    if (!rules || !OFFSETS.Has("ValueBaseValue"))
        throw Error(WORLD_RULES_UNREADABLE)
    values := Map()
    for child in ReadChildren(rules)
        values[ReadInstanceName(child)] := child + (OFFSETS["ValueBaseValue"] + 0)
    for name in WORLD_RULE_NAMES {
        if (!values.Has(name))
            throw Error(WORLD_RULES_UNREADABLE)
    }
    return values
}
