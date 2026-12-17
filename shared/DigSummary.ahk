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

; When a run ends, however it ends, a summary of it: a small window that does not
; take the focus from Roblox, a message on Discord and a line in the log. Runs
; shorter than SUMMARY_MIN_RUN_MS, such as a Start pressed by mistake, get none.

global SUMMARY_MIN_RUN_MS := 60000
global SUMMARY_WINDOW_WIDTH := 300
global SUMMARY_BUTTON_WIDTH := 80
global SUMMARY_WINDOW_TEXT := "Show a summary when a run stops"
global SUMMARY_PLAYERS_CHECK_MS := 1000
; A check that comes late, after a step that held the run (a walk to the
; Merchant), counts at most this long, so a player who passed by during it is
; not given the whole step.
global SUMMARY_PLAYERS_MAX_STEP_MS := 3000
global SUMMARY_PLAYERS_SHOWN := 5
; The window only: Discord and the log still get the summary.
global g_SummaryWindow := true

AddSummarySettings(dialog) {
    box := dialog.AddCheckbox(GroupRow(6) " w" DIG_GROUP_INNER_WIDTH (g_SummaryWindow ? " Checked" : ""), SUMMARY_WINDOW_TEXT)
    box.OnEvent("Click", (control, *) => SetSummaryWindow(control.Value = 1))
    return box
}

SetSummaryWindow(on) {
    global g_SummaryWindow

    g_SummaryWindow := on
    SaveDigSettings()
}

LoadSummarySettings(saved) {
    global g_SummaryWindow

    g_SummaryWindow := !saved.HasOwnProp("summaryWindow") || saved.summaryWindow = 1
}

; Kept in DigRun.summary for the length of a run.
NewSessionTally() {
    return { rarities: Map(), startMoney: ReadMoneyIfShown(), nearby: Map(), nearStuds: PlayerGuardStuds(), playersCheckedAt: A_TickCount
        , startedTick: A_TickCount, startedClock: A_Now }
}

; When each other player was within Player guard's distance, whether the guard
; is on or not.
NoteNearbyPlayers(tally) {
    stepMs := A_TickCount - tally.playersCheckedAt
    if (stepMs < SUMMARY_PLAYERS_CHECK_MS)
        return
    tally.playersCheckedAt := A_TickCount
    me := ReadPartFrame(GetRootPart(GetCharacter()))
    if (!me)
        return
    stepMs := Min(stepMs, SUMMARY_PLAYERS_MAX_STEP_MS)
    for other in ReadOtherPlayers() {
        if (StudsBetween(other.position, me.position) > tally.nearStuds)
            continue
        if (!tally.nearby.Has(other.name))
            tally.nearby[other.name] := NewNearbyPlayer(other)
        NotePlayerNear(tally.nearby[other.name], stepMs, tally.playersCheckedAt)
    }
}

ReadMoneyIfShown() {
    try {
        return ReadMoney()
    } catch {
        return ""
    }
}

; Rarities are counted on completed digs only: a skipped one was not found.
NoteSessionDig(run, result) {
    if (result != "completed" || run.digRarity = "")
        return
    rarities := run.summary.rarities
    rarities[run.digRarity] := rarities.Get(run.digRarity, 0) + 1
}

EndSessionSummary(run, reason) {
    lengthMs := A_TickCount - run.startedAt
    if (lengthMs < SUMMARY_MIN_RUN_MS)
        return
    lines := SessionSummaryLines(run, lengthMs)
    LogNearbyPlayers(run.summary)
    LogDigEvent("summary", "", [StrReplace(JoinLines(lines, " | "), ",", ";")])
    if (g_SummaryWindow && !DIG_IS_AGENT)
        ShowSessionSummary(run.summary, lines, reason)
    PostDiscordSummary(lines, reason)
}

SessionSummaryLines(run, lengthMs) {
    perHour := Round(run.completed * 3600000 / lengthMs)
    lines := [Format("{} · {} digs ({} per hour)", FormatDuration(lengthMs), run.completed, perHour)
        , Format("Lost {} · Skipped {} · Sold {}", run.lost, run.skipped, run.sold)]
    found := FoundRaritiesText(run.summary.rarities)
    if (found != "")
        lines.Push(Format("Found: {}", found))
    if (run.guard && GuardPausedMs(run.guard) >= 60000)
        lines.Push(Format("Paused {} for nearby players", FormatDuration(GuardPausedMs(run.guard))))
    if (run.serverGuard && GuardPausedMs(run.serverGuard) >= 60000)
        lines.Push(Format("Paused {} for watched players", FormatDuration(GuardPausedMs(run.serverGuard))))
    if (run.blockHop && GuardPausedMs(run.blockHop) >= 60000)
        lines.Push(Format("Paused {} after the hour's rejoins", FormatDuration(GuardPausedMs(run.blockHop))))
    if (run.summary.nearby.Count)
        lines.Push(Format("Players nearby: {}", NearbyPlayersText(run.summary.nearby)))
    gain := MoneyGainText(run.summary.startMoney)
    if (gain != "")
        lines.Push(gain)
    return lines
}

; In the order of DIG_CUTSCENE_RARITIES, the rarest first.
FoundRaritiesText(rarities) {
    parts := []
    for rarity in DIG_CUTSCENE_RARITIES {
        if (rarities.Has(rarity))
            parts.Push(rarity " " rarities[rarity])
    }
    return JoinLines(parts, " · ")
}

NearbyPlayersText(nearby) {
    players := PlayersByTimeNear(nearby)
    parts := []
    for seen in players {
        if (A_Index > SUMMARY_PLAYERS_SHOWN) {
            parts.Push(Format("+{} more", players.Length - SUMMARY_PLAYERS_SHOWN))
            break
        }
        parts.Push(seen.name " " FormatTimeNear(seen.ms))
    }
    return JoinLines(parts, " · ")
}

; The player who stayed longest first.
PlayersByTimeNear(nearby) {
    players := []
    for , seen in nearby {
        at := players.Length + 1
        while (at > 1 && players[at - 1].ms < seen.ms)
            at--
        players.InsertAt(at, seen)
    }
    return players
}

FormatTimeNear(ms) {
    if (ms < 60000)
        return Round(ms / 1000) " s"
    return FormatDuration(ms)
}

MoneyGainText(startMoney) {
    endMoney := ReadMoneyIfShown()
    if (startMoney = "" || endMoney = "")
        return ""
    gain := endMoney - startMoney
    return Format("Money: {}$ {}", (gain < 0) ? "-" : "+", FormatMoney(Abs(gain)))
}

JoinLines(parts, separator) {
    text := ""
    for part in parts
        text .= (A_Index > 1 ? separator : "") part
    return text
}

; Next to the macro's window, without taking the focus from Roblox.
ShowSessionSummary(tally, lines, reason) {
    owner := g_DigWindow.gui
    dialog := DigGui("+AlwaysOnTop -MinimizeBox +Owner" owner.Hwnd, "Session summary")
    dialog.SetFont("s9", "Segoe UI")
    dialog.AddText("w" SUMMARY_WINDOW_WIDTH, reason)
    dialog.AddText("y+8 w" SUMMARY_WINDOW_WIDTH, JoinLines(lines, "`n"))
    if (tally.nearby.Count) {
        details := dialog.AddButton("Section", "Who came near")
        details.OnEvent("Click", (*) => ShowNearbyPlayers(tally))
    }
    closeButton := dialog.AddButton((tally.nearby.Count ? "x+8 ys " : "") "w" SUMMARY_BUTTON_WIDTH " Default", "Close")
    closeButton.OnEvent("Click", (*) => dialog.Destroy())
    dialog.OnEvent("Escape", (*) => dialog.Destroy())
    dialog.Show("Hide")
    PlaceBesideWindow(dialog, owner)
}

; To the right of the macro's window, or to its left when that runs off the
; screen it is on.
PlaceBesideWindow(dialog, owner) {
    WinGetPos(&ownerX, &ownerY, &ownerWidth, , owner)
    dialog.GetPos(, , &width)
    x := ownerX + ownerWidth
    MonitorGetWorkArea(MonitorOfPoint(ownerX, ownerY), , , &right)
    if (x + width > right)
        x := ownerX - width
    dialog.Show(Format("x{} y{} NoActivate", x, ownerY))
}

MonitorOfPoint(x, y) {
    Loop MonitorGetCount() {
        MonitorGetWorkArea(A_Index, &left, &top, &right, &bottom)
        if (x >= left && x < right && y >= top && y < bottom)
            return A_Index
    }
    return MonitorGetPrimary()
}

PostDiscordSummary(lines, reason) {
    if (!WantsDiscord("summary"))
        return
    PostDiscord({ title: "Session ended", description: reason "`n`n" JoinLines(lines, "`n"), color: DISCORD_COLOR_INFO }, "")
}
