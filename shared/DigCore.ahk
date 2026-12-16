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

; Shared state of the memory reader (Process, Read, OffsetsRemote, Memory).
global DIG_ROOT_DIR := RegExReplace(A_LineFile, "\\shared\\[^\\]+$")
; The copy that runs without a window in the background session
; (DigBackgroundAgent.ahk) uses a folder that both Windows accounts can reach.
global BACKGROUND_SHARED_DIR := EnvGet("ProgramData") "\DigMacro"
global BACKGROUND_LOG_DIR := BACKGROUND_SHARED_DIR "\data\logs"
global DIG_IS_AGENT := A_Args.Length > 0 && A_Args[1] = "/agent"
; Settings and logs are kept per Windows user, so every copy of the macro and
; every version shares them.
global DIG_DATA_DIR := FindUserDataDir()
; Message boxes stay above Roblox (MB_TOPMOST), which otherwise hides them.
global DIG_MSGBOX_OPTIONS := "0x40000"
global COPIED_TEXT := "Copied"
global COPIED_NOTE_MS := 1000
global ROBLOX_INSTANCE := "RobloxPlayerBeta.exe"
global STILL_ACTIVE := 259
; Offsets for each Roblox build come from Theo's Offsets (offsets.imtheo.lol,
; dumped with RbxDumperV2); the second address is its mirror.
global OFFSETS_API_BASES := ["https://offsets.imtheo.lol", "https://offsets.femboythighs.org"]
global OFFSETS_PATH := DIG_DATA_DIR "\settings\offsets.json"
; Offsets shipped with the macro, used until a copy is saved for this user.
global SHIPPED_OFFSETS_PATH := DIG_ROOT_DIR "\settings\offsets.json"
global HTTP_USER_AGENT := "dig-macro"
; How a search for a build's offsets goes, told to g_OffsetsProgressSink (a
; function, or "") so the window can show it.
global OFFSETS_FINDING := "finding"
global OFFSETS_READY := "ready"
global OFFSETS_INCOMPLETE := "incomplete"
global OFFSETS_NOT_FOUND := "not_found"
global g_OffsetsProgressSink := ""
global MONEY_LABEL_PATH := ["HUD", "Frame", "TopFrame", "Currency"]
; DIG's rule values, read for the weather and checked when offsets are repaired.
global WORLD_RULES_PATH := ["ReplicatedStorage", "Rules"]
global H_PROCESS := 0, RBLX_PID := 0, RBLX_BASE := 0, OFFSETS := Map()
global g_CachedPlayers := 0, g_CachedPlayerGui := 0, g_CachedWorkspaceRoot := 0

#Include %A_LineFile%\..\..\library\JSON.ahk
#Include %A_LineFile%\..\Http.ahk
#Include %A_LineFile%\..\Process.ahk
#Include %A_LineFile%\..\Read.ahk
#Include %A_LineFile%\..\OffsetsRemote.ahk
#Include %A_LineFile%\..\Memory.ahk
#Include %A_LineFile%\..\OffsetsRepair.ahk
#Include %A_LineFile%\..\OffsetsRepairWorld.ahk
#Include %A_LineFile%\..\OffsetsDiscover.ahk

; %LOCALAPPDATA%\dig-macro, or the macro's own folder on a Windows without it.
; The background session keeps them in the shared folder, where the player's
; own account fills its settings and reads its logs.
FindUserDataDir() {
    if (DIG_IS_AGENT)
        return BACKGROUND_SHARED_DIR "\data"
    localAppData := EnvGet("LOCALAPPDATA")
    return (localAppData = "") ? DIG_ROOT_DIR : localAppData "\dig-macro"
}

; Opens Roblox for reading and loads offsets for the running build. Does nothing
; when already attached to the same process.
AttachForDig() {
    global RBLX_PID, RBLX_BASE

    pid := GetRobloxPID()
    if (!pid)
        throw Error("Roblox is not open.")
    if (pid = RBLX_PID && AreOffsetsLoaded())
        return

    ResetRobloxAttachmentState()
    try {
        RBLX_BASE := GetProcessBase(pid)
        RBLX_PID := pid
        LoadOffsetsForDig(GetRunningRobloxVersionHash(pid), pid)
    } catch as err {
        ResetRobloxAttachmentState()
        throw err
    }
}

; The saved copy (from the feed or found in memory) is used while Roblox stays
; on its build, so the feed is only downloaded once per Roblox update, and again
; while a checked offset is missing. Either copy is checked against the game on
; every attach.
LoadOffsetsForDig(versionHash, pid) {
    saved := ReadSavedOffsets()
    NoteOffsetsProgress(OFFSETS_FINDING, Format("Checking the saved offsets for Roblox {}...", versionHash))
    try {
        if (!UseSavedOffsets(saved, versionHash))
            FindOffsetsForBuild(versionHash, pid, saved)
    } catch as err {
        NoteOffsetsProgress(OFFSETS_NOT_FOUND, err.Message)
        throw err
    }
    missing := MissingOffsets()
    if (missing.Length)
        NoteOffsetsProgress(OFFSETS_INCOMPLETE, JoinOffsetNames(missing))
    else
        NoteOffsetsProgress(OFFSETS_READY)
}

JoinOffsetNames(names) {
    text := ""
    for name in names
        text .= (A_Index > 1 ? ", " : "") name
    return text
}

UseSavedOffsets(saved, versionHash) {
    if (!saved || OffsetsFeedVersion(saved) != versionHash)
        return false
    return UseFeedOffsets(saved, saved) && !MissingOffsets().Length
}

; The checked offsets this build lacks, as "Camera.Rotation". A saved copy that
; lacks one is checked and repaired again.
MissingOffsets() {
    missing := []
    for checked in OFFSETS_CHECKED_FIELDS {
        if (!OFFSETS.Has(LoadedOffsetName(checked[1], checked[2])))
            missing.Push(checked[1] "." checked[2])
    }
    return missing
}

; detail says what is being done while the progress is OFFSETS_FINDING, why
; with OFFSETS_NOT_FOUND and which are missing with OFFSETS_INCOMPLETE.
NoteOffsetsProgress(progress, detail := "") {
    if (g_OffsetsProgressSink)
        g_OffsetsProgressSink.Call(progress, detail)
}

FindOffsetsForBuild(versionHash, pid, saved) {
    NoteOffsetsProgress(OFFSETS_FINDING, "Downloading the offsets for this Roblox version...")
    fetched := BuildOffsets.Get(versionHash)
    NoteOffsetsProgress(OFFSETS_FINDING, fetched.parsed ? "Checking the downloaded offsets..."
        : Format("No offsets for this version on the server (HTTP {}).", fetched.status))
    if (fetched.parsed && UseFeedOffsets(fetched.parsed, saved))
        return
    ; A pointer that reaches a DataModel can still be the wrong one: on a
    ; tester's PC the feed's led to a DataModel with no services at all, on the
    ; same version that read right here. The search goes through the
    ; VisualEngine to the DataModel being drawn.
    feed := fetched.parsed ? fetched.parsed : saved
    if (UseFoundCoreOffsets(feed, saved, pid)) {
        SaveFoundOffsets(feed, versionHash)
        return
    }
    if (!feed)
        throw Error(Format("No offsets yet for Roblox version {}. Try again in a few minutes.", versionHash))
    throw Error(Format("Cannot read the game ({}). Join a server if you are not in one.", DescribeReadProblem()))
}

; False when the feed lacks the DataModel pointer or does not read this game.
UseFeedOffsets(parsed, saved) {
    try {
        if (!ReadsGameWith(parsed))
            return false
    } catch {
        return false
    }
    RepairOffsets(parsed, saved)
    SaveOffsetsFile(parsed)
    return true
}

; Before the feed has this build, or when its pointers are wrong: the pointers
; are found in the game and the rest is kept from the feed, the instance layout
; found again when Roblox changed it.
UseFoundCoreOffsets(feed, saved, pid) {
    if (!feed)
        return false
    NoteOffsetsProgress(OFFSETS_FINDING, "Finding the game's pointers in memory...")
    core := CoreOffsets.Get(pid, FeedSection(feed))
    if (!core)
        return false
    WriteCoreOffsets(FeedSection(feed), core)
    if (!ReadsGameWith(feed))
        return false
    RepairOffsets(feed, saved)
    return true
}

; Saved under this build, so the next start uses them instead of searching
; memory again (about 10 s on one PC) while the feed lacks this build.
SaveFoundOffsets(parsed, versionHash) {
    parsed["version"] := versionHash
    SaveOffsetsFile(parsed)
}

; True when the game reads right through parsed. When it does not but the
; DataModel is reached, where objects keep their name, children and class is
; found again and tried once. Throws when parsed has no DataModel pointer.
ReadsGameWith(parsed) {
    ApplyParsedOffsets(parsed)
    if (TestOffsetsInMemory())
        return true
    dataModel := GetDataModel()
    if (!dataModel)
        return false
    NoteOffsetsProgress(OFFSETS_FINDING, Format("The offsets do not read the game: {}", DescribeReadProblem()))
    NoteOffsetsProgress(OFFSETS_FINDING, "Finding where objects keep their name, children and class...")
    namer := ClassNamerFor(dataModel, FeedSection(parsed))
    layout := namer ? FindInstanceLayout(dataModel, namer) : ""
    if (!layout)
        return false
    WriteInstanceLayout(FeedSection(parsed), layout)
    ApplyParsedOffsets(parsed)
    return TestOffsetsInMemory()
}

; What the loaded offsets read where TestOffsetsInMemory looks, for the offsets
; log: "3 children, services read Workspace=Workspace, Players=".
DescribeReadProblem() {
    dataModel := GetDataModel()
    if (!dataModel)
        return "no DataModel"
    try {
        className := ReadClassName(dataModel)
        if (className != "DataModel")
            return "the DataModel reads as '" className "'"
        children := ReadChildren(dataModel)
        read := ""
        for child in children {
            childClass := ReadClassName(child)
            if (HasName(OFFSETS_TEST_SERVICES, childClass))
                read .= (read = "" ? "" : ", ") childClass "=" ReadInstanceName(child)
        }
    } catch as err {
        return "reading failed: " err.Message
    }
    return children.Length " children, services read " (read = "" ? "none" : read)
}

; The money in the top bar ("$ 12,242,645"), or "" when it cannot be read.
ReadMoney() {
    return ParseMoney(ReadGuiText(FindMoneyLabel()))
}

FindMoneyLabel() {
    return FindChildPath(FindPlayerGui(), MONEY_LABEL_PATH)
}

; The amount in "$ 12,242,645" or "Yes ($ 2350)", or "" for anything else, such
; as an abbreviated "1.2M".
ParseMoney(text) {
    if (!RegExMatch(text, "\$\s*([\d,]+)\)?\s*$", &match))
        return ""
    return Integer(StrReplace(match[1], ","))
}

CopyWithNote(text) {
    A_Clipboard := text
    ThemeToolTip(ToolTip(COPIED_TEXT))
    SetTimer(() => ToolTip(), -COPIED_NOTE_MS)
}

HasName(names, name) {
    for each in names {
        if (each = name)
            return true
    }
    return false
}

; Runs one PowerShell command out of sight and returns its exit code. Paths in
; it go between single quotes, through QuoteForPowerShell.
RunPowerShell(command) {
    return RunWait('powershell.exe -NoProfile -NonInteractive -Command "' command '"', , "Hide")
}

QuoteForPowerShell(text) {
    return "'" StrReplace(text, "'", "''") "'"
}

; The whole lines written to path since byte position, and the position after
; them; a line still being written is left for the next read. "" while the file
; cannot be opened.
ReadAddedLines(path, position) {
    try {
        file := FileOpen(path, "r", "UTF-8-RAW")
    } catch {
        return ""
    }
    file.Pos := position
    text := file.Read()
    file.Close()
    complete := SubStr(text, 1, InStr(text, "`n", , -1))
    return { text: complete, position: position + StrPut(complete, "UTF-8") - 1 }
}

IsSameRobloxAttached() {
    return IsAttachedRobloxRunning() && AreOffsetsLoaded()
}

; Asked of the open handle: looking Roblox up by name lists every process, which
; took 12 ms on one PC, longer than a whole dig tick.
IsAttachedRobloxRunning() {
    if (!H_PROCESS || !DllCall("GetExitCodeProcess", "Ptr", H_PROCESS, "UInt*", &exitCode := 0))
        return false
    return exitCode = STILL_ACTIVE
}

; Milliseconds from the high resolution counter, as a float. A_TickCount only
; moves every ~15.6 ms, which is about the time the bar takes to cross the sweet spot.
QpcMs() {
    static frequency := 0
    if (!frequency)
        DllCall("QueryPerformanceFrequency", "Int64*", &frequency)
    DllCall("QueryPerformanceCounter", "Int64*", &counter := 0)
    return counter * 1000.0 / frequency
}

; Every key the scripts hold down, released if still held: on stop, on exit and
; after an error, so none is ever left pressed. sc011 and sc01F are W and S.
ReleaseGameInputs() {
    for key in ["LButton", "RButton", "Left", "Right", "sc011", "sc01F", "sc01E", "sc020", "Space"] {
        if (GetKeyState(key))
            Send("{" key " up}")
    }
}

; F1 can stop the dig run while a tick is in the middle of a turn, a walk, a
; sale or a horn; the tick would then carry on with the run gone. Every wait
; checks for that and throws DigStopped, which the tick swallows. Only set
; while a tick runs, so other users of these waits are unaffected.
global g_DigStopRequested := false
; With the system timer at 1 ms during a run, Windows' Sleep wakes within about
; 2 ms.
global WAIT_SPIN_MS := 3
global WAIT_SLEEP_PIECE_MS := 10

class DigStopped extends Error {
}

ThrowIfDigStopped() {
    if (g_DigStopRequested)
        throw DigStopped("Stopped.")
}

; Sleeps most of the wait and busy waits only the last WAIT_SPIN_MS. A wait spun
; whole held a CPU core at full load for as long as it lasted (up to 30 s for a
; horn), which slowed the game on weaker PCs. AutoHotkey's Sleep wakes up to 15
; ms late, so Windows' Sleep is used, in short pieces between which hotkeys and
; timers still run.
WaitUntilQpc(targetMs) {
    ThrowIfDigStopped()
    while ((remaining := targetMs - QpcMs()) > WAIT_SPIN_MS) {
        DllCall("Sleep", "UInt", Floor(Min(remaining - WAIT_SPIN_MS, WAIT_SLEEP_PIECE_MS)))
        ThrowIfDigStopped()
    }
    while (QpcMs() < targetMs)
        continue
}

; Sleep for waits too long to busy wait.
SleepUnlessStopped(ms) {
    ThrowIfDigStopped()
    Sleep(ms)
    ThrowIfDigStopped()
}
