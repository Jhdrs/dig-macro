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

; The player's own Discord bot, for buttons that act on this PC from anywhere.
; DigBotGateway.ps1 holds the connection a button press arrives through and
; writes each press to the inbox; the macro reads it every BOT_POLL_MS and
; answers through Discord's REST API. Only the bot's owner (or its team) may
; use the buttons. While the macro is open the bot posts one message with the
; buttons to the chosen channel, and deletes the previous one.

global DISCORD_API := "https://discord.com/api/v10"
global BOT_DIR := DIG_DATA_DIR "\bot"
global BOT_INBOX_PATH := BOT_DIR "\inbox.txt"
global BOT_PANEL_PATH := BOT_DIR "\panel.txt"
global BOT_GATEWAY_SCRIPT := A_ScriptDir "\shared\DigBotGateway.ps1"
global BOT_POLL_MS := 1000
global BOT_CHANNEL_PATTERN := "^\d{15,25}$"
; View Channel, Send Messages, Embed Links and Attach Files.
global BOT_PERMISSIONS := 52224
global BOT_INVITE_URL := "https://discord.com/oauth2/authorize?client_id={}&scope=bot&permissions={}"
global BOT_STYLE_GREY := 2
global BOT_STYLE_RED := 4
global BOT_BUTTON_ROWS := [
    [{ id: "report", label: "Report" }, { id: "players", label: "Players in the server" }, { id: "screenshot", label: "Screenshot" }],
    [{ id: "startstop", label: "Start / Stop" }, { id: "pause", label: "Pause / Resume" }, { id: "leave", label: "Leave server", style: BOT_STYLE_RED }]
]
global BOT_TOKEN_TEXT := "Bot token (Discord Developer Portal, your application, Bot, Reset Token):"
global BOT_CHANNEL_TEXT := "Channel ID for the buttons (Developer Mode on, right-click the channel, Copy Channel ID):"
global BOT_INVITE_WIDTH := 110
global BOT_UNREACHABLE_RESULT := { ok: false, text: "Discord could not be reached. Check the connection and try again." }

global g_DiscordBotToken := ""
global g_DiscordBotChannel := ""
global g_Bot := ""

; Connects with the saved token and channel, if both are set.
StartBot() {
    global g_Bot

    StopBot()
    if (DIG_IS_AGENT || g_DiscordBotToken = "" || !RegExMatch(g_DiscordBotChannel, BOT_CHANNEL_PATTERN))
        return
    DirCreate(BOT_DIR)
    if (FileExist(BOT_INBOX_PATH))
        FileDelete(BOT_INBOX_PATH)
    bot := { pid: 0, inboxAt: 0, token: g_DiscordBotToken, channel: g_DiscordBotChannel, appId: BotApplicationId(g_DiscordBotToken), owners: [] }
    try {
        bot.pid := RunBotGateway(bot.token)
    } catch as err {
        ShowDigProblem("The Discord bot could not start: " err.Message)
        return
    }
    g_Bot := bot
    SetTimer(PollBotInbox, BOT_POLL_MS)
    SendBotRequest(bot, "GET", "/oauth2/applications/@me", "", (request) => NoteBotOwners(bot, request))
}

StopBot() {
    global g_Bot

    if (!g_Bot)
        return
    SetTimer(PollBotInbox, 0)
    if (ProcessExist(g_Bot.pid))
        ProcessClose(g_Bot.pid)
    g_Bot := ""
}

; Only when the token or the channel changed since it connected.
RestartBotIfChanged() {
    running := g_Bot ? g_Bot.token "|" g_Bot.channel : "|"
    if (running != g_DiscordBotToken "|" g_DiscordBotChannel)
        StartBot()
}

; The token goes through the environment, where other programs cannot list it.
RunBotGateway(token) {
    EnvSet("DIG_BOT_TOKEN", token)
    try {
        Run(Format('powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "{}" -Inbox "{}" -ParentPid {}', BOT_GATEWAY_SCRIPT, BOT_INBOX_PATH, ProcessExist()), , "Hide", &pid)
    } finally {
        EnvSet("DIG_BOT_TOKEN")
    }
    return pid
}

; A bot's token starts with its user id in base64, which is its application's id.
BotApplicationId(token) {
    encoded := StrSplit(token, ".")[1]
    encoded .= SubStr("===", 1, Mod(4 - Mod(StrLen(encoded), 4), 4))
    if (!DllCall("crypt32\CryptStringToBinaryW", "str", encoded, "uint", 0, "uint", 1, "ptr", 0, "uint*", &size := 0, "ptr", 0, "ptr", 0))
        return ""
    bytes := Buffer(size)
    DllCall("crypt32\CryptStringToBinaryW", "str", encoded, "uint", 0, "uint", 1, "ptr", bytes, "uint*", &size, "ptr", 0, "ptr", 0)
    id := StrGet(bytes, size, "UTF-8")
    return RegExMatch(id, "^\d+$") ? id : ""
}

NoteBotOwners(bot, request) {
    if (bot != g_Bot)
        return
    if (request.Status = 401) {
        ShowDigProblem("Discord refused the bot token. Check it in Settings, Discord.")
        StopBot()
        return
    }
    if (request.Status != 200)
        return
    app := JSON.parse(request.ResponseText)
    bot.appId := app["id"]
    if (app.Has("team") && app["team"]) {
        for member in app["team"]["members"]
            bot.owners.Push(member["user"]["id"])
    } else {
        bot.owners.Push(app["owner"]["id"])
    }
    PostBotPanel(bot)
}

PollBotInbox() {
    if (!g_Bot)
        return
    added := ReadAddedLines(BOT_INBOX_PATH, g_Bot.inboxAt)
    if (!added)
        return
    g_Bot.inboxAt := added.position
    Loop Parse added.text, "`n", "`r" {
        if (A_LoopField != "")
            HandleBotInboxLine(JSON.parse(A_LoopField))
    }
}

HandleBotInboxLine(entry) {
    if (entry.Has("button")) {
        HandleBotButton(entry)
        return
    }
    if (entry.Get("event", "") = "refused") {
        ShowDigProblem("Discord refused the bot token. Check it in Settings, Discord.")
        StopBot()
    }
}

; Replaces the last message with buttons this PC posted, wherever it was.
PostBotPanel(bot) {
    if (FileExist(BOT_PANEL_PATH)) {
        old := StrSplit(FileRead(BOT_PANEL_PATH, "UTF-8"), "/")
        if (old.Length = 2)
            SendBotRequest(bot, "DELETE", Format("/channels/{}/messages/{}", old[1], old[2]), "", "")
    }
    SendBotRequest(bot, "POST", "/channels/" bot.channel "/messages", BotPanel(), (request) => KeepBotPanel(bot, request))
}

KeepBotPanel(bot, request) {
    if (request.Status = 403 || request.Status = 404) {
        ShowDigProblem("The Discord bot cannot post in that channel. Invite it to the server and check the channel ID.")
        return
    }
    if (request.Status != 200)
        return
    panelFile := FileOpen(BOT_PANEL_PATH, "w", "UTF-8")
    panelFile.Write(bot.channel "/" JSON.parse(request.ResponseText)["id"])
    panelFile.Close()
}

BotPanel() {
    rows := []
    for buttons in BOT_BUTTON_ROWS {
        row := { type: 1, components: [] }
        for button in buttons
            row.components.Push({ type: 2, style: button.HasOwnProp("style") ? button.style : BOT_STYLE_GREY, label: button.label, custom_id: button.id })
        rows.Push(row)
    }
    embed := { title: "DIG Macro on " A_ComputerName, description: "Buttons for this PC. Only you see the answers.", color: DISCORD_COLOR_INFO }
    return { embeds: [embed], components: rows }
}

; path is under DISCORD_API; body an object sent as JSON, or "".
SendBotRequest(bot, method, path, body, onDone) {
    options := { headers: Map("Authorization", "Bot " bot.token, "Content-Type", "application/json; charset=utf-8") }
    if (body != "")
        options.body := JSON.stringify(body)
    if (onDone)
        options.onDone := onDone
    SendHttpAsync(method, DISCORD_API path, options)
}

; Fills in the "thinking" answer the gateway gave the press.
ReplyToButton(entry, message) {
    if (!g_Bot || g_Bot.appId = "")
        return
    url := Format("{}/webhooks/{}/{}/messages/@original", DISCORD_API, g_Bot.appId, entry["token"])
    SendHttpAsync("PATCH", url, { headers: Map("Content-Type", "application/json; charset=utf-8"), body: JSON.stringify(message) })
}

IsBotOwner(userId) {
    return g_Bot && HasName(g_Bot.owners, userId)
}

AddDiscordBotSettings(dialog) {
    group := AddSettingsGroup(dialog, NextGroupPosition(), "Discord bot")
    dialog.AddText(FirstGroupRow() " w" DIG_GROUP_INNER_WIDTH, BOT_TOKEN_TEXT)
    token := dialog.AddEdit(GroupRow(6) " w" DIG_GROUP_INNER_WIDTH " r1 Password", g_DiscordBotToken)
    token.OnEvent("Change", (control, *) => OnBotTokenChanged(control))
    dialog.AddText(GroupRow(10) " w" DIG_GROUP_INNER_WIDTH, BOT_CHANNEL_TEXT)
    channel := dialog.AddEdit(GroupRow(6) " w" (DIG_GROUP_INNER_WIDTH - BOT_INVITE_WIDTH - 8) " r1 Number", g_DiscordBotChannel)
    channel.OnEvent("Change", (control, *) => OnBotChannelChanged(control))
    invite := dialog.AddButton("x+8 yp-1 w" BOT_INVITE_WIDTH, "Invite the bot")
    invite.OnEvent("Click", (*) => InviteBot())
    test := dialog.AddButton("xp y+6 w" BOT_INVITE_WIDTH, "Test")
    test.OnEvent("Click", (*) => TestBot())
    FitSettingsGroup(group, test)
}

TestBot() {
    result := BotTestResult()
    MsgBox(result.text, "Discord bot", (result.ok ? "Iconi " : "Icon! ") DIG_MSGBOX_OPTIONS)
}

; { ok, text }: what Discord says of the token, then of the channel.
BotTestResult() {
    if (BotApplicationId(g_DiscordBotToken) = "")
        return { ok: false, text: "Paste the bot token first." }
    try {
        botUser := GetFromDiscord("/users/@me")
        if (botUser.status = 401)
            return { ok: false, text: "Discord refused the bot token. Reset it in the Developer Portal and paste the new one." }
        if (botUser.status != 200)
            return BOT_UNREACHABLE_RESULT
        if (!RegExMatch(g_DiscordBotChannel, BOT_CHANNEL_PATTERN))
            return { ok: false, text: Format("The token works ({}). Paste the channel ID next.", botUser.json["username"]) }
        channel := GetFromDiscord("/channels/" g_DiscordBotChannel)
    } catch {
        return BOT_UNREACHABLE_RESULT
    }
    return BotChannelResult(botUser.json["username"], channel)
}

BotChannelResult(botName, channel) {
    if (channel.status = 200)
        return { ok: true, text: Format("{} is ready to post its buttons in #{}.", botName, channel.json["name"]) }
    if (channel.status = 404)
        return { ok: false, text: "No channel has that ID. Copy it again from Discord." }
    return { ok: false, text: Format("{} cannot see that channel. Add it to the server with Invite the bot, or let it view the channel.", botName) }
}

; { status, json }, json "" unless Discord answered 200.
GetFromDiscord(path) {
    request := SendHttpRequest("GET", DISCORD_API path, Map("Authorization", "Bot " g_DiscordBotToken))
    return { status: request.Status, json: request.Status = 200 ? JSON.parse(request.ResponseText) : "" }
}

InviteBot() {
    appId := BotApplicationId(g_DiscordBotToken)
    if (appId = "") {
        ShowDigProblem("Paste the bot token first.")
        return
    }
    Run(Format(BOT_INVITE_URL, appId, BOT_PERMISSIONS))
}

OnBotTokenChanged(control) {
    global g_DiscordBotToken

    g_DiscordBotToken := Trim(control.Text)
    SaveDigSettings()
}

OnBotChannelChanged(control) {
    global g_DiscordBotChannel

    g_DiscordBotChannel := Trim(control.Text)
    SaveDigSettings()
}

LoadDiscordBotSettings(saved) {
    global g_DiscordBotToken, g_DiscordBotChannel

    if (saved.HasOwnProp("discordBotToken"))
        g_DiscordBotToken := saved.discordBotToken
    if (saved.HasOwnProp("discordBotChannel"))
        g_DiscordBotChannel := saved.discordBotChannel
}
