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

; The pointers that lead to the DataModel move with every Roblox update, so the
; feed has to be dumped again before a new build can be read. They are found
; here from the running game instead: Roblox keeps MSVC's run-time type
; information, so every object's vtable names its class. The global that holds
; the VisualEngine is the one pointer in .data to an object of that class; it
; points to the DataModel the game draws (the one the feed calls FakeDataModel),
; which points to the DataModel holding Workspace. Measured on version-2c6fd5e09aaf4cfa:
; the .data scan took 2.9 s and gave the same five values as the feed.
;
; Should Roblox drop that type information, a class is told by its class
; descriptor instead: each sits in .data and points to a short string holding
; the class name ("DataModel"), so the descriptors are found from those strings
; and an object is of the class whose descriptor it points to (seen on
; version-a6be0dc9d0dd480e). That way needs the feed's ClassDescriptor,
; ClassName and RealDataModel offsets, and finds no VisualEngine, which is no
; Instance; the feed's VisualEngine offsets are kept.

global RTTI_DATA_MODEL := ".?AVDataModel@RBX@@"
global RTTI_VISUAL_ENGINE := ".?AVVisualEngine@Graphics@RBX@@"
global RTTI_LOCATOR_SIGNATURE := 1
global RTTI_LOCATOR_TYPE_RVA := 12
global RTTI_TYPE_NAME := 16
global RTTI_NAME_MAX_BYTES := 80
global PE_HEADER_BYTES := 0x1000
global PE_SECTION_HEADER_BYTES := 40
global DATA_SCAN_CHUNK_BYTES := 0x10000
; How far into each object the next pointer is looked for: measured at +0xAF0
; in the VisualEngine and +0x1F8 in the FakeDataModel.
global VISUAL_ENGINE_SCAN_BYTES := 0x2000
global FAKE_DATA_MODEL_SCAN_BYTES := 0x800
; A failed search (Roblox still loading, say) is tried again after this long,
; not on every attach.
global CORE_OFFSETS_RETRY_MS := 60000
; The instance layout (where an object keeps its children, parent, name and
; class) is found from the DataModel when the feed's does not read the game, as
; when Roblox moved Instance.Name on 2026-10-20 and the dump sent it empty. The
; Workspace is told by its type information; every other offset by what it must
; read in the DataModel's children.
global RTTI_WORKSPACE := ".?AVWorkspace@RBX@@"
global INSTANCE_SCAN_BYTES := 0x400
; A name can sit at the start of what the instance points to, or further into
; a container; a class name further into the class descriptor.
global NAME_CONTAINER_SCAN_BYTES := 0x80
global CLASS_DESCRIPTOR_SCAN_BYTES := 0x100
global CHILD_LIST_ENTRY_BYTES := 0x10
global CHILD_LIST_MAX := 1000
global PARENT_CHECK_CHILDREN := 4
; MSVC's std::string keeps up to 15 characters inside itself, its length after
; them; an STL invariant, not a Roblox layout choice.
global STD_STRING_BYTES := 0x20
global STD_STRING_LENGTH_AT := 0x10
global STD_STRING_INLINE_MAX := 15
; How many pointer slots either side of the feed's offset the DataModel is
; looked for in the object of each .data slot.
global FAKE_TO_REAL_NEAR_SLOTS := 2
; The class names told by descriptor, as their type names.
global CLASS_NAME_TYPES := Map("DataModel", RTTI_DATA_MODEL, "Workspace", RTTI_WORKSPACE)

; The core offsets found in one Roblox process, or "" when they were not found.
; Only a failure is remembered: the global that leads to the DataModel being
; drawn can change while Roblox runs, so a search that worked is done again.
class CoreOffsets {
    static failedAt := Map()

    ; section is the feed the offsets are found for.
    static Get(pid, section) {
        if (this.failedAt.Has(pid) && A_TickCount - this.failedAt[pid] < CORE_OFFSETS_RETRY_MS)
            return ""
        core := FindCoreOffsets(RBLX_BASE, ClassOffsetsOf(section))
        if (!core)
            this.failedAt[pid] := A_TickCount
        else if (this.failedAt.Has(pid))
            this.failedAt.Delete(pid)
        return core
    }
}

; Objects that name their class mean Roblox keeps its type information, and a
; search that fails then is the game still loading, which the slower way by
; class name could not help.
FindCoreOffsets(base, classOffsets) {
    image := ReadImageLayout(base)
    if (!image)
        return ""
    namer := (object) => RttiClassName(image, object)
    slots := FindSlotsOfClasses(image, [RTTI_DATA_MODEL, RTTI_VISUAL_ENGINE], namer)
    if (slots[RTTI_DATA_MODEL].Length || slots[RTTI_VISUAL_ENGINE].Length)
        return FindCoreByType(namer, slots)
    return FindCoreByClassName(image, classOffsets)
}

; slots is what FindSlotsOfClasses found with the type information.
FindCoreByType(namer, slots) {
    if (slots[RTTI_VISUAL_ENGINE].Length != 1)
        return ""
    engineSlot := slots[RTTI_VISUAL_ENGINE][1]
    toFake := FindPointerToClass(namer, engineSlot.object, RTTI_DATA_MODEL, VISUAL_ENGINE_SCAN_BYTES)
    if (toFake = "")
        return ""
    fake := ReadPointer(engineSlot.object + toFake)
    toReal := FindPointerToClass(namer, fake, RTTI_DATA_MODEL, FAKE_DATA_MODEL_SCAN_BYTES)
    fakeRva := FirstSlotHolding(slots[RTTI_DATA_MODEL], fake)
    if (toReal = "" || fakeRva = "")
        return ""
    return { fakeDataModelPointer: fakeRva, toDataModel: toReal, visualEnginePointer: engineSlot.rva, visualEngineToFake: toFake }
}

; The DataModel the game draws has no class descriptor where an Instance keeps
; it, and no global points straight at the DataModel holding Workspace (seen on
; version-a6be0dc9d0dd480e). Without the VisualEngine to point it out, the
; global is the .data slot whose object holds a DataModel at the feed's offset
; or near it, the feed's offset tried on every slot first. hints is what
; ClassOffsetsOf returned.
FindCoreByClassName(image, hints) {
    namer := DescriptorNamer(image, hints)
    if (!namer || !hints.toDataModel)
        return ""
    for toReal in OffsetsNearest(hints.toDataModel, FAKE_TO_REAL_NEAR_SLOTS) {
        rva := FindSlotHoldingDataModelAt(image, namer, toReal)
        if (rva != "")
            return { fakeDataModelPointer: rva, toDataModel: toReal, visualEnginePointer: "", visualEngineToFake: "" }
    }
    return ""
}

; near, then the offsets a pointer apart on either side of it, nearest first.
OffsetsNearest(near, slotsEachSide) {
    nearest := [near]
    Loop slotsEachSide {
        for side in [-1, 1] {
            offset := near + side * A_Index * A_PtrSize
            if (offset >= 0)
                nearest.Push(offset)
        }
    }
    return nearest
}

; The rva of the first .data slot whose object holds a DataModel at, or "".
FindSlotHoldingDataModelAt(image, namer, at) {
    found := ""
    NoteSlot(rva, value) {
        if (found = "" && namer(ReadPointer(value + at)) = RTTI_DATA_MODEL)
            found := rva
    }
    VisitDataPointers(image, NoteSlot)
    return found
}

; Writes found offsets over the feed's, as if the feed had carried them.
WriteCoreOffsets(section, core) {
    fakeDataModel := FeedCategory(section, "FakeDataModel")
    fakeDataModel["Pointer"] := core.fakeDataModelPointer
    fakeDataModel["RealDataModel"] := core.toDataModel
    if (core.visualEnginePointer = "")
        return
    visualEngine := FeedCategory(section, "VisualEngine")
    visualEngine["Pointer"] := core.visualEnginePointer
    visualEngine["FakeDataModel"] := core.visualEngineToFake
}

; What the class-name way goes by, from the feed: { descriptor, name,
; toDataModel }.
ClassOffsetsOf(section) {
    return { descriptor: FeedValue(section, "Instance", "ClassDescriptor"), name: FeedValue(section, "Instance", "ClassName")
        , toDataModel: FeedValue(section, "FakeDataModel", "RealDataModel") }
}

; A function that gives an object's type name: by type information when the
; DataModel has it, else by class descriptor; or "" when neither tells.
ClassNamerFor(dataModel, section) {
    image := ReadImageLayout(RBLX_BASE)
    if (!image)
        return ""
    byType := (object) => RttiClassName(image, object)
    if (byType(dataModel) = RTTI_DATA_MODEL)
        return byType
    byDescriptor := DescriptorNamer(image, ClassOffsetsOf(section))
    return (byDescriptor && byDescriptor(dataModel) = RTTI_DATA_MODEL) ? byDescriptor : ""
}

; A function that gives the type name of the classes of CLASS_NAME_TYPES from
; an object's class descriptor, or "" when no descriptor is found.
DescriptorNamer(image, classOffsets) {
    if (!classOffsets.descriptor || !classOffsets.name)
        return ""
    descriptors := CachedClassDescriptors(image, classOffsets.name)
    if (!descriptors.Count)
        return ""
    return (object) => descriptors.Get(ReadPointer(object + classOffsets.descriptor), "")
}

; The descriptors sit in the image, so they stay where they are for as long as
; Roblox runs; their search took ~5 s on one PC. One that found none is not kept.
CachedClassDescriptors(image, nameOffset) {
    static cache := Map()
    key := image.start "|" image.data.size "|" nameOffset
    if (cache.Has(key))
        return cache[key]
    descriptors := FindClassDescriptors(image, nameOffset)
    if (descriptors.Count)
        cache[key] := descriptors
    return descriptors
}

; { descriptor address: type name }: every .data slot that points to one of the
; class names is a descriptor's name field, nameOffset bytes into it.
FindClassDescriptors(image, nameOffset) {
    descriptors := Map()
    NoteDescriptor(rva, value) {
        typeName := ClassNameStringType(value)
        if (typeName != "")
            descriptors[image.start + rva - nameOffset] := typeName
    }
    VisitDataPointers(image, NoteDescriptor)
    return descriptors
}

; The type name of the class named by the short string at address, or "".
ClassNameStringType(address) {
    block := ReadBytes(address, STD_STRING_BYTES)
    if (!block)
        return ""
    length := NumGet(block, STD_STRING_LENGTH_AT, "Int64")
    if (length < 1 || length > STD_STRING_INLINE_MAX)
        return ""
    return CLASS_NAME_TYPES.Get(StrGet(block.Ptr, length, "UTF-8"), "")
}

; { children, parent, nameAt, nameIn, classDescriptor, className }, or "" when
; one of them cannot be told. The name is the string at nameIn bytes into what
; the instance points to at nameAt. namer is what ClassNamerFor returned.
FindInstanceLayout(dataModel, namer) {
    found := FindChildrenOffset(namer, dataModel)
    if (!found)
        return ""
    parent := FindParentOffset(found.children, dataModel)
    name := FindNameOffsets(found)
    descriptor := FindClassNameOffsets(found.workspace, dataModel)
    if (parent = "" || !name || !descriptor)
        return ""
    return { children: found.offset, parent: parent, nameAt: name.at, nameIn: name.in
        , classDescriptor: descriptor.at, className: descriptor.in }
}

; { offset, children, workspace }: the child list of the DataModel that holds
; the Workspace, or "".
FindChildrenOffset(namer, dataModel) {
    at := 0
    while (at < INSTANCE_SCAN_BYTES) {
        children := ReadChildList(ReadPointer(dataModel + at))
        for child in children {
            if (namer(child) = RTTI_WORKSPACE)
                return { offset: at, children: children, workspace: child }
        }
        at += A_PtrSize
    }
    return ""
}

; The objects of a list laid out as { first, last } over 16-byte entries, or
; [] when listPtr does not lead to one.
ReadChildList(listPtr) {
    children := []
    if (!IsValidUserPointer(listPtr))
        return children
    first := ReadPointer(listPtr)
    last := ReadPointer(listPtr + 8)
    if (!IsValidUserPointer(first) || last <= first || Mod(last - first, CHILD_LIST_ENTRY_BYTES))
        return children
    count := (last - first) // CHILD_LIST_ENTRY_BYTES
    if (count > CHILD_LIST_MAX)
        return children
    Loop count
        children.Push(ReadPointer(first + (A_Index - 1) * CHILD_LIST_ENTRY_BYTES))
    return children
}

FindParentOffset(children, dataModel) {
    at := 0
    while (at < INSTANCE_SCAN_BYTES) {
        if (AllPointAt(children, at, dataModel))
            return at
        at += A_PtrSize
    }
    return ""
}

AllPointAt(children, at, target) {
    Loop Min(children.Length, PARENT_CHECK_CHILDREN) {
        if (ReadPointer(children[A_Index] + at) != target)
            return false
    }
    return true
}

; { at, in } where the Workspace reads "Workspace" and the DataModel's other
; children read the services of OFFSETS_TEST_SERVICES, or "". found is what
; FindChildrenOffset returned.
FindNameOffsets(found) {
    at := 0
    while (at < INSTANCE_SCAN_BYTES) {
        target := ReadPointer(found.workspace + at)
        into := 0
        while (IsValidUserPointer(target) && into <= NAME_CONTAINER_SCAN_BYTES) {
            if (ReadString(target + into) = "Workspace" && NamesServices(found, at, into))
                return { at: at, in: into }
            into += A_PtrSize
        }
        at += A_PtrSize
    }
    return ""
}

; A service is named after its class, so its class name would pass too; a
; player is not, which tells the two apart.
NamesServices(found, at, into) {
    named := Map()
    for child in found.children
        named[ReadNameAt(child, at, into)] := child
    for service in OFFSETS_TEST_SERVICES {
        if (!named.Has(service))
            return false
    }
    players := ReadChildList(ReadPointer(named["Players"] + found.offset))
    playerName := players.Length ? ReadNameAt(players[1], at, into) : ""
    return playerName != "" && playerName != "Player"
}

ReadNameAt(instance, at, into) {
    target := ReadPointer(instance + at)
    return IsValidUserPointer(target) ? ReadString(target + into) : ""
}

; { at, in }: the class descriptor's offset in an instance and the class name's
; in the descriptor, read right for the Workspace and the DataModel, or "".
FindClassNameOffsets(workspace, dataModel) {
    at := 0
    while (at < INSTANCE_SCAN_BYTES) {
        descriptor := ReadPointer(workspace + at)
        into := 0
        while (IsValidUserPointer(descriptor) && into < CLASS_DESCRIPTOR_SCAN_BYTES) {
            if (ReadString(ReadPointer(descriptor + into)) = "Workspace"
                && ReadString(ReadPointer(ReadPointer(dataModel + at) + into)) = "DataModel")
                return { at: at, in: into }
            into += A_PtrSize
        }
        at += A_PtrSize
    }
    return ""
}

; Writes a found layout over the feed's. A name at the start of what the
; instance points to is the plain Name offset; further in, it is a container.
WriteInstanceLayout(section, layout) {
    instance := FeedCategory(section, "Instance")
    instance["ChildrenStart"] := layout.children
    instance["Parent"] := layout.parent
    instance["ClassDescriptor"] := layout.classDescriptor
    instance["ClassName"] := layout.className
    instance["Name"] := layout.nameIn ? layout.nameIn : layout.nameAt
    instance["NameContainer"] := layout.nameIn ? layout.nameAt : 0
}

; Where .rdata (vtables and type locators) and .data (globals) sit, from the PE
; headers, or "" when they cannot be read.
ReadImageLayout(base) {
    headers := ReadBytes(base, PE_HEADER_BYTES)
    if (!headers)
        return ""
    pe := NumGet(headers, 0x3C, "UInt")
    sectionCount := NumGet(headers, pe + 6, "UShort")
    firstSection := pe + 24 + NumGet(headers, pe + 20, "UShort")
    image := { start: base, end: base + NumGet(headers, pe + 24 + 56, "UInt"), rdata: "", data: "", classes: Map() }
    Loop sectionCount {
        at := firstSection + (A_Index - 1) * PE_SECTION_HEADER_BYTES
        if (at + PE_SECTION_HEADER_BYTES > PE_HEADER_BYTES)
            return ""
        name := StrGet(headers.Ptr + at, 8, "CP0")
        span := { rva: NumGet(headers, at + 12, "UInt"), size: NumGet(headers, at + 8, "UInt") }
        if (name = ".rdata")
            image.rdata := span
        else if (name = ".data")
            image.data := span
    }
    return (image.rdata && image.data) ? image : ""
}

; For each class name, the .data slots that point to an object of it, in
; address order: [{ rva, object }].
; namer gives an object's type name.
FindSlotsOfClasses(image, classNames, namer) {
    slots := Map()
    for className in classNames
        slots[className] := []
    NoteSlot(rva, value) {
        className := namer(value)
        if (slots.Has(className))
            slots[className].Push({ rva: rva, object: value })
    }
    VisitDataPointers(image, NoteSlot)
    return slots
}

; Calls visit(rva, value) for every slot of .data holding a pointer to memory
; outside the image.
VisitDataPointers(image, visit) {
    chunk := Buffer(DATA_SCAN_CHUNK_BYTES)
    offset := 0
    while (offset < image.data.size) {
        size := Min(DATA_SCAN_CHUNK_BYTES, image.data.size - offset)
        if (ReadIntoBuffer(image.start + image.data.rva + offset, chunk, size))
            VisitChunkPointers(image, { buffer: chunk, size: size, rva: image.data.rva + offset }, visit)
        offset += DATA_SCAN_CHUNK_BYTES
    }
}

VisitChunkPointers(image, chunk, visit) {
    at := 0
    while (at < chunk.size) {
        value := NumGet(chunk.buffer, at, "UPtr")
        if (IsValidUserPointer(value) && (value < image.start || value >= image.end))
            visit(chunk.rva + at, value)
        at += A_PtrSize
    }
}

; The first offset within span bytes of object that points to another object
; namer calls className, or "" when there is none.
FindPointerToClass(namer, object, className, span) {
    block := ReadBytes(object, span)
    if (!block)
        return ""
    at := 0
    while (at < span) {
        value := NumGet(block, at, "UPtr")
        if (value != object && IsValidUserPointer(value) && namer(value) = className)
            return at
        at += A_PtrSize
    }
    return ""
}

FirstSlotHolding(slots, object) {
    for slot in slots {
        if (slot.object = object)
            return slot.rva
    }
    return ""
}

; The class an object's vtable names, or "" for anything that is not an object
; with type information. Cached by vtable: thousands of objects share a few.
RttiClassName(image, object) {
    vtable := ReadPointer(object)
    if (!IsInImageSection(image, image.rdata, vtable))
        return ""
    if (image.classes.Has(vtable))
        return image.classes[vtable]
    className := ""
    locator := ReadPointer(vtable - A_PtrSize)
    if (IsInImageSection(image, image.rdata, locator) && ReadInt(locator) = RTTI_LOCATOR_SIGNATURE) {
        typeName := ReadBytes(image.start + ReadInt(locator + RTTI_LOCATOR_TYPE_RVA) + RTTI_TYPE_NAME, RTTI_NAME_MAX_BYTES)
        if (typeName)
            className := StrGet(typeName, RTTI_NAME_MAX_BYTES, "CP0")
    }
    image.classes[vtable] := className
    return className
}

IsInImageSection(image, section, address) {
    start := image.start + section.rva
    return address >= start && address < start + section.size
}
