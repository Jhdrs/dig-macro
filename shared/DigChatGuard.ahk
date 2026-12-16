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

; Chat guard (Guard tab): a player who writes a watched word in the chat counts
; as watched while they are in the server, and the server guard's action
; applies. Each message in Roblox's chat window is a frame named
; "<sender's user id>-{<message id>}" (0 or no id for the game's own notices);
; its BodyText holds the rich text of the sender's prefix and the message, and
; PrefixText the prefix alone (read on 2026-12-14). Messages already in the
; window when the guard first looks are not counted.

global CHAT_MESSAGES_PATH := ["ExperienceChat", "appLayout", "chatWindow", "contentFrame", "scrollingView", "bottomLockedScrollView", "scrollView"]
global CHAT_SENDER_PATTERN := "^(\d+)-\{"
global CHAT_DEFAULT_WORDS := ["macro", "macros", "macroing", "report", "afk", "bot", "bots", "botting"]
global CHAT_GUARD_TEXT := "Watch the chat for these words (separated by commas):"
global CHAT_GUARD_NOTE := "A player who writes one counts as watched while they are in the server, and the run does what In the server says."
global CHAT_ENTITIES := Map("&lt;", "<", "&gt;", ">", "&quot;", '"', "&apos;", "'", "&amp;", "&")

global g_ChatGuard := false
global g_ChatWords := CHAT_DEFAULT_WORDS.Clone()

NoteChat(guard, inServer) {
    if (!g_ChatGuard) {
        guard.chatting := []
        return
    }
    for message in NewChatMessages(guard)
        FlagChatMessage(guard, message)
    guard.chatting := NamesInServer(guard.chatFlagged, inServer)
}

; The messages added to the chat window since the last look.
NewChatMessages(guard) {
    firstLook := guard.chatSeen = ""
    if (firstLook)
        guard.chatSeen := Map()
    fresh := []
    for message in ReadChatMessages() {
        name := ReadInstanceName(message)
        if (guard.chatSeen.Has(name))
            continue
        guard.chatSeen[name] := true
        if (!firstLook)
            fresh.Push(message)
    }
    return fresh
}

ReadChatMessages() {
    view := FindChildPath(FindChildByName(GetDataModel(), "CoreGui"), CHAT_MESSAGES_PATH)
    return view ? ReadChildren(view) : []
}

; Flags the sender when the message holds a watched word; your own messages and
; the game's notices are skipped.
FlagChatMessage(guard, message) {
    if (!RegExMatch(ReadInstanceName(message), CHAT_SENDER_PATTERN, &sender) || sender[1] = 0)
        return
    if (sender[1] = ReadPlayerUserId(GetLocalPlayer()))
        return
    word := WatchedWordIn(ChatMessageText(message))
    if (word = "")
        return
    name := PlayerNameByUserId(sender[1])
    if (name = "" || HasName(guard.chatFlagged, name))
        return
    guard.chatFlagged.Push(name)
    NoteServerChange("chat_word", Format('{} wrote "{}" in the chat.', name, word))
}

; The message without the sender's prefix.
ChatMessageText(message) {
    body := PlainChatText(ReadGuiText(FindChildPath(message, ["TextMessage", "BodyText"])))
    prefix := PlainChatText(ReadGuiText(FindChildPath(message, ["TextMessage", "PrefixText"])))
    if (prefix != "" && SubStr(body, 1, StrLen(prefix)) = prefix)
        return SubStr(body, StrLen(prefix) + 1)
    return body
}

PlainChatText(richText) {
    text := RegExReplace(richText, "<[^>]*>")
    for entity, character in CHAT_ENTITIES
        text := StrReplace(text, entity, character)
    return text
}

; The first watched word that stands as a whole word in text, or "".
WatchedWordIn(text) {
    for word in g_ChatWords {
        if (RegExMatch(text, "i)(?<![\p{L}\p{N}_])\Q" word "\E(?![\p{L}\p{N}_])"))
            return word
    }
    return ""
}

PlayerNameByUserId(userId) {
    players := GetPlayers()
    if (!players)
        return ""
    for player in ReadChildren(players) {
        if (ReadPlayerUserId(player) = userId)
            return ReadInstanceName(player)
    }
    return ""
}

AddChatGuardSettings(dialog, position) {
    group := AddSettingsGroup(dialog, position, "Chat")
    box := dialog.AddCheckbox(FirstGroupRow() " w" DIG_GROUP_INNER_WIDTH (g_ChatGuard ? " Checked" : ""), CHAT_GUARD_TEXT)
    box.OnEvent("Click", (control, *) => OnChatGuardClicked(control))
    words := dialog.AddEdit(GroupRow(6) " w" DIG_GROUP_INNER_WIDTH, JoinNames(g_ChatWords))
    words.OnEvent("Change", (control, *) => OnChatWordsChanged(control))
    FitSettingsGroup(group, dialog.AddText(GroupRow(8) " w" DIG_GROUP_INNER_WIDTH " " ThemeColor("note"), CHAT_GUARD_NOTE))
}

OnChatGuardClicked(control) {
    global g_ChatGuard

    g_ChatGuard := control.Value = 1
    SaveDigSettings()
}

OnChatWordsChanged(control) {
    global g_ChatWords

    g_ChatWords := ParseChatWords(control.Text)
    SaveDigSettings()
}

; Lower case, without repeats; a backslash would end the word's \Q...\E.
ParseChatWords(text) {
    words := []
    for each in StrSplit(StrReplace(text, "\"), ",") {
        word := StrLower(Trim(each))
        if (word != "" && !HasName(words, word))
            words.Push(word)
    }
    return words
}

LoadChatGuardSettings(saved) {
    global g_ChatGuard, g_ChatWords

    g_ChatGuard := saved.HasOwnProp("chatGuard") && saved.chatGuard = 1
    if (saved.HasOwnProp("chatWords") && saved.chatWords is Array)
        g_ChatWords := ParseChatWords(JoinNames(saved.chatWords))
}
