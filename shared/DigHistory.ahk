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

; Settings, History: one row for each run that got a summary, newest first, read
; back from the summary line at the end of its run log. The background
; session's runs are listed too, from the folder it shares.

global HISTORY_RUNS_SHOWN := 100
global HISTORY_LIST_WIDTH := 640
global HISTORY_LIST_ROWS := 19
global HISTORY_COLUMNS := ["Started", "Length", "Digs", "Per hour", "Lost", "Found", "Money", "Where"]
global HISTORY_NUMBER_COLUMNS := [3, 4, 5]
global HISTORY_HERE := "This PC"
global HISTORY_BACKGROUND := "Background"
global HISTORY_EMPTY_TEXT := "Runs of a minute or more are listed here once they stop."
global HISTORY_NOBODY_TEXT := "Nobody came near in this run."
; The summary line as EndSessionSummary logs it, its commas turned into ";".
global HISTORY_SUMMARY_PATTERN := "m)^\d+,summary,(.+?) · (\d+) digs \((\d+) per hour\) \| Lost (\d+)(.*)$"
global HISTORY_FOUND_PATTERN := "Found: ([^|]+?)\s*(?:\||$)"
global HISTORY_MONEY_PATTERN := "Money: ([+-]\$ [\d;]+)"

AddHistorySettings(dialog) {
    AddRunList(dialog)
    AddPastRunSettings(dialog)
}

AddRunList(dialog) {
    runs := PastSummaries()
    if (!runs.Length) {
        dialog.AddText("Section w" DIG_SETTINGS_TEXT_WIDTH, HISTORY_EMPTY_TEXT)
        return
    }
    list := dialog.AddListView("Section w" HISTORY_LIST_WIDTH " r" HISTORY_LIST_ROWS " NoSortHdr -Multi", HISTORY_COLUMNS)
    for run in runs
        list.Add(, FormatTime(run.started, "d MMM HH:mm"), run.length, run.digs, run.perHour, run.lost, run.found, run.money, run.where)
    for column in HISTORY_NUMBER_COLUMNS
        list.ModifyCol(column, "Integer")
    Loop HISTORY_COLUMNS.Length
        list.ModifyCol(A_Index, "AutoHdr")
    list.OnEvent("DoubleClick", (control, row) => ShowRunPlayers(runs, row))
}

; Rows keep the order of runs, as the list cannot be sorted.
ShowRunPlayers(runs, row) {
    if (row < 1 || row > runs.Length)
        return
    tally := LoadNearbyFromLog(runs[row].path)
    if (tally.nearby.Count)
        ShowNearbyPlayers(tally)
    else
        MsgBox(HISTORY_NOBODY_TEXT, "DIG Macro", "Iconi " DIG_MSGBOX_OPTIONS)
}

; Who came near in a past run, picked from the logs.
AddPastRunSettings(dialog) {
    runs := PastRuns()
    labels := []
    for pastRun in runs
        labels.Push(pastRun.label)
    found := runs.Length ? " Choose1" : " Disabled"
    dialog.AddText("xs y+12 w" DIG_SETTINGS_LABEL_WIDTH, "Who came near:")
    picker := dialog.AddDropDownList("x+6 yp-3 w" DIG_SETTINGS_FIELD_WIDTH " R" DIG_SETTINGS_LIST_ROWS found, labels)
    show := dialog.AddButton("x+6 yp-1" (runs.Length ? "" : " Disabled"), "Show")
    show.OnEvent("Click", (*) => ShowNearbyPlayers(runs[picker.Value].tally))
}

; The newest HISTORY_RUNS_SHOWN run logs that end with a summary.
PastSummaries() {
    runs := []
    entries := RunLogEntries()
    if (entries = "")
        return runs
    for entry in StrSplit(Sort(entries, "R"), "`n") {
        parts := StrSplit(entry, "|")
        run := ReadRunSummary(parts[3], parts[2])
        if (run)
            runs.Push(run)
        if (runs.Length >= HISTORY_RUNS_SHOWN)
            break
    }
    return runs
}

; "yyyyMMdd-HHmmss|where|path" for every run log, one a line, so sorting them
; puts the newest first whichever folder they are in.
RunLogEntries() {
    entries := ""
    folders := [{ dir: DIG_LOG_DIR, where: HISTORY_HERE }]
    if (!DIG_IS_AGENT)
        folders.Push({ dir: BACKGROUND_LOG_DIR, where: HISTORY_BACKGROUND })
    for folder in folders {
        Loop Files folder.dir "\run-*.csv"
            entries .= SubStr(A_LoopFileName, 5, 15) "|" folder.where "|" A_LoopFileFullPath "`n"
    }
    return RTrim(entries, "`n")
}

; The run's summary as a row, or "" for a run that stopped before it got one.
ReadRunSummary(path, where) {
    tail := ReadLogTail(path)
    if (!RegExMatch(tail, HISTORY_SUMMARY_PATTERN, &summary))
        return ""
    rest := summary[5]
    found := RegExMatch(rest, HISTORY_FOUND_PATTERN, &rarities) ? rarities[1] : ""
    money := RegExMatch(rest, HISTORY_MONEY_PATTERN, &gain) ? StrReplace(gain[1], ";", ",") : ""
    return { started: RegExReplace(path, ".*run-(\d{8})-(\d{6})\.csv$", "$1$2"), length: summary[1], digs: summary[2]
        , perHour: summary[3], lost: summary[4], found: found, money: money, where: where, path: path }
}
