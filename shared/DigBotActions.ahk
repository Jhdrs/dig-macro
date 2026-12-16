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

; What each button of the Discord bot does. A press arrives from a timer, which
; may come between two steps of a dig: stopping is safe then (F1 does the same),
; while a pause and leaving the server are asked of the dig tick, which acts on
; them between digs, as the guards do.

global BOT_ACTIONS := Map("report", BotReport, "players", BotPlayers, "screenshot", BotScreenshot
    , "startstop", BotStartStop, "pause", BotPause, "leave", BotLeave)
global BOT_PICTURE_NAME := "roblox.png"
global BOT_PICTURE_PATH := A_Temp "\dig-macro-screenshot.png"
; PrintWindow: the client area only, drawn by the game itself (DirectX).
global PW_CLIENT_RENDERED := 3
global PNG_ENCODER_CLSID := "{557CF406-1A04-11D3-9A73-0000F81EF32E}"

; While true, a start asks no question: nobody is at the PC to answer.
global g_StartingFromDiscord := false

HandleBotButton(entry) {
    if (!IsBotOwner(entry["user"])) {
        ReplyToButton(entry, BotText("Only the bot's owner can use these buttons."))
        return
    }
    action := BOT_ACTIONS.Get(entry["button"], "")
    if (action)
        action.Call(entry)
}

BotText(text) {
    return { content: text }
}

BotReport(entry) {
    if (!DigRun) {
        ReplyToButton(entry, { embeds: [{ title: "DIG Macro: not digging", description: g_DigStatus.text, color: DISCORD_COLOR_STOPPED }] })
        return
    }
    SampleMoney(DigRun.discord)
    state := DigRun.discordPause.wanted ? "Paused" : "Running"
    ReplyToButton(entry, { embeds: [StatusEmbed(DigRun, state, DISCORD_COLOR_RUNNING)] })
}

BotPlayers(entry) {
    try {
        AttachForDig()
        names := PlayerNamesInServer()
        me := ReadInstanceName(GetLocalPlayer())
    } catch {
        ReplyToButton(entry, BotText("Roblox is not in DIG."))
        return
    }
    others := NamesNotIn(names, [me])
    if (!others.Length) {
        ReplyToButton(entry, BotText("Nobody else is in the server."))
        return
    }
    ReplyToButton(entry, BotText(Format("{} in the server: {}", others.Length, JoinNames(others))))
}

BotStartStop(entry) {
    global g_StartingFromDiscord

    if (DigRun) {
        StopDigMacro()
        ReplyToButton(entry, BotText("Stopped."))
        return
    }
    if (g_BackgroundControl) {
        ReplyToButton(entry, BotText("Runs happen in the background session; start them from the PC."))
        return
    }
    if (FocusRoblox()) {
        g_StartingFromDiscord := true
        try {
            StartDigMacro()
        } finally {
            g_StartingFromDiscord := false
        }
    }
    ReplyToButton(entry, BotText(DigRun ? "Started." : "Not started: " g_DigStatus.text))
}

BotPause(entry) {
    if (!DigRun) {
        ReplyToButton(entry, BotText("Not digging."))
        return
    }
    pause := DigRun.discordPause
    pause.wanted := !pause.wanted
    ReplyToButton(entry, BotText(pause.wanted ? "Pausing after this dig." : "Digging again."))
}

BotLeave(entry) {
    if (DigRun) {
        DigRun.discordLeave := entry
        return
    }
    if (!FocusRoblox()) {
        ReplyToButton(entry, BotText(g_DigStatus.text))
        return
    }
    ReleaseGameInputs()
    ReplyToButton(entry, BotText(LeaveExperienceWithKeys() ? "Left the server." : "Leaving the server did not work."))
}

; From the dig tick, between digs: true while the run waits for the player to
; resume it from Discord.
IsPausedFromDiscord(pause) {
    if (!pause.wanted) {
        if (pause.paused) {
            ResumeRunFor(pause)
            ShowDigStatus("Digging again.")
        }
        return false
    }
    if (DigRun.parts) {
        UpdateDigStatus("Pausing after this dig.")
        return false
    }
    if (!pause.paused)
        PauseRunFor(pause)
    UpdateDigStatus("Paused from Discord.")
    return true
}

NewDiscordPause() {
    return { wanted: false, paused: false, pausedAt: 0, pausedMs: 0 }
}

; From the dig tick. Ends the run.
LeaveServerFromDiscord(entry) {
    LeaveServer("Asked from Discord.")
    ReplyToButton(entry, BotText(g_DigStatus.text))
}

BotScreenshot(entry) {
    hwnd := WinExist("ahk_exe " ROBLOX_INSTANCE)
    if (!hwnd || !CaptureWindowPng(hwnd, BOT_PICTURE_PATH)) {
        ReplyToButton(entry, BotText("Roblox is not open."))
        return
    }
    ReplyWithPicture(entry, BOT_PICTURE_PATH)
}

; Minimised, the game draws nothing and the picture is black.
CaptureWindowPng(hwnd, path) {
    WinGetClientPos(, , &width, &height, hwnd)
    if (width <= 0 || height <= 0)
        return false
    screen := DllCall("GetDC", "Ptr", 0, "Ptr")
    memory := DllCall("CreateCompatibleDC", "Ptr", screen, "Ptr")
    bitmap := DllCall("CreateCompatibleBitmap", "Ptr", screen, "Int", width, "Int", height, "Ptr")
    previous := DllCall("SelectObject", "Ptr", memory, "Ptr", bitmap, "Ptr")
    drawn := DllCall("PrintWindow", "Ptr", hwnd, "Ptr", memory, "UInt", PW_CLIENT_RENDERED)
    DllCall("SelectObject", "Ptr", memory, "Ptr", previous)
    saved := drawn && SaveBitmapPng(bitmap, path)
    DllCall("DeleteObject", "Ptr", bitmap)
    DllCall("DeleteDC", "Ptr", memory)
    DllCall("ReleaseDC", "Ptr", 0, "Ptr", screen)
    return saved
}

SaveBitmapPng(bitmap, path) {
    StartGdiplus()
    DllCall(GdipProc("GdipCreateBitmapFromHBITMAP"), "Ptr", bitmap, "Ptr", 0, "Ptr*", &image := 0)
    if (!image)
        return false
    encoder := Buffer(16)
    DllCall("ole32\CLSIDFromString", "WStr", PNG_ENCODER_CLSID, "Ptr", encoder)
    status := DllCall(GdipProc("GdipSaveImageToFile"), "Ptr", image, "WStr", path, "Ptr", encoder, "Ptr", 0)
    DllCall(GdipProc("GdipDisposeImage"), "Ptr", image)
    return status = 0
}

; Discord takes a file as one part of a multipart form, with the message as JSON
; in another.
ReplyWithPicture(entry, path) {
    if (!g_Bot || g_Bot.appId = "")
        return
    boundary := "dig-macro-" A_TickCount
    message := JSON.stringify({ content: "", attachments: [{ id: 0, filename: BOT_PICTURE_NAME }] })
    head := Format('--{1}`r`nContent-Disposition: form-data; name="payload_json"`r`nContent-Type: application/json`r`n`r`n{2}`r`n'
        . '--{1}`r`nContent-Disposition: form-data; name="files[0]"; filename="{3}"`r`nContent-Type: image/png`r`n`r`n', boundary, message, BOT_PICTURE_NAME)
    body := JoinBytes([Utf8Bytes(head), FileRead(path, "RAW"), Utf8Bytes("`r`n--" boundary "--`r`n")])
    url := Format("{}/webhooks/{}/{}/messages/@original", DISCORD_API, g_Bot.appId, entry["token"])
    SendHttpAsync("PATCH", url, { headers: Map("Content-Type", "multipart/form-data; boundary=" boundary), body: body })
}

; Without the closing zero StrPut writes.
Utf8Bytes(text) {
    bytes := Buffer(StrPut(text, "UTF-8"))
    StrPut(text, bytes, "UTF-8")
    bytes.Size -= 1
    return bytes
}

; One byte array, as a request body.
JoinBytes(parts) {
    size := 0
    for part in parts
        size += part.Size
    joined := ComObjArray(0x11, size)
    DllCall("oleaut32\SafeArrayAccessData", "Ptr", ComObjValue(joined), "Ptr*", &data := 0)
    for part in parts {
        DllCall("RtlMoveMemory", "Ptr", data, "Ptr", part, "UPtr", part.Size)
        data += part.Size
    }
    DllCall("oleaut32\SafeArrayUnaccessData", "Ptr", ComObjValue(joined))
    return joined
}
