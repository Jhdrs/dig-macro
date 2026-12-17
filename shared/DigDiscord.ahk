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

; Discord webhook: each dig run posts a status message and edits it every
; minute, so one that stops updating shows the macro is no longer working. A
; report goes out on a set interval, and a chosen rarity dug or lost, a reconnect
; and a stop with a problem each get a message of their own. Discord is best
; effort: a failed message never holds up or stops the macro. Each kind can be
; switched off.

global DISCORD_WEBHOOK_PATTERN := "i)^https://(?:ptb\.|canary\.)?discord(?:app)?\.com/api/webhooks/\d+/[\w-]+$"
global DISCORD_STATUS_MS := 60000
global DISCORD_DEFAULT_REPORT_MINUTES := 30
global DISCORD_MONEY_WINDOW_MS := 3600000
global DISCORD_COLOR_RUNNING := 0x107C10
global DISCORD_COLOR_STOPPED := 0x808080
global DISCORD_COLOR_PROBLEM := 0xB00000
global DISCORD_COLOR_INFO := 0x0067C0
global DISCORD_COLOR_RARITY := 0xF1C40F

global g_DiscordWebhook := ""
; 0 sends no reports.
global g_DiscordReportMinutes := DISCORD_DEFAULT_REPORT_MINUTES

; What is sent, each switched on or off in Settings. The report has its own
; interval, where 0 sends none.
global DISCORD_NOTIFY_CHOICES := [
    { name: "status", label: "Status, updated every minute" },
    { name: "summary", label: "Summary when a run stops" },
    { name: "players", label: "Friends and watched players" },
    { name: "reconnect", label: "Disconnects and reconnects" },
    { name: "problem", label: "Stops with a problem" }
]
global g_DiscordNotify := { status: true, summary: true, players: true, reconnect: true, problem: true }
global g_DiscordRarities := ["Secret"]

global DISCORD_SETTINGS_TEXT := "Paste a channel webhook URL (channel settings, Integrations):"
global DISCORD_NOTIFY_TEXT := "Send:"
global DISCORD_RARITIES_TEXT := "And each dig of these rarities, dug or lost:"
global DISCORD_URL_PROBLEM := "This is not a Discord webhook URL."
global DISCORD_REPORT_FIELD_WIDTH := 60
global DISCORD_SEND_BUTTON_WIDTH := 90

IsDiscordWebhook(url) {
    return RegExMatch(url, DISCORD_WEBHOOK_PATTERN) > 0
}

WantsDiscord(kind) {
    return g_DiscordWebhook != "" && g_DiscordNotify.%kind%
}

AddDiscordSettings(dialog) {
    group := AddSettingsGroup(dialog, "Section", "Discord")
    dialog.AddText(FirstGroupRow() " w" DIG_GROUP_INNER_WIDTH, DISCORD_SETTINGS_TEXT)
    url := dialog.AddEdit(GroupRow(6) " w" DIG_GROUP_INNER_WIDTH " r1", g_DiscordWebhook)
    problem := dialog.AddText(GroupRow(4) " w" DIG_GROUP_INNER_WIDTH " Hidden " ThemeColor("problem"), DISCORD_URL_PROBLEM)
    url.OnEvent("Change", (control, *) => OnDiscordUrlChanged(control, problem))
    AddDiscordNotifyChoices(dialog)
    dialog.AddText(GroupRow(10) " w" DIG_SETTINGS_LABEL_WIDTH, "Report every:")
    minutes := dialog.AddEdit("x+6 yp-3 w" DISCORD_REPORT_FIELD_WIDTH " Number", g_DiscordReportMinutes)
    minutes.OnEvent("Change", (control, *) => OnDiscordReportChanged(control))
    dialog.AddText("x+6 yp+3", "minutes (0: no reports)")
    sendButton := dialog.AddButton("xs+" (DIG_GROUP_PADDING + DIG_GROUP_INNER_WIDTH - DISCORD_SEND_BUTTON_WIDTH) " yp-6 w" DISCORD_SEND_BUTTON_WIDTH, "Send status")
    sendButton.OnEvent("Click", (*) => OnSendStatusClicked())
    FitSettingsGroup(group, sendButton)
}

AddDiscordNotifyChoices(dialog) {
    dialog.AddText(GroupRow(6) " w" DIG_GROUP_INNER_WIDTH, DISCORD_NOTIFY_TEXT)
    for choice in DISCORD_NOTIFY_CHOICES {
        position := Mod(A_Index, 2) ? GroupRow(4) : "x+" DIG_COLUMN_GAP " yp"
        box := dialog.AddCheckbox(position " w" DIG_HALF_COLUMN_WIDTH (g_DiscordNotify.%choice.name% ? " Checked" : ""), choice.label)
        box.OnEvent("Click", OnDiscordNotifyClicked.Bind(choice.name))
    }
    dialog.AddText(GroupRow(8) " w" DIG_GROUP_INNER_WIDTH, DISCORD_RARITIES_TEXT)
    AddRarityBoxes(dialog, g_DiscordRarities, SetDiscordRarities)
}

OnDiscordNotifyClicked(name, control, *) {
    g_DiscordNotify.%name% := control.Value = 1
    SaveDigSettings()
}

SetDiscordRarities(rarities) {
    global g_DiscordRarities

    g_DiscordRarities := rarities
    SaveDigSettings()
}

LoadDiscordSettings(saved) {
    global g_DiscordWebhook, g_DiscordReportMinutes, g_DiscordRarities

    if (saved.HasOwnProp("discordWebhook") && IsDiscordWebhook(saved.discordWebhook))
        g_DiscordWebhook := saved.discordWebhook
    if (saved.HasOwnProp("discordReportMinutes") && IsInteger(saved.discordReportMinutes) && saved.discordReportMinutes >= 0)
        g_DiscordReportMinutes := saved.discordReportMinutes
    if (saved.HasOwnProp("discordRarities"))
        g_DiscordRarities := ReadSavedRarities(saved, "discordRarities")
    if (!saved.HasOwnProp("discordNotify") || !IsObject(saved.discordNotify))
        return
    for choice in DISCORD_NOTIFY_CHOICES {
        if (saved.discordNotify.HasOwnProp(choice.name))
            g_DiscordNotify.%choice.name% := saved.discordNotify.%choice.name% = 1
    }
}

; An address that is not a webhook is not kept, so nothing is sent to it.
OnDiscordUrlChanged(control, problem) {
    global g_DiscordWebhook

    url := Trim(control.Text)
    valid := url = "" || IsDiscordWebhook(url)
    problem.Visible := !valid
    g_DiscordWebhook := valid ? url : ""
    SaveDigSettings()
}

OnDiscordReportChanged(control) {
    global g_DiscordReportMinutes

    if (!IsInteger(control.Text))
        return
    g_DiscordReportMinutes := Integer(control.Text)
    SaveDigSettings()
}

OnSendStatusClicked() {
    if (g_DiscordWebhook = "") {
        ShowDigProblem("Paste a Discord webhook URL in Settings first.")
        return
    }
    if (IsPassiveRunOn()) {
        ShowDigProblem("Discord gets nothing during a passive run.")
        return
    }
    SendDiscordStatusNow()
}

; Kept in DigRun.discord for the length of a run.
NewDiscordRun() {
    return { messageId: "", startedAt: A_TickCount, statusAt: A_TickCount, reportAt: A_TickCount + g_DiscordReportMinutes * 60000
        , reportedCompleted: 0, lastDigUnix: 0, money: [] }
}

StartDiscordStatus(run) {
    if (g_DiscordWebhook = "")
        return
    SampleMoney(run.discord)
    if (!WantsDiscord("status"))
        return
    discord := run.discord
    PostDiscord(StatusEmbed(run, "Running", DISCORD_COLOR_RUNNING), (request) => KeepStatusMessage(request, discord))
}

KeepStatusMessage(request, discord) {
    try {
        if (request.Status = 200)
            discord.messageId := JSON.parse(request.ResponseText)["id"]
    } catch {
        return
    }
}

; From the dig tick, so it never cuts into a click timed to the millisecond.
UpdateDiscordIfDue(run) {
    discord := run.discord
    if (g_DiscordWebhook = "" || A_TickCount - discord.statusAt < DISCORD_STATUS_MS)
        return
    discord.statusAt := A_TickCount
    SampleMoney(discord)
    EditDiscordStatus(run, "Running", DISCORD_COLOR_RUNNING)
    if (g_DiscordReportMinutes > 0 && A_TickCount >= discord.reportAt)
        SendDiscordReport(run)
}

EditDiscordStatus(run, state, color) {
    if (g_DiscordWebhook = "" || run.discord.messageId = "")
        return
    SendDiscord("PATCH", g_DiscordWebhook "/messages/" run.discord.messageId, StatusEmbed(run, state, color), "")
}

; A stop with a problem gets a message of its own, since an edit does not notify.
NotifyDiscordProblem(run, reason) {
    EditDiscordStatus(run, "Stopped", DISCORD_COLOR_PROBLEM)
    if (WantsDiscord("problem"))
        PostDiscord({ title: "DIG Macro stopped", description: reason, color: DISCORD_COLOR_PROBLEM }, "")
}

NoteDigForDiscord(run, result) {
    if (result = "completed")
        run.discord.lastDigUnix := UnixNow()
    rarity := run.digRarity
    if (g_DiscordWebhook = "" || rarity = "" || !HasName(g_DiscordRarities, rarity))
        return
    if (result = "completed")
        PostDiscord({ title: rarity " dug!", description: Format("Dig {} of this run was a {}.", run.completed, rarity), color: DISCORD_COLOR_RARITY }, "")
    else if (result = "lost")
        PostDiscord({ title: rarity " lost", description: Format("A {} came up, but the dig ended before it was dug out.", rarity), color: DISCORD_COLOR_RARITY }, "")
}

; kind is one of DISCORD_NOTIFY_CHOICES.
NotifyDiscord(kind, title, color) {
    if (WantsDiscord(kind))
        PostDiscord({ title: title, color: color }, "")
}

SendDiscordReport(run) {
    discord := run.discord
    minutes := g_DiscordReportMinutes
    text := Format("{} digs in the last {} min, {} in this run.", run.completed - discord.reportedCompleted, minutes, run.completed)
    PostDiscord({ title: "Report", description: text "`n" FormatMoneyGain(discord.money), color: DISCORD_COLOR_INFO }, "")
    discord.reportedCompleted := run.completed
    discord.reportAt := A_TickCount + minutes * 60000
}

; From Settings: the current run's status, or that the macro is not digging.
SendDiscordStatusNow() {
    if (DigRun) {
        SampleMoney(DigRun.discord)
        PostDiscord(StatusEmbed(DigRun, "Running", DISCORD_COLOR_RUNNING), ConfirmDiscordSent)
        return
    }
    PostDiscord({ title: "DIG Macro: not digging", description: "The macro is open and stopped.", color: DISCORD_COLOR_STOPPED }, ConfirmDiscordSent)
}

ConfirmDiscordSent(request) {
    if (request.Status >= 200 && request.Status < 300) {
        ShowDigStatus("Status sent to Discord.")
        return
    }
    ShowDigProblem(Format("Discord refused the message (HTTP {}). Check the webhook URL in Settings.", request.Status))
}

StatusEmbed(run, state, color) {
    discord := run.discord
    lastDig := discord.lastDigUnix ? "<t:" discord.lastDigUnix ":R>" : "None yet"
    fields := [StatusField("Done", run.completed), StatusField("Lost", run.lost), StatusField("Skipped", run.skipped)
        , StatusField("Sold", run.sold), StatusField("Running for", FormatDuration(A_TickCount - discord.startedAt)), StatusField("Last dig", lastDig)]
    description := Format("Updated <t:{}:R>", UnixNow()) "`n" FormatMoneyGain(discord.money)
    return { title: Format("DIG Macro: {}", state), description: description, color: color, fields: fields }
}

StatusField(name, value) {
    return { name: name, value: String(value), inline: JSON.true }
}

; Money gained over the last hour of samples, or since the run began.
FormatMoneyGain(samples) {
    if (samples.Length < 2)
        return ""
    first := samples[1]
    last := samples[samples.Length]
    gain := last.money - first.money
    sign := (gain < 0) ? "-" : "+"
    return Format("Money: $ {} ({}$ {} in the last {} min)", FormatMoney(last.money), sign, FormatMoney(Abs(gain)), Round((last.at - first.at) / 60000))
}

SampleMoney(discord) {
    try {
        money := ReadMoney()
    } catch {
        money := ""
    }
    if (money = "")
        return
    discord.money.Push({ at: A_TickCount, money: money })
    while (A_TickCount - discord.money[1].at > DISCORD_MONEY_WINDOW_MS)
        discord.money.RemoveAt(1)
}

; onDone gets the request once Discord answers; "" when nothing waits on it.
PostDiscord(embed, onDone) {
    SendDiscord("POST", g_DiscordWebhook "?wait=true", embed, onDone)
}

; A passive run sends Discord nothing at all.
SendDiscord(method, url, embed, onDone) {
    if (g_DiscordWebhook = "" || IsPassiveRunOn())
        return
    options := { headers: Map("Content-Type", "application/json; charset=utf-8"), body: JSON.stringify({ embeds: [embed] }) }
    if (onDone)
        options.onDone := onDone
    SendHttpAsync(method, url, options)
}

IsPassiveRunOn() {
    return DigRun != "" && DigRun.passive
}

UnixNow() {
    return DateDiff(A_NowUTC, "19700101", "Seconds")
}

FormatDuration(ms) {
    minutes := ms // 60000
    if (minutes < 60)
        return minutes " min"
    return Format("{} h {:02} min", minutes // 60, Mod(minutes, 60))
}
