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

; Block and rejoin (Guard tab): a player in the server, or one who stays near,
; is blocked from Roblox's menu (Esc, People, the "..." on their card, Block,
; then Block in the confirmation) and the run rejoins a public server. Roblox
; does not place a player in a server with someone they blocked, so while DIG
; has few servers the new one is empty. Only a card that offers Add friend is
; blocked: friends, pending requests and players already blocked offer none.
; The menu's layout was read on 2026-12-10.

global BLOCK_HOP_AFTER_PAUSE := "pause"
global BLOCK_HOP_AFTER_KEEP := "keep"
global BLOCK_HOP_AFTER_STOP := "stop"
global BLOCK_HOP_AFTER_AGAIN := "again"
global BLOCK_HOP_AFTER_CHOICES := [
    { mode: BLOCK_HOP_AFTER_PAUSE, label: "Pause while they are here" },
    { mode: BLOCK_HOP_AFTER_KEEP, label: "Keep digging" },
    { mode: BLOCK_HOP_AFTER_STOP, label: "Stop the run" },
    { mode: BLOCK_HOP_AFTER_AGAIN, label: "Block and rejoin again" }
]
global BLOCK_HOP_CHECK_MS := 1000
global BLOCK_HOP_HOUR_MS := 3600000
global BLOCK_HOP_UI_WAIT_MS := 3000
global BLOCK_HOP_POLL_MS := 50
global BLOCK_HOP_LIST_SCROLLS := 6
global BLOCK_HOP_SCROLL_SETTLE_MS := 300
global BLOCK_HOP_MENU_CLOSE_PRESSES := 3

global BLOCK_OUTCOME_BLOCKED := "blocked"
global BLOCK_OUTCOME_SPARED := "spared"
global BLOCK_OUTCOME_GONE := "gone"
; A friend's card is not found by its @username, so a player in the server
; without one is spared.
global BLOCK_OUTCOME_NO_CARD := "spared: no card in the People menu"

global ROBLOX_MENU_PATH := ["RobloxGui", "SettingsClippingShield", "SettingsShield"]
global MENU_PEOPLE_TAB_PATH := ["MenuContainer", "Page", "HubBar", "TabHeaderContainer", "HubBarContainer", "PeopleTab"]
global MENU_PAGE_VIEW_PATH := ["MenuContainer", "Page", "PageViewClipper", "PageView"]
global MENU_PEOPLE_LIST_PATH := ["MenuContainer", "Page", "PageViewClipper", "PageView", "PageViewInnerFrame", "peoplepage", "FocusRoot", "PeopleReactView", "People"]
global PEOPLE_CARD_HANDLE_PATH := ["Item", "CardContent", "CardDetails", "NameContainer", "Handle"]
global PEOPLE_CARD_THUMBNAIL_PATH := ["Item", "CardContent", "CardThumbnail"]
; The Add friend button stays in every card, hidden (and its background sized
; 0) on yours, a friend's and a blocked player's.
global PEOPLE_CARD_ADD_FRIEND_PATH := ["Item", "CardContent", "CardDetails", "ConnectButtonBackground", "ConnectButton"]
global PEOPLE_CARD_ADD_FRIEND_ICON := "person-plus"
global PEOPLE_CARD_MENU_PATH := ["Item", "CardContent", "CardThumbnail", "ThumbnailHeaderBar", "CardMenuBackground", "Anchor", "MenuAnchor", "Button"]
global CARD_MENU_ITEMS_PATH := ["SafeAreaFrame", "Content", "Content", "Menu", "Group"]
global BLOCK_CONFIRM_BUTTONS_PATH := ["SafeAreaFrame", "BlockingModalScreen", "BlockingModalContainerWrapper", "BlockingModal", "AlertModal", "AlertContents", "Footer", "Buttons"]
; The confirmation also offers "Block and report", which is never clicked.
global BLOCK_CONFIRM_TEXT := "Block"

global BLOCK_HOP_IN_SERVER_TEXT := "When another player is in the server"
global BLOCK_HOP_NEAR_TEXT := "When a player stays within"
global BLOCK_HOP_LIMIT_TEXT := "At most"
global BLOCK_HOP_LIMIT_AFTER_TEXT := "rejoins an hour, then:"
global BLOCK_HOP_NOTE := "Between digs, into a public server. Friends are never blocked. Blocks stay on your Roblox account."

global g_BlockHop := { inServer: false, near: false, studs: 50, seconds: 10, perHour: 4, after: BLOCK_HOP_AFTER_PAUSE }

; Shares the guards' { paused, pausedAt, pausedMs }.
NewBlockHop() {
    return { checkAt: 0, targets: [], nearSince: Map(), spared: Map(), blocked: Map(), hops: [], paused: false, pausedAt: 0, pausedMs: 0 }
}

; True while the run must not dig.
IsHeldByBlockHop(watch) {
    if (A_TickCount >= watch.checkAt) {
        watch.checkAt := A_TickCount + BLOCK_HOP_CHECK_MS
        watch.targets := BlockHopTargets(watch)
    }
    if (!IsBlockHopHolding(watch)) {
        if (watch.paused)
            ResumeAfterBlockHop(watch)
        return false
    }
    if (DigRun.parts) {
        UpdateDigStatus(Format("{} Acting after this dig.", BlockHopTargetsText(watch)))
        return false
    }
    if (HopsLeftThisHour(watch) > 0 || g_BlockHop.after = BLOCK_HOP_AFTER_AGAIN) {
        BlockAndRejoin(watch)
        return true
    }
    if (g_BlockHop.after = BLOCK_HOP_AFTER_STOP) {
        FailDigMacro(Format("Stopped: {}", BlockHopTargetsText(watch)))
        return true
    }
    PauseForBlockHop(watch)
    return true
}

; Whether no dig may start: someone is to be blocked, unless this hour's rejoins
; are used up and the choice is to keep digging.
IsBlockHopHolding(watch) {
    if (!watch.targets.Length)
        return false
    return HopsLeftThisHour(watch) > 0 || g_BlockHop.after != BLOCK_HOP_AFTER_KEEP
}

HopsLeftThisHour(watch) {
    while (watch.hops.Length && A_TickCount - watch.hops[1] >= BLOCK_HOP_HOUR_MS)
        watch.hops.RemoveAt(1)
    return g_BlockHop.perHour - watch.hops.Length
}

BlockHopTargetsText(watch) {
    return Format("{} in the server.", JoinNames(watch.targets))
}

; Usernames to block now. Anyone near is in the server too.
BlockHopTargets(watch) {
    if (g_BlockHop.inServer)
        return OthersInServer(watch.spared)
    if (g_BlockHop.near)
        return PlayersNearLongEnough(watch)
    return []
}

OthersInServer(spared) {
    me := ReadInstanceName(GetLocalPlayer())
    others := []
    for name in PlayerNamesInServer() {
        if (name != me && !spared.Has(name))
            others.Push(name)
    }
    return others
}

; Players within the chosen studs for the chosen time without a break.
PlayersNearLongEnough(watch) {
    myRoot := ReadPartFrame(GetRootPart(GetCharacter()))
    near := Map()
    for other in (myRoot ? ReadOtherPlayers() : []) {
        if (!watch.spared.Has(other.name) && StudsBetween(other.position, myRoot.position) <= g_BlockHop.studs)
            near[other.name] := watch.nearSince.Get(other.name, A_TickCount)
    }
    watch.nearSince := near
    targets := []
    for name, since in near {
        if (A_TickCount - since >= g_BlockHop.seconds * 1000)
            targets.Push(name)
    }
    return targets
}

PauseForBlockHop(watch) {
    if (!watch.paused) {
        PauseRunFor(watch)
        LogDigEvent("block_hop_pause", "", [BlockHopTargetsText(watch)])
    }
    UpdateDigStatus(Format("Paused: {} No rejoins left this hour.", BlockHopTargetsText(watch)))
}

ResumeAfterBlockHop(watch) {
    ResumeRunFor(watch)
    LogDigEvent("block_hop_resume")
    ShowDigStatus("Digging again.")
}

; A player the menu could not block is still left behind: the rejoin may find
; another server anyway.
BlockAndRejoin(watch) {
    ReleaseGameInputs()
    StopTurnAhead()
    if (watch.paused) {
        watch.pausedMs += A_TickCount - watch.pausedAt
        watch.paused := false
    }
    leftFor := BlockPlayers(watch)
    menuClosed := CloseRobloxMenu()
    watch.targets := []
    watch.nearSince := Map()
    if (!leftFor.Length && menuClosed)
        return
    watch.hops.Push(A_TickCount)
    HopServer(leftFor.Length ? Format("Blocked {}.", JoinNames(leftFor)) : "Roblox's menu did not close.", SERVER_HOP_PUBLIC)
}

; The players the run leaves the server for: blocked now or earlier in the run
; (a server Roblox should not have joined), or not blockable through the menu.
BlockPlayers(watch) {
    toBlock := []
    for name in watch.targets {
        if (!watch.blocked.Has(name))
            toBlock.Push(name)
    }
    if (!toBlock.Length)
        return watch.targets
    ShowDigStatus(Format("Blocking {}...", JoinNames(toBlock)))
    leftFor := []
    for name in watch.targets {
        if (NoteBlockOutcome(watch, name, watch.blocked.Has(name) ? BLOCK_OUTCOME_BLOCKED : BlockFromPeoplePage(name)))
            leftFor.Push(name)
    }
    return leftFor
}

; Whether the run leaves the server for name. Spared and blocked players are
; remembered for the rest of the run.
NoteBlockOutcome(watch, name, outcome) {
    LogDigEvent("block", "", [name, outcome])
    if (outcome = BLOCK_OUTCOME_SPARED || outcome = BLOCK_OUTCOME_NO_CARD)
        watch.spared[name] := true
    if (outcome = BLOCK_OUTCOME_BLOCKED)
        watch.blocked[name] := true
    return outcome != BLOCK_OUTCOME_SPARED && outcome != BLOCK_OUTCOME_NO_CARD && outcome != BLOCK_OUTCOME_GONE
}

; BLOCK_OUTCOME_*, or what went wrong. The People tab is chosen again for each
; player, as a stray click can leave it for a profile.
BlockFromPeoplePage(name) {
    if (!OpenPeoplePage())
        return "the People menu did not open"
    card := ShowPeopleCard(name)
    if (!card)
        return HasName(PlayerNamesInServer(), name) ? BLOCK_OUTCOME_NO_CARD : BLOCK_OUTCOME_GONE
    if (!IsAddFriendOffered(card))
        return BLOCK_OUTCOME_SPARED
    HoverGuiRect(ReadGuiRect(FindChildPath(card, PEOPLE_CARD_THUMBNAIL_PATH)))
    if (!ClickWhenShown(() => VisibleGuiAt(card, PEOPLE_CARD_MENU_PATH)))
        return "no ... button on the card"
    if (!ClickWhenShown(CardMenuBlock))
        return "no Block in the card's menu (only " CardMenuItemNames() ")"
    if (!ClickWhenShown(FindBlockConfirm))
        return "no Block in the confirmation"
    return WaitUntilTrue(() => !FindBlockConfirm(), BLOCK_HOP_UI_WAIT_MS) ? BLOCK_OUTCOME_BLOCKED : "the confirmation stayed open"
}

CardMenuBlock() {
    items := FindInOverlays(CARD_MENU_ITEMS_PATH)
    return items ? VisibleGuiAt(items, ["block"]) : 0
}

CardMenuItemNames() {
    items := FindInOverlays(CARD_MENU_ITEMS_PATH)
    names := ""
    for item in (items ? ReadChildren(items) : [])
        names .= (names = "" ? "" : " ") ReadInstanceName(item)
    return names = "" ? "nothing" : names
}

IsAddFriendOffered(card) {
    button := VisibleGuiAt(card, PEOPLE_CARD_ADD_FRIEND_PATH)
    icon := button ? FindChildByName(button, "Icon") : 0
    return icon && ReadGuiRect(ReadParent(button)) && ReadGuiText(icon) == PEOPLE_CARD_ADD_FRIEND_ICON
}

; The card of name scrolled fully into the page's view, or 0. The list itself
; runs on below the menu's Leave and Resume buttons; the page view it scrolls in
; ends above them.
ShowPeopleCard(name) {
    list := FindMenuPart(MENU_PEOPLE_LIST_PATH)
    pageView := ReadGuiRect(FindMenuPart(MENU_PAGE_VIEW_PATH))
    if (!list || !pageView)
        return 0
    Loop BLOCK_HOP_LIST_SCROLLS + 1 {
        card := FindPeopleCard(list, name)
        cardRect := card ? ReadGuiRect(card) : 0
        if (cardRect && cardRect.y >= pageView.y && cardRect.y + cardRect.h <= pageView.y + pageView.h)
            return card
        HoverGuiRect(pageView)
        Send(cardRect && cardRect.y < pageView.y ? "{WheelUp}" : "{WheelDown}")
        WaitUntilQpc(QpcMs() + BLOCK_HOP_SCROLL_SETTLE_MS)
    }
    return 0
}

; The list only holds the cards near its view; each card shows "@username".
FindPeopleCard(list, name) {
    for item in ReadChildren(list) {
        handle := FindChildPath(item, PEOPLE_CARD_HANDLE_PATH)
        if (handle && ReadGuiText(handle) = "@" name)
            return item
    }
    return 0
}

OpenPeoplePage() {
    if (!IsRobloxMenuOpen())
        Send("{Esc}")
    if (!WaitUntilTrue(IsRobloxMenuOpen, BLOCK_HOP_UI_WAIT_MS))
        return false
    if (!ClickWhenShown(() => FindMenuPart(MENU_PEOPLE_TAB_PATH)))
        return false
    return WaitForGui(() => FindMenuPart(MENU_PEOPLE_LIST_PATH)) != 0
}

; Esc first closes a card's menu or the confirmation, then the menu itself.
; Whether the menu is closed.
CloseRobloxMenu() {
    Loop BLOCK_HOP_MENU_CLOSE_PRESSES {
        if (!IsRobloxMenuOpen())
            return true
        Send("{Esc}")
        WaitUntilTrue(() => !IsRobloxMenuOpen(), BLOCK_HOP_UI_WAIT_MS)
    }
    return !IsRobloxMenuOpen()
}

IsRobloxMenuOpen() {
    return RobloxMenu() != 0
}

RobloxMenu() {
    coreGui := FindChildByName(GetDataModel(), "CoreGui")
    shield := coreGui ? FindChildPath(coreGui, ROBLOX_MENU_PATH) : 0
    return (shield && ReadGuiVisible(shield) = 1) ? shield : 0
}

FindMenuPart(path) {
    shield := RobloxMenu()
    return shield ? VisibleGuiAt(shield, path) : 0
}

; CoreGui holds two FoundationOverlays; a popup can be in either.
FindInOverlays(path) {
    coreGui := FindChildByName(GetDataModel(), "CoreGui")
    for child in (coreGui ? ReadChildren(coreGui) : []) {
        found := ReadInstanceName(child) = "FoundationOverlay" ? VisibleGuiAt(child, path) : 0
        if (found)
            return found
    }
    return 0
}

FindBlockConfirm() {
    buttons := FindInOverlays(BLOCK_CONFIRM_BUTTONS_PATH)
    for button in (buttons ? ReadChildren(buttons) : []) {
        label := FindChildByName(button, "Text")
        if (label && ReadGuiText(label) == BLOCK_CONFIRM_TEXT)
            return button
    }
    return 0
}

; The element at path under root while it is shown on screen, or 0.
VisibleGuiAt(root, path) {
    element := FindChildPath(root, path)
    return (element && ReadGuiVisible(element) != 0 && ReadGuiRect(element)) ? element : 0
}

WaitForGui(find) {
    deadline := QpcMs() + BLOCK_HOP_UI_WAIT_MS
    while (QpcMs() < deadline) {
        element := find()
        if (element)
            return element
        WaitUntilQpc(QpcMs() + BLOCK_HOP_POLL_MS)
    }
    return 0
}

ClickWhenShown(find) {
    element := WaitForGui(find)
    rect := element ? WaitForSteadyRect(element) : 0
    if (!rect)
        return false
    ClickGuiRect(rect)
    return true
}

AddBlockHopSettings(dialog, position) {
    group := AddSettingsGroup(dialog, position, "Block and rejoin")
    inServer := dialog.AddCheckbox(FirstGroupRow() " w" DIG_GROUP_INNER_WIDTH (g_BlockHop.inServer ? " Checked" : ""), BLOCK_HOP_IN_SERVER_TEXT)
    inServer.OnEvent("Click", (control, *) => SetBlockHopSetting("inServer", control.Value = 1))
    near := dialog.AddCheckbox(GroupRow(8) (g_BlockHop.near ? " Checked" : ""), BLOCK_HOP_NEAR_TEXT)
    near.OnEvent("Click", (control, *) => SetBlockHopSetting("near", control.Value = 1))
    AddBlockHopNumber(dialog, "studs", "studs for")
    AddBlockHopNumber(dialog, "seconds", "s")
    dialog.AddText(GroupRow(12), BLOCK_HOP_LIMIT_TEXT)
    AddBlockHopNumber(dialog, "perHour", BLOCK_HOP_LIMIT_AFTER_TEXT)
    after := dialog.AddDropDownList(GroupRow(4) " w" DIG_GROUP_INNER_WIDTH " Choose" BlockHopAfterIndex(), BlockHopAfterLabels())
    after.OnEvent("Change", (control, *) => SetBlockHopSetting("after", BLOCK_HOP_AFTER_CHOICES[control.Value].mode))
    FitSettingsGroup(group, dialog.AddText(GroupRow(8) " w" DIG_GROUP_INNER_WIDTH " " ThemeColor("note"), BLOCK_HOP_NOTE))
}

; A number field for g_BlockHop.%key%, then label after it on the same row.
AddBlockHopNumber(dialog, key, label) {
    field := dialog.AddEdit("x+6 yp-3 w" DISCORD_REPORT_FIELD_WIDTH " Number", g_BlockHop.%key%)
    field.OnEvent("Change", (control, *) => OnBlockHopNumberChanged(control, key))
    dialog.AddText("x+6 yp+3", label)
}

OnBlockHopNumberChanged(control, key) {
    if (IsInteger(control.Text) && Integer(control.Text) > 0)
        SetBlockHopSetting(key, Integer(control.Text))
}

; Read at each check, so a change applies while digging.
SetBlockHopSetting(key, value) {
    g_BlockHop.%key% := value
    SaveDigSettings()
}

BlockHopAfterLabels() {
    labels := []
    for choice in BLOCK_HOP_AFTER_CHOICES
        labels.Push(choice.label)
    return labels
}

BlockHopAfterIndex() {
    for choice in BLOCK_HOP_AFTER_CHOICES {
        if (choice.mode = g_BlockHop.after)
            return A_Index
    }
    return 1
}

LoadBlockHopSettings(saved) {
    if (!saved.HasOwnProp("blockHop") || !IsObject(saved.blockHop))
        return
    stored := saved.blockHop
    for key in ["inServer", "near"] {
        if (stored.HasOwnProp(key))
            g_BlockHop.%key% := stored.%key% = 1
    }
    for key in ["studs", "seconds", "perHour"] {
        if (stored.HasOwnProp(key) && IsInteger(stored.%key%) && stored.%key% > 0)
            g_BlockHop.%key% := Integer(stored.%key%)
    }
    if (stored.HasOwnProp("after") && HasBlockHopAfter(stored.after))
        g_BlockHop.after := stored.after
}

HasBlockHopAfter(mode) {
    for choice in BLOCK_HOP_AFTER_CHOICES {
        if (choice.mode = mode)
            return true
    }
    return false
}
