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

; Auto favorite: after each dig the game shows "You dug up a 9yr. old Shiny
; Scarce Tractor Steering Wheel!": the size, Ancient, mutation and Shiny, then
; the rarity, then the item. When the rarity or those words are wanted, the
; item's name is typed in the inventory's search box (G) and its slots, labelled
; with the same words but the rarity ("Shiny Tractor Steering Wheel"), are
; favorited with a right click. An item has one mutation at most, plus Shiny and
; Ancient.
; Every modification on the DIG wiki's Modifications page
; (dig.miraheze.org/wiki/Modifications, read 2026-12-09), Limited and Exclusive
; ones included.
global FAVORITE_MUTATIONS := ["Awkward", "Blazing", "Blizzard", "Blue", "Blurple", "Bronze", "Celestial", "Chromatic"
    , "Clawed", "Crystallized", "Dark", "Disco", "Electric", "Fossilized", "Frigid", "Frozen", "Funky", "Galactic"
    , "Glossy", "Golden", "Greedy", "Green", "Heavenly", "Honey", "Iced", "Iridescent", "Marbled", "Moonlit", "Mossy"
    , "Neon", "Noir", "Nullified", "Petrified", "Piggy", "Pizza", "Plasma", "Plum", "Radioactive", "Red", "Rusty"
    , "Sandy", "Serene", "Silver", "Smoky", "Soaked", "Supernova", "Tasty", "Transparent", "Venomous"
    , "Verglas", "Voidbound", "Warped", "Windforce", "Wormhole"]
global ITEM_SIZES := ["Gargantuan", "Titanic", "Gigantic", "Big", "Small", "Tiny", "Microscopic"]
global ITEM_SHINY := "Shiny"
global ITEM_ANCIENT := "Ancient"
; Every rarity a dig can give: the DIG wiki's Items page (read 2026-12-09),
; without those only bosses, quests or the shop give, and Primordial, which has a
; dig cutscene.
global ITEM_RARITIES := ["Junk", "Common", "Unusual", "Scarce", "Legendary", "Mythical", "Divine", "Prismatic", "Secret", "Primordial"]
global DUG_MESSAGE_PATTERN := "^You dug up an? .+? old (.+)!$"
; The message shows a moment after the minigame closes; a sale waits this long
; for one not seen yet.
global FAVORITE_MESSAGE_WAIT_MS := 2000
global FAVORITE_MESSAGE_POLL_MS := 250
global FAVORITE_RARITY_COLUMNS := 5
global FAVORITE_CONFIRM_MS := 3000
global FAVORITE_LIST_SETTLE_MS := 2000
global FAVORITE_LIST_POLL_MS := 20
; Lets the list filter before it is read.
global FAVORITE_SEARCH_SETTLE_MS := 500
; Letters typed at once into the search box were lost, so they go one at a time.
global FAVORITE_FOCUS_MS := 150
global FAVORITE_LETTER_GAP_MS := 60
global FAVORITE_MAX_SCROLLS := 40
global FAVORITE_RARITIES_TEXT := "After each dig, favorite items of these rarities:"
global FAVORITE_TRAITS_TEXT := "And items that are:"
global FAVORITE_MUTATIONS_TEXT := "And have one of these mutations (none picked: any). Ctrl+click picks several."
global FAVORITE_FIND_TEXT := "Find:"
global FAVORITE_CLEAR_RARITIES_TEXT := "Untick all"
global FAVORITE_CLEAR_BUTTON_WIDTH := 80
global FAVORITE_PICKED_TEXT := "Picked: "
global FAVORITE_NONE_PICKED_TEXT := "none"
; Every mutation shows at once: 8 rows of 7.
global FAVORITE_MUTATION_ROWS := 8
global FAVORITE_MUTATION_COLUMNS := 7
global FAVORITE_LIST_STYLE := "+0x200"
global LB_SETCOLUMNWIDTH := 0x195

global g_FavoriteRarities := []
global g_FavoriteMutations := []
global g_FavoriteShiny := false
global g_FavoriteAncient := false

; seen: the dig messages on screen at the last look, "" until the first look.
; dug: messages not acted on yet. unread: digs whose message has not shown yet.
NewFavoriteWatch() {
    return { seen: "", dug: [], unread: 0, nextLookAt: 0 }
}

IsNameRuleOn() {
    return g_FavoriteMutations.Length || g_FavoriteShiny || g_FavoriteAncient
}

IsAutoFavoriteOn() {
    return g_FavoriteRarities.Length || IsNameRuleOn()
}

NoteDigForFavorite(watch, result) {
    if (result = "completed")
        watch.unread += 1
}

; Also during digs, since a message may come and go while the minigame is open;
; at most every FAVORITE_MESSAGE_POLL_MS so the dig's reads keep their pace. The
; first look only takes note of the messages already there.
CollectDugMessages(watch) {
    if (!IsAutoFavoriteOn() || A_TickCount < watch.nextLookAt)
        return
    watch.nextLookAt := A_TickCount + FAVORITE_MESSAGE_POLL_MS
    messages := ReadDugMessages()
    if (watch.seen != "") {
        for key, text in messages {
            if (watch.seen.Has(key))
                continue
            watch.dug.Push(text)
            watch.unread := Max(watch.unread - 1, 0)
        }
    }
    watch.seen := messages
}

; Between digs.
FavoriteDugItems(watch) {
    watch.nextLookAt := 0
    CollectDugMessages(watch)
    while (watch.dug.Length) {
        item := ParseDugMessage(watch.dug.RemoveAt(1))
        LogDigEvent("dug", "", [item.rarity, item.label])
        if (IsWantedItem(item))
            FavoriteItem(item)
    }
}

; A dig's message can show after the break that sells, so the sale waits for it.
FavoriteBeforeSale(watch) {
    if (!IsAutoFavoriteOn() || watch.seen = "")
        return
    deadline := QpcMs() + FAVORITE_MESSAGE_WAIT_MS
    while (watch.unread && QpcMs() < deadline) {
        FavoriteDugItems(watch)
        WaitUntilQpc(QpcMs() + FAVORITE_LIST_POLL_MS)
    }
    watch.unread := 0
}

; Each message on screen, keyed by its frame and text: { key: text }.
ReadDugMessages() {
    messages := Map()
    frame := FindChildPath(FindPlayerGui(), ["Notifications", "NotificationFrame"])
    if (!frame)
        return messages
    for child in ReadChildren(frame) {
        title := FindChildPath(child, ["Title"])
        text := title ? ReadGuiText(title) : ""
        if (RegExMatch(text, DUG_MESSAGE_PATTERN))
            messages[child "|" text] := text
    }
    return messages
}

; { rarity, traits, name, label } from a dig message. The traits come first and
; the rarity right before the item's name; label is the inventory's name for it.
ParseDugMessage(text) {
    RegExMatch(text, DUG_MESSAGE_PATTERN, &match)
    words := StrSplit(match[1], " ")
    traits := []
    while (traits.Length < words.Length - 1 && IsItemNameWord(words[traits.Length + 1]))
        traits.Push(words[traits.Length + 1])
    first := traits.Length + 1
    rarity := HasName(ITEM_RARITIES, words[first]) ? words[first] : ""
    name := WordsFrom(words, rarity = "" ? first : first + 1)
    label := traits.Length ? WordsFrom(traits, 1) " " name : name
    return { rarity: rarity, traits: traits, name: name, label: label }
}

WordsFrom(words, first) {
    text := words[first]
    Loop words.Length - first
        text .= " " words[first + A_Index]
    return text
}

IsWantedItem(item) {
    return HasName(g_FavoriteRarities, item.rarity) || IsWantedByName(item.traits)
}

; Every unfavorited slot labelled like the item, whatever the order of its words.
FavoriteItem(item) {
    parts := ResolveInventoryParts()
    if (!parts)
        throw Error("Cannot find the inventory to favorite the " item.label ". Roblox may have updated.")
    search := FindChildPath(parts.inventory, ["Search"])
    if (!search)
        throw Error("Cannot find the inventory's search box. Roblox may have updated.")
    ShowDigStatus(Format("Favoriting {}...", item.label))
    OpenInventoryForFavorites(parts)
    TypeInSearch(parts, search, item.name)
    WaitUntilQpc(QpcMs() + FAVORITE_SEARCH_SETTLE_MS)
    wanted := []
    for slot in ReadNamedSlots(parts) {
        if (!IsSlotFavorited(slot.button) && SortedWords(slot.name) = SortedWords(item.label))
            wanted.Push(slot)
    }
    LogDigEvent("favorite_check", "", [item.label, wanted.Length])
    for slot in wanted
        FavoriteSlot(parts, slot)
    ClearSearch(parts, search, item.name)
    CloseInventoryAfterFavorites(parts)
}

SortedWords(label) {
    return Sort(StrReplace(label, " ", "`n"))
}
TypeInSearch(parts, search, text) {
    rect := WaitForSteadyRect(search)
    if (!rect)
        throw Error("Cannot find the inventory's search box on screen.")
    ClickGuiRect(rect)
    WaitUntilQpc(QpcMs() + FAVORITE_FOCUS_MS)
    for letter in StrSplit(text) {
        SendText(letter)
        WaitUntilQpc(QpcMs() + FAVORITE_LETTER_GAP_MS)
    }
    if (!WaitUntilTrue(() => ShowsOnlyNamesWith(parts, text), FAVORITE_CONFIRM_MS))
        throw Error(Format("Could not search for {} in the inventory.", text))
}

; Enter leaves the box, so G toggles the inventory again.
ClearSearch(parts, search, text) {
    ClickGuiRect(WaitForSteadyRect(search))
    Send("{End}{Backspace " StrLen(text) "}{Enter}")
    if (!WaitUntilTrue(() => !ShowsOnlyNamesWith(parts, text), FAVORITE_CONFIRM_MS))
        throw Error("Could not clear the inventory's search box.")
}

; The search box's text cannot be read like a label's, so a search is seen
; working by the list: every item shown has the word in its name. The
; inventory always holds tools without it, so a cleared search shows others.
ShowsOnlyNamesWith(parts, word) {
    for slot in InventorySlots(parts) {
        if (slot.name != "" && !InStr(slot.name, word))
            return false
    }
    return true
}

; Shift Lock holds the cursor in the middle, so it is off while the inventory is
; used, as for Auto Sell. Right after a dig the first G is often lost, as Auto
; Sell's log shows, so it is pressed again.
OpenInventoryForFavorites(parts) {
    TurnShiftLockBackOn()
    Send("{LShift}")
    WaitUntilQpc(QpcMs() + DIG_TURN_SETTLE_MS)
    Loop DIG_SELL_ATTEMPTS {
        opened := SetInventoryOpen(parts, true)
        LogDigEvent("favorite_open", "", [A_Index, opened ? 1 : 0])
        if (opened)
            return
    }
    throw Error("The inventory did not open on G.")
}

CloseInventoryAfterFavorites(parts) {
    if (!SetInventoryOpen(parts, false))
        throw Error("The inventory did not close on G.")
    EnsureShiftLock()
}

; [{ button, name }] for every item slot shown. The game fills the list only
; while the inventory is open, over about a second and a half after it opens,
; and slots blink out while it does (measured 2026-12-09), so every slot shown
; with a name in that time is kept. Slots left over from sold items stay in the
; list, hidden.
ReadNamedSlots(parts) {
    seen := Map()
    deadline := QpcMs() + FAVORITE_LIST_SETTLE_MS
    while (QpcMs() < deadline) {
        for slot in InventorySlots(parts) {
            if (slot.name != "")
                seen[slot.button] := slot
        }
        WaitUntilQpc(QpcMs() + FAVORITE_LIST_POLL_MS)
    }
    if (!seen.Count && ReadInventoryCount(parts).count > 0)
        throw Error("Cannot read the item names in the inventory. Roblox may have updated.")
    slots := []
    for , slot in seen
        slots.Push(slot)
    return slots
}

InventorySlots(parts) {
    scroll := FindChildPath(parts.inventory, ["Container", "Scroll"])
    if (!scroll)
        throw Error("Cannot find the items in the inventory. Roblox may have updated.")
    slots := []
    for child in ReadChildren(scroll) {
        label := FindChildPath(child, ["Main", "ItemName"])
        if (label && ReadGuiVisible(child) = 1)
            slots.Push({ button: child, name: ReadGuiText(label) })
    }
    return slots
}

IsItemNameWord(word) {
    return HasName(FAVORITE_MUTATIONS, word) || HasName(ITEM_SIZES, word) || word = ITEM_SHINY || word = ITEM_ANCIENT
}

; Each ticked condition must hold: Shiny, Ancient, and one of the picked
; mutations when any is picked.
IsWantedByName(words) {
    if (!IsNameRuleOn())
        return false
    if (g_FavoriteShiny && !HasName(words, ITEM_SHINY))
        return false
    if (g_FavoriteAncient && !HasName(words, ITEM_ANCIENT))
        return false
    if (!g_FavoriteMutations.Length)
        return true
    for word in words {
        if (HasName(g_FavoriteMutations, word))
            return true
    }
    return false
}

IsSlotFavorited(button) {
    mark := FindChildPath(button, ["Main", "Favourited"])
    return mark && ReadGuiVisible(mark) = 1
}

FavoriteSlot(parts, slot) {
    ShowDigStatus(Format("Favoriting {}...", slot.name))
    list := FindChildPath(parts.inventory, ["Container", "Scroll"])
    rect := ScrollSlotIntoView(list, slot.button)
    HoverGuiRect(rect)
    Send("{RButton down}")
    WaitUntilQpc(QpcMs() + DIG_SELL_PRESS_MS)
    Send("{RButton up}")
    favorited := WaitUntilTrue(() => IsSlotFavorited(slot.button), GearServerWaitMs(FAVORITE_CONFIRM_MS))
    LogDigEvent("favorite", "", [slot.name, favorited ? 1 : 0])
    if (!favorited)
        throw Error(Format("Could not favorite the {}.", slot.name))
}

; Turns the wheel over the list until the whole slot shows, and returns its rect.
ScrollSlotIntoView(list, button) {
    HoverGuiRect(ReadGuiRect(list))
    Loop FAVORITE_MAX_SCROLLS {
        listRect := ReadGuiRect(list)
        rect := WaitForSteadyRect(button)
        if (!listRect || !rect)
            throw Error("Cannot read the inventory on screen.")
        if (rect.y < listRect.y)
            Send("{WheelUp}")
        else if (rect.y + rect.h > listRect.y + listRect.h)
            Send("{WheelDown}")
        else
            return rect
    }
    throw Error("Cannot bring the item into view in the inventory.")
}

AddFavoriteSettings(dialog) {
    box := AddSettingsGroup(dialog, NextGroupPosition(), "Auto favorite")
    dialog.AddText(FirstGroupRow() " w" (DIG_GROUP_INNER_WIDTH - FAVORITE_CLEAR_BUTTON_WIDTH - DIG_COLUMN_GAP), FAVORITE_RARITIES_TEXT)
    clear := dialog.AddButton("x+" DIG_COLUMN_GAP " yp-6 w" FAVORITE_CLEAR_BUTTON_WIDTH, FAVORITE_CLEAR_RARITIES_TEXT)
    clear.OnEvent("Click", (*) => ClearFavoriteRarities(boxes))
    boxes := AddNameBoxes(dialog, ITEM_RARITIES, { chosen: g_FavoriteRarities, onChange: SetFavoriteRarities, columns: FAVORITE_RARITY_COLUMNS })
    dialog.AddText(GroupRow(12) " w" DIG_SETTINGS_LABEL_WIDTH, FAVORITE_TRAITS_TEXT)
    shiny := dialog.AddCheckbox("x+6 yp w" DIG_RARITY_BOX_WIDTH (g_FavoriteShiny ? " Checked" : ""), ITEM_SHINY)
    shiny.OnEvent("Click", (control, *) => OnFavoriteShinyClicked(control))
    ancient := dialog.AddCheckbox("x+" DIG_COLUMN_GAP " yp w" DIG_RARITY_BOX_WIDTH (g_FavoriteAncient ? " Checked" : ""), ITEM_ANCIENT)
    ancient.OnEvent("Click", (control, *) => OnFavoriteAncientClicked(control))
    dialog.AddText(GroupRow(10) " w" DIG_GROUP_INNER_WIDTH, FAVORITE_MUTATIONS_TEXT)
    FitSettingsGroup(box, AddMutationPicker(dialog))
}

; A box above the list narrows it to the mutations containing what is typed;
; the line under it names every picked one, hidden or not. Returns that line.
AddMutationPicker(dialog) {
    dialog.AddText(GroupRow(8) " w" DIG_SETTINGS_LABEL_WIDTH, FAVORITE_FIND_TEXT)
    find := dialog.AddEdit("x+6 yp-3 h23 w" DIG_RARITY_BOX_WIDTH)
    list := dialog.AddListBox(GroupRow(6) " Multi " FAVORITE_LIST_STYLE " r" FAVORITE_MUTATION_ROWS " w" DIG_GROUP_INNER_WIDTH)
    ControlGetPos(, , &listWidth, , list)
    SendMessage(LB_SETCOLUMNWIDTH, (listWidth - 4) // FAVORITE_MUTATION_COLUMNS, 0, list)
    picker := { list: list, shown: [], picked: dialog.AddText(GroupRow(6) " w" DIG_GROUP_INNER_WIDTH " " ThemeColor("note")) }
    find.OnEvent("Change", (control, *) => ShowMutations(picker, Trim(control.Text)))
    list.OnEvent("Change", (*) => OnFavoriteMutationsChanged(picker))
    ShowMutations(picker, "")
    return picker.picked
}

ShowMutations(picker, filter) {
    picker.shown := []
    for mutation in FAVORITE_MUTATIONS {
        if (filter = "" || InStr(mutation, filter))
            picker.shown.Push(mutation)
    }
    picker.list.Delete()
    picker.list.Add(picker.shown)
    for mutation in picker.shown {
        if (HasName(g_FavoriteMutations, mutation))
            picker.list.Choose(A_Index)
    }
    ShowPickedMutations(picker)
}

ShowPickedMutations(picker) {
    picked := JoinWords(g_FavoriteMutations)
    picker.picked.Text := FAVORITE_PICKED_TEXT (picked = "" ? FAVORITE_NONE_PICKED_TEXT : picked)
}

; A Multi list box's Value is the ticked rows' numbers, or "" when none is.
; Picked mutations the filter hides stay picked.
OnFavoriteMutationsChanged(picker) {
    global g_FavoriteMutations

    chosen := []
    for mutation in g_FavoriteMutations {
        if (!HasName(picker.shown, mutation))
            chosen.Push(mutation)
    }
    rows := picker.list.Value
    for row in (rows is Array) ? rows : []
        chosen.Push(picker.shown[row])
    g_FavoriteMutations := chosen
    ShowPickedMutations(picker)
    SaveDigSettings()
}

OnFavoriteShinyClicked(control) {
    global g_FavoriteShiny

    g_FavoriteShiny := control.Value = 1
    SaveDigSettings()
}

OnFavoriteAncientClicked(control) {
    global g_FavoriteAncient

    g_FavoriteAncient := control.Value = 1
    SaveDigSettings()
}

ClearFavoriteRarities(boxes) {
    for box in boxes
        box.Value := 0
    SetFavoriteRarities([])
}

SetFavoriteRarities(rarities) {
    global g_FavoriteRarities

    g_FavoriteRarities := rarities
    SaveDigSettings()
}

LoadFavoriteSettings(saved) {
    global g_FavoriteRarities, g_FavoriteMutations, g_FavoriteShiny, g_FavoriteAncient

    g_FavoriteRarities := ReadSavedRarities(saved, "favoriteRarities")
    g_FavoriteShiny := saved.HasOwnProp("favoriteShiny") && saved.favoriteShiny = 1
    g_FavoriteAncient := saved.HasOwnProp("favoriteAncient") && saved.favoriteAncient = 1
    g_FavoriteMutations := []
    if (!saved.HasOwnProp("favoriteMutations") || !(saved.favoriteMutations is Array))
        return
    for mutation in FAVORITE_MUTATIONS {
        if (HasName(saved.favoriteMutations, mutation))
            g_FavoriteMutations.Push(mutation)
    }
}
