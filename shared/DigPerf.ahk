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

; Every this long the run log gets a perf line: how long the macro's ticks took,
; how often it read Roblox's memory, how busy the macro, Roblox and the whole
; PC were, and how often the minigame bar moved.
global DIG_PERF_LOG_MS := 10000
; In one run, minutes at 90 to 100% CPU left the minigame unread for 2.1 s and a
; dig was lost, so a perf window this busy shows a warning under the status.
global PC_BUSY_WARNING_SHARE := 90
global PC_BUSY_TEXT := "PC at {}% CPU: close other programs."

NewPerfWindow() {
    return { at: QpcMs(), macroCpu: ProcessCpuMs(DllCall("GetCurrentProcess", "Ptr")), robloxCpu: ProcessCpuMs(H_PROCESS),
        system: ReadSystemTimes(), reads: g_MemoryReads, ticks: 0, tickMs: 0, tickMax: 0, barChanges: 0, openMs: 0 }
}

LogPcDetails() {
    LogDigEvent("pc", "", [EnvGet("NUMBER_OF_PROCESSORS"), A_PtrSize * 8, A_AhkVersion])
}

NotePerf(tickMs) {
    perf := DigRun.perf
    perf.ticks += 1
    perf.tickMs += tickMs
    perf.tickMax := Max(perf.tickMax, tickMs)
    LogPerfIfDue(perf)
}

; The bar moves once per game frame, so its changes per second while the
; minigame is open approach the game's frame rate. Reads come about every 10 ms,
; so the count tops out near 100, and pauses after clicks lower it a little.
NoteBarRead(perf, gapMs, barMoved) {
    perf.openMs += gapMs
    if (barMoved)
        perf.barChanges += 1
}

LogPerfIfDue(perf) {
    elapsed := QpcMs() - perf.at
    if (elapsed < DIG_PERF_LOG_MS)
        return
    now := NewPerfWindow()
    DigRun.pcBusy := SystemBusyShare(perf.system, now.system)
    LogDigEvent("perf", "", [perf.ticks, Round(perf.tickMs / Max(perf.ticks, 1), 1), Round(perf.tickMax)
        , Round((now.reads - perf.reads) * 1000 / elapsed)
        , CpuShareOfCore(now.macroCpu - perf.macroCpu, elapsed), CpuShareOfCore(now.robloxCpu - perf.robloxCpu, elapsed)
        , DigRun.pcBusy, BarMovesPerSecond(perf), g_Overlay ? 1 : 0])
    DigRun.perf := now
}

DigStatusText() {
    if (!DigRun || DigRun.pcBusy = "" || DigRun.pcBusy < PC_BUSY_WARNING_SHARE)
        return g_DigStatus.text
    return g_DigStatus.text "`n" Format(PC_BUSY_TEXT, DigRun.pcBusy)
}

ProcessCpuMs(processHandle) {
    if (!DllCall("GetProcessTimes", "Ptr", processHandle, "Int64*", &created := 0, "Int64*", &exited := 0
        , "Int64*", &kernel := 0, "Int64*", &user := 0))
        return 0
    return (kernel + user) / 10000
}

; Kernel time includes idle time.
ReadSystemTimes() {
    DllCall("GetSystemTimes", "Int64*", &idle := 0, "Int64*", &kernel := 0, "Int64*", &user := 0)
    return { idle: idle, total: kernel + user }
}

CpuShareOfCore(cpuMs, elapsedMs) {
    return Round(cpuMs * 100 / elapsedMs)
}

SystemBusyShare(before, after) {
    total := after.total - before.total
    if (total <= 0)
        return ""
    return Round((total - (after.idle - before.idle)) * 100 / total)
}

BarMovesPerSecond(perf) {
    if (perf.openMs < 1000)
        return ""
    return Round(perf.barChanges * 1000 / perf.openMs)
}
