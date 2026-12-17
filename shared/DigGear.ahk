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

; Gear swap: while the chosen weather or event is active, the Equipment Bag
; (opened from the hotbar) equips the chosen shovel and charm loadout; when it
; ends, the gear worn before goes back on. The shovel cards and the loadout title
; can be read with the bag closed. The bag misbehaves while the inventory (G) is
; open, so that is closed first. The gear worn before is saved with the
; settings, so a stop or a crash in between still puts it back.

global GEAR_BAG_NAME := "Equipment Bag"
global GEAR_BAG_PATH := ["HUD", "Frame", "Equipment"]
; The game has five charm loadouts.
global GEAR_LOADOUT_CHOICES := 5
; Each Right arrow click shows the next loadout, so the one asked for is missing
; once the first comes round again; this caps the clicks if it never does.
global GEAR_MAX_LOADOUT_STEPS := 20
global GEAR_LOADOUT_ROUNDS := 2
global GEAR_LOADOUT_CLICK_ATTEMPTS := 3
; What the server answers (a shovel equipped, a loadout shown, the shovel in the
; hotbar) is waited for longer on a slow connection: a loadout click did not
; show within 2 s at 255 ms ping, and a shovel did not equip within 2 s on a
; high ping PC. The ping read can be lower than a spike, hence the margin.
global GEAR_PING_FACTOR := 8
global GEAR_TOGGLE_MS := 3000
global GEAR_STEP_MS := 2000
global GEAR_HOTBAR_MS := 3000
; How long the other shovel stays on when a shovel is put back in the hotbar.
global GEAR_SWAP_HOLD_MS := 1000
global GEAR_POLL_MS := 50
; The shovel list scrolls sideways. Which wheel moves it is found out with the
; first tick: the vertical wheel, or the horizontal one if that does nothing.
global GEAR_SCROLL_KEYS := [["WheelDown", "WheelUp"], ["WheelRight", "WheelLeft"]]
global GEAR_SCROLL_MOVED_MS := 500
global GEAR_SCROLL_SETTLE_MS := 1000
; 44 shovels are about 7,200 GUI pixels of list.
global GEAR_MAX_SCROLLS := 150
; A wheel tick can move the list further than the cards are wide, so a card is
; clicked once this much of its Equip button (144 GUI pixels wide) shows.
global GEAR_MIN_BUTTON_SHOWN := 40
global GEAR_SETTINGS_TEXT := "While this is active, wears this gear from the {} in the hotbar, then puts yours back. An empty shovel keeps yours."
global GEAR_FORGET_BUTTON_WIDTH := 70
; The chat icon is CoreGui/TopBarApp/TopBarApp/UnibarLeftFrame/UnibarMenu/2/
; Unibar/3/chat/IconHitArea_chat on one PC; the numbered frames may shift, so it
; is looked for by name within that many levels.
global GEAR_CHAT_ICON_NAME := "IconHitArea_chat"
global GEAR_CHAT_ICON_DEPTH := 8
global GEAR_CHAT_CLOSE_MS := 1500

; The weather or event (a name from WORLD_CONDITIONS) the gear is for, or "".
global g_GearWhile := ""
; The shovel and loadout to wear then; "" and 0 keep what is worn.
global g_GearShovel := ""
global g_GearLoadout := 0
; { shovel, loadout } worn before the swap, or "" when no swap is on.
global g_GearBefore := ""

; Between digs only, with the shovel in hand.
GearSwapIfDue() {
    if (g_GearWhile = "" && !g_GearBefore)
        return
    active := g_GearWhile != "" && IsWorldConditionActive(ReadWorldRules(), g_GearWhile)
    if (active && (g_GearShovel != "" || g_GearLoadout))
        PutOnEventGear()
    else if (!active && g_GearBefore)
        PutBackGear()
}

; Checked on every break of the event, so a swap that stopped halfway is
; finished on the next run.
PutOnEventGear() {
    global g_GearBefore

    bag := FindEquipmentBag()
    if (!g_GearBefore) {
        g_GearBefore := { shovel: ReadEquippedShovel(bag), loadout: ReadLoadoutNumber(bag) }
        SaveDigSettings()
        LogDigEvent("gear_on", "", [g_GearWhile, g_GearBefore.shovel, g_GearBefore.loadout])
    }
    WearGear(bag, { shovel: g_GearShovel, loadout: g_GearLoadout }, Format("Equipping the gear for {}...", g_GearWhile))
}

PutBackGear() {
    global g_GearBefore

    LogDigEvent("gear_off", "", [g_GearBefore.shovel, g_GearBefore.loadout])
    WearGear(FindEquipmentBag(), g_GearBefore, "Putting the gear back on...")
    g_GearBefore := ""
    SaveDigSettings()
}

; Shift Lock is switched off for the clicks and checked back on after, as for
; Auto Sell.
WearGear(bag, gear, status) {
    if (IsGearWorn(bag, gear))
        return
    ShowDigStatus(status)
    bagSlot := FindBagSlot()
    if (gear.shovel != "" && !FindShovelCard(bag, gear.shovel))
        throw Error(Format("There is no {} in the {}.", gear.shovel, GEAR_BAG_NAME))
    LogGearStep("gear_start")
    TurnShiftLockBackOn()
    Send("{LShift}")
    WaitUntilQpc(QpcMs() + DIG_TURN_SETTLE_MS)
    OpenBagForClicks(bag, bagSlot)
    LogGearStep("gear_open")
    if (gear.shovel != "")
        EquipShovelCard(bag, gear.shovel)
    if (gear.loadout)
        ChooseLoadout(bag, gear.loadout)
    DigRun.shovel := CloseBagWithShovel(bag, ReadEquippedShovel(bag))
    LogGearStep("gear_closed")
    EnsureShiftLock()
    LogGearStep("gear_done")
}

; Each step logs the camera's pitch first, to trace what tilts the camera.
; Roblox's chat window covers the left of the Equipment Bag. Open, it is a
; chatWindow under CoreGui/ExperienceChat/appLayout with its chatInputRow shown;
; closed, the chatWindow is gone (opened and closed three times, one PC). Its
; top bar icon toggles it, so the icon is clicked only while the chat is open.
CloseRobloxChat() {
    coreGui := FindChildByName(GetDataModel(), "CoreGui")
    if (!IsRobloxChatOpen(coreGui))
        return
    icon := FindDescendantByName(FindChildPath(coreGui, ["TopBarApp", "TopBarApp"]), GEAR_CHAT_ICON_NAME, GEAR_CHAT_ICON_DEPTH)
    rect := icon ? ReadGuiRect(icon) : 0
    if (!rect)
        return
    ClickGuiRect(rect)
    LogGearStep("gear_chat", [WaitUntilTrue(() => !IsRobloxChatOpen(coreGui), GEAR_CHAT_CLOSE_MS) ? 1 : 0])
}

IsRobloxChatOpen(coreGui) {
    layout := FindChildPath(coreGui, ["ExperienceChat", "appLayout"])
    window := layout ? FindChildByName(layout, "chatWindow") : 0
    return window != 0 && ReadGuiVisible(window) = 1 && ReadGuiVisible(FindChildByName(layout, "chatInputRow")) = 1
}

LogGearStep(event, values := []) {
    LogDigEvent(event, "", [Round(ReadCameraPitch(), 1), values*])
}

IsGearWorn(bag, gear) {
    if (gear.shovel != "" && gear.shovel != ReadEquippedShovel(bag))
        return false
    return !gear.loadout || gear.loadout = ReadLoadoutNumber(bag)
}

; What Gear swap will need and is missing, as lines for the player. The
; loadout cannot be checked without opening the bag.
GearStartProblems(hotbar) {
    problems := []
    if (g_GearWhile = "")
        return problems
    if (!FindHotbarItem(hotbar, GEAR_BAG_NAME))
        problems.Push(Format("Gear swap: no {} in the hotbar.", GEAR_BAG_NAME))
    if (g_GearShovel != "" && !FindShovelCard(FindEquipmentBag(), g_GearShovel))
        problems.Push(Format("Gear swap: no {} in the {}.", g_GearShovel, GEAR_BAG_NAME))
    return problems
}

FindEquipmentBag() {
    bag := FindChildPath(FindPlayerGui(), GEAR_BAG_PATH)
    if (!bag)
        throw Error(Format("Cannot find the {} window. Roblox may have updated.", GEAR_BAG_NAME))
    return bag
}

ShovelList(bag) {
    list := FindChildPath(bag, ["Shovels", "Shovels"])
    if (!list)
        throw Error(Format("Cannot find the shovels in the {}. Roblox may have updated.", GEAR_BAG_NAME))
    return list
}

; The shovel cards are named after their shovel.
FindShovelCard(bag, name) {
    return FindChildByName(ShovelList(bag), name)
}

ShovelCards(bag) {
    list := ShovelList(bag)
    cards := []
    for child in ReadChildren(list) {
        if (ReadClassName(child) = "Frame")
            cards.Push(child)
    }
    return cards
}

ShovelCardLabel(card) {
    return ReadGuiText(FindChildPath(card, ["Main", "EquipButton", "TextLabel"]))
}

ReadEquippedShovel(bag) {
    for card in ShovelCards(bag) {
        if (ShovelCardLabel(card) = "Equipped")
            return ReadInstanceName(card)
    }
    throw Error("Cannot tell which shovel is equipped.")
}

; The number in the "Loadout 5" title.
ReadLoadoutNumber(bag) {
    title := ReadGuiText(FindChildPath(bag, ["Charms", "Equipped", "LoadoutTop", "Title"]))
    if (!RegExMatch(title, "(\d+)", &match))
        throw Error("Cannot read the charm loadout.")
    return Integer(match[1])
}

OpenEquipmentBag(bag, bagSlot) {
    if (ReadGuiVisible(bag) = 1)
        return
    Send("{" HOTBAR_SLOT_KEYS[bagSlot.slot] "}")
    if (!WaitUntilTrue(() => ReadGuiVisible(bag) = 1, GEAR_TOGGLE_MS))
        throw Error(Format("The {} did not open.", GEAR_BAG_NAME))
}

; The tab ("Shovels" or "Charms") once it shows.
ShowBagTab(bag, name) {
    tab := FindChildByName(bag, name)
    if (ReadGuiVisible(tab) = 1)
        return tab
    rect := WaitForSteadyRect(FindChildPath(bag, ["Categories", name]))
    if (!rect)
        throw Error(Format("Cannot find the {} tab of the {}.", name, GEAR_BAG_NAME))
    ClickGuiRect(rect)
    if (!WaitUntilTrue(() => ReadGuiVisible(tab) = 1, GEAR_STEP_MS))
        throw Error(Format("The {} tab of the {} did not open.", name, GEAR_BAG_NAME))
    return tab
}

; The list shows about three cards at a time.
EquipShovelCard(bag, name) {
    list := FindChildByName(ShowBagTab(bag, "Shovels"), "Shovels")
    card := FindShovelCard(bag, name)
    if (ShovelCardLabel(card) = "Equipped")
        return
    ClickGuiRect(ScrollCardIntoView(list, card, name))
    waitMs := GearServerWaitMs(GEAR_STEP_MS)
    equipped := WaitUntilTrue(() => ShovelCardLabel(card) = "Equipped", waitMs)
    LogGearStep("gear_shovel", [name, equipped ? 1 : 0, waitMs])
    if (!equipped)
        throw Error(Format("The {} did not equip.", name))
}

; The part of the card's Equip button inside the list, or 0 when too little of it
; shows. The button keeps a stale position while its card is out of view, so
; its place across is worked out from the card, which is always up to date.
ShownEquipButton(list, card) {
    listRect := ReadGuiRect(list)
    cardRect := ReadGuiRect(card)
    button := ReadGuiRect(FindChildPath(card, ["Main", "EquipButton"]))
    if (!listRect || !cardRect || !button)
        throw Error(Format("Cannot read the shovel cards in the {}.", GEAR_BAG_NAME))
    buttonX := cardRect.x + (cardRect.w - button.w) / 2
    left := Max(buttonX, listRect.x)
    right := Min(buttonX + button.w, listRect.x + listRect.w)
    if (right - left < GEAR_MIN_BUTTON_SHOWN)
        return 0
    return { x: left, y: button.y, w: right - left, h: button.h }
}

; Turns the wheel over the list until enough of the card's Equip button shows,
; and returns that part of it.
ScrollCardIntoView(list, card, name) {
    HoverGuiRect(ReadGuiRect(list))
    keys := 1
    Loop GEAR_MAX_SCROLLS {
        shown := ShownEquipButton(list, card)
        if (shown)
            return shown
        if (ScrollTowardCard(list, card, GEAR_SCROLL_KEYS[keys]))
            continue
        if (keys = GEAR_SCROLL_KEYS.Length)
            throw Error(Format("The shovel list in the {} does not scroll.", GEAR_BAG_NAME))
        keys += 1
    }
    throw Error(Format("Cannot bring the {} into view in the {}.", name, GEAR_BAG_NAME))
}

; One tick toward the card, then a wait for the list to stop gliding, so the
; next tick is chosen from where it came to rest. True when the list moved.
ScrollTowardCard(list, card, keys) {
    listRect := ReadGuiRect(list)
    before := ReadGuiRect(card)
    towardEnd := before.x + before.w / 2 > listRect.x + listRect.w / 2
    Send("{" (towardEnd ? keys[1] : keys[2]) "}")
    if (!WaitUntilTrue(() => Abs(ReadGuiRect(card).x - before.x) > 1, GEAR_SCROLL_MOVED_MS))
        return false
    LogGearStep("gear_scroll", [Round(before.x), Round(WaitForCardAtRest(card))])
    return true
}

; The card's x once two reads in a row agree.
WaitForCardAtRest(card) {
    deadline := QpcMs() + GEAR_SCROLL_SETTLE_MS
    previous := ReadGuiRect(card).x
    while (QpcMs() < deadline) {
        WaitUntilQpc(QpcMs() + GEAR_POLL_MS)
        now := ReadGuiRect(card).x
        if (Abs(now - previous) < 0.5)
            return now
        previous := now
    }
    return previous
}

; A loadout that is not there shows up as the first one coming round twice: a
; click answered late can step past the one asked for once.
ChooseLoadout(bag, number) {
    top := FindChildPath(ShowBagTab(bag, "Charms"), ["Equipped", "LoadoutTop"])
    first := ReadLoadoutNumber(bag)
    stepMs := GearServerWaitMs(GEAR_STEP_MS)
    rounds := 0
    Loop GEAR_MAX_LOADOUT_STEPS {
        shown := ReadLoadoutNumber(bag)
        if (shown = number) {
            LogGearStep("gear_loadout", [number, stepMs])
            return
        }
        if (A_Index > 1 && shown = first)
            rounds += 1
        if (rounds >= GEAR_LOADOUT_ROUNDS)
            break
        ShowNextLoadout(bag, top, shown, stepMs)
    }
    throw Error(Format("There is no charm Loadout {}.", number))
}

; Clicks the Right arrow until another loadout shows. A click lost while the tab
; settles is sent again.
ShowNextLoadout(bag, top, shown, stepMs) {
    Loop GEAR_LOADOUT_CLICK_ATTEMPTS {
        ClickGuiRect(ReadGuiRect(FindChildByName(top, "Right")))
        if (WaitUntilTrue(() => ReadLoadoutNumber(bag) != shown, stepMs))
            return
    }
    throw Error("The charm loadout did not change.")
}

GearServerWaitMs(baseMs) {
    ping := ReadPingMs(FindPingReader())
    return baseMs + ((ping = "") ? 0 : Round(ping * GEAR_PING_FACTOR))
}

; Taking another item out of the hotbar closes the bag. A shovel that was not in
; the hotbar goes to slot 1 once equipped.
CloseBagWithShovel(bag, shovelName) {
    if (!WaitUntilTrue(() => FindHotbarItem(ReadHotbar(), shovelName) != "", GearServerWaitMs(GEAR_HOTBAR_MS)))
        throw Error(Format("The {} did not show up in the hotbar.", shovelName))
    slot := FindHotbarItem(ReadHotbar(), shovelName)
    if (ReadGuiVisible(bag) = 1)
        Send("{" HOTBAR_SLOT_KEYS[slot.slot] "}")
    if (!WaitUntilTrue(() => ReadGuiVisible(bag) != 1, GEAR_TOGGLE_MS))
        throw Error(Format("The {} did not close.", GEAR_BAG_NAME))
    if (!EquipHotbarItem(slot))
        throw Error(Format("Could not take the {} out of the hotbar.", slot.name))
    return slot.name
}

; A shovel kept in the inventory past the hotbar's ten slots is put back in
; slot 1 by equipping the shovel next to it in the Equipment Bag for a moment,
; then it again. Returns its name in the hotbar.
PutShovelInHotbar() {
    bag := FindEquipmentBag()
    bagSlot := FindBagSlot()
    shovelName := ReadEquippedShovel(bag)
    ShowDigStatus(Format("Putting the {} back in the hotbar...", shovelName))
    if (IsShiftLockOn()) {
        Send("{LShift}")
        WaitUntilQpc(QpcMs() + DIG_TURN_SETTLE_MS)
    }
    OpenBagForClicks(bag, bagSlot)
    ReequipShovelCard(bag, shovelName)
    return CloseBagWithShovel(bag, shovelName)
}

ReequipShovelCard(bag, name) {
    EquipShovelCard(bag, NeighbourShovel(bag, name))
    SleepUnlessStopped(GEAR_SWAP_HOLD_MS)
    EquipShovelCard(bag, name)
}

; The shovel after name in the bag, or the one before when name is the last.
NeighbourShovel(bag, name) {
    names := []
    for card in ShovelCards(bag)
        names.Push(ReadInstanceName(card))
    if (names.Length < 2)
        throw Error(Format("Your shovel is not in the hotbar, and the {} has no other shovel to swap to.", GEAR_BAG_NAME))
    for shovel in names {
        if (shovel != name)
            continue
        if (A_Index < names.Length)
            return names[A_Index + 1]
        return names[A_Index - 1]
    }
    throw Error("Cannot tell which shovel is equipped.")
}

FindBagSlot() {
    bagSlot := FindHotbarItem(ReadHotbar(), GEAR_BAG_NAME)
    if (!bagSlot)
        throw Error(Format("Put the {} in the hotbar.", GEAR_BAG_NAME))
    return bagSlot
}

; The bag misbehaves under the inventory (G), and Roblox's chat covers its left.
OpenBagForClicks(bag, bagSlot) {
    parts := ResolveInventoryParts()
    if (parts && !SetInventoryOpen(parts, false))
        throw Error("The inventory did not close on G.")
    CloseRobloxChat()
    OpenEquipmentBag(bag, bagSlot)
}

WaitUntilTrue(isDone, timeoutMs) {
    deadline := QpcMs() + timeoutMs
    while (QpcMs() < deadline) {
        if (isDone())
            return true
        WaitUntilQpc(QpcMs() + GEAR_POLL_MS)
    }
    return false
}

AddGearSettings(dialog) {
    group := AddSettingsGroup(dialog, NextGroupPosition(), "Gear swap")
    labels := ["Off"]
    chosen := 1
    for condition in WORLD_CONDITIONS {
        labels.Push(condition.label)
        if (condition.name = g_GearWhile)
            chosen := A_Index + 1
    }
    dialog.AddText(FirstGroupRow() " w" DIG_SETTINGS_LABEL_WIDTH, "While:")
    gearWhile := dialog.AddDropDownList("x+6 yp-3 w" DIG_GROUP_FIELD_WIDTH " Choose" chosen, labels)
    gearWhile.OnEvent("Change", (control, *) => OnGearWhileChanged(control))
    dialog.AddText(GroupRow(10) " w" DIG_SETTINGS_LABEL_WIDTH, "Shovel:")
    shovel := dialog.AddComboBox("x+6 yp-3 w" DIG_GROUP_FIELD_WIDTH " R" DIG_SETTINGS_LIST_ROWS, ShovelNamesToOffer(g_GearShovel))
    shovel.Text := g_GearShovel
    shovel.OnEvent("Change", (control, *) => OnGearShovelChanged(control))
    dialog.AddText(GroupRow(10) " w" DIG_SETTINGS_LABEL_WIDTH, "Charm loadout:")
    loadout := dialog.AddDropDownList("x+6 yp-3 w" DIG_GROUP_FIELD_WIDTH " Choose" (g_GearLoadout + 1), LoadoutChoices())
    loadout.OnEvent("Change", (control, *) => OnGearLoadoutChanged(control))
    AddGearBeforeRow(dialog)
    FitSettingsGroup(group, dialog.AddText(GroupRow(6) " w" DIG_GROUP_INNER_WIDTH " " ThemeColor("note"), Format(GEAR_SETTINGS_TEXT, GEAR_BAG_NAME)))
}

; The gear to put back when the swap ends, and a button to forget it, so gear
; saved by an earlier swap is not put back over what is worn now.
AddGearBeforeRow(dialog) {
    dialog.AddText(GroupRow(12) " w" DIG_SETTINGS_LABEL_WIDTH, "Puts back:")
    saved := dialog.AddText("x+6 yp w" (DIG_GROUP_FIELD_WIDTH - GEAR_FORGET_BUTTON_WIDTH - 6), DescribeGearBefore())
    forget := dialog.AddButton("x+6 yp-4 w" GEAR_FORGET_BUTTON_WIDTH, "Forget")
    forget.Enabled := g_GearBefore != ""
    forget.OnEvent("Click", (*) => ForgetGearBefore(saved, forget))
}

DescribeGearBefore() {
    if (!g_GearBefore)
        return "Nothing"
    return Format("{}, Loadout {}", g_GearBefore.shovel, g_GearBefore.loadout)
}

ForgetGearBefore(saved, forget) {
    global g_GearBefore

    g_GearBefore := ""
    SaveDigSettings()
    saved.Text := DescribeGearBefore()
    forget.Enabled := false
}

LoadoutChoices() {
    labels := ["Keep"]
    Loop GEAR_LOADOUT_CHOICES
        labels.Push(Format("Loadout {}", A_Index))
    return labels
}

; Read between digs, so these can change while digging.
OnGearWhileChanged(control) {
    global g_GearWhile

    g_GearWhile := (control.Value > 1) ? WORLD_CONDITIONS[control.Value - 1].name : ""
    SaveDigSettings()
}

OnGearShovelChanged(control) {
    global g_GearShovel

    g_GearShovel := Trim(control.Text)
    SaveDigSettings()
}

OnGearLoadoutChanged(control) {
    global g_GearLoadout

    g_GearLoadout := control.Value - 1
    SaveDigSettings()
}

; The shovels owned, and the chosen one even when it cannot be read now.
ShovelNamesToOffer(chosen) {
    offered := OwnedShovelNames()
    if (chosen != "" && !HasName(offered, chosen))
        offered.InsertAt(1, chosen)
    return offered
}

; The shovels in the Equipment Bag when Roblox can be read.
OwnedShovelNames() {
    names := []
    if (!IsRobloxInDig())
        return names
    try {
        AttachForDig()
        cards := ShovelCards(FindEquipmentBag())
    } catch {
        return names
    }
    for card in cards
        names.Push(ReadInstanceName(card))
    return names
}

LoadGearSettings(saved) {
    global g_GearWhile, g_GearShovel, g_GearLoadout, g_GearBefore

    if (saved.HasOwnProp("gearWhile") && IsKnownCondition(saved.gearWhile))
        g_GearWhile := saved.gearWhile
    if (saved.HasOwnProp("gearShovel"))
        g_GearShovel := Trim(String(saved.gearShovel))
    if (saved.HasOwnProp("gearLoadout") && IsInteger(saved.gearLoadout) && saved.gearLoadout >= 0 && saved.gearLoadout <= GEAR_LOADOUT_CHOICES)
        g_GearLoadout := Integer(saved.gearLoadout)
    if (saved.HasOwnProp("gearBefore"))
        g_GearBefore := ReadSavedGear(saved.gearBefore)
}

; The gear a saved setting holds, or "".
ReadSavedGear(saved) {
    if (!IsObject(saved) || !saved.HasOwnProp("shovel") || !saved.HasOwnProp("loadout"))
        return ""
    if (saved.shovel = "" || !IsInteger(saved.loadout) || saved.loadout < 1)
        return ""
    return { shovel: String(saved.shovel), loadout: Integer(saved.loadout) }
}
