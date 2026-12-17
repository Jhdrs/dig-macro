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

; Auto Sell without the Sell Anywhere gamepass: the run walks to the nearest
; Merchant, talks to it with E, picks the choice that sells everything and walks
; back to where it stood, facing the way it did. A Merchant is an NPC under
; Workspace/World/NPCs whose header reads "Merchant"; its prompt opens within 10
; studs. The choices are a BillboardGui "Choices" in PlayerGui, attached to the
; character, that exists only while the dialogue is open, and the dialogue closes
; by itself after the sale (seen on one PC, 2026-11-30, with Ethan Bands).

global MERCHANT_NPCS_PATH := ["World", "NPCs"]
global MERCHANT_HEADER_TEXT := "Merchant"
global MERCHANT_MAX_STUDS := 100
global MERCHANT_SELL_CHOICE := "I'd like to sell all my items."
global MERCHANT_TEMPLATE_TEXT := "Choice"
; E, by scan code so any keyboard layout sends it.
global KEY_INTERACT := "sc012"
global MERCHANT_OPEN_MS := 3000
global MERCHANT_OPEN_ATTEMPTS := 2
; A first guess, not measured: merchant_open in the log records how long the
; choices took to show.
global MERCHANT_CHOICES_MS := 20000
global MERCHANT_POLL_MS := 50
; Neither the choice buttons' text nor where the Choices billboard is drawn is in
; the offsets feed, so both are found in the billboard each time it opens. A
; TextButton keeps its text near a TextLabel's (0x18 bytes after on Roblox
; version 541, 0x68 before on the version of 2026-12-14), found by the hidden
; Template button, which reads "Choice", within this many bytes either way. The
; billboard keeps the world point its top left corner is drawn at (0x5D8 bytes
; in, 3.8 studs over the character's root part, on that version), found as the
; only point that near the character.
global BUTTON_TEXT_SEARCH_BYTES := 0x80
global MERCHANT_ANCHOR_SEARCH := [0x400, 0x800]
global MERCHANT_ANCHOR_MAX_STUDS := 8

global SELL_ANYWHERE := "anywhere"
global SELL_AT_MERCHANT := "merchant"
global SELL_METHOD_CHOICES := [
    { label: "Sell Anywhere gamepass", method: SELL_ANYWHERE },
    { label: "Nearest Merchant ({} studs)", method: SELL_AT_MERCHANT }
]
global g_SellMethod := SELL_ANYWHERE

; Walks to the nearest Merchant, sells everything and walks back. Returns how
; many items were sold; throws MerchantMissing when none is near enough, and
; Error when a step fails.
SellAtMerchant(parts, logStep) {
    root := ReadRootFrame()
    merchant := NearestMerchant(root.position)
    if (!merchant)
        throw MerchantMissing(Format("There is no Merchant within {} studs.", MERCHANT_MAX_STUDS))
    homeSpot := DigSpotAt(root.position, YawFromRotation(root.rotation))
    logStep("merchant", [merchant.name, Round(merchant.studs, 1)])
    ShowDigStatus(Format("Walking to {} to sell...", merchant.name))
    walk := WalkToDigSpot([merchant.position[1], merchant.position[3]], NewWalkHops(ChooseGlideStuds()))
    if (!walk.ok)
        throw Error(Format("Could not reach {} ({}).", merchant.name, walk.reason))
    sold := SellThroughDialogue(parts, logStep)
    ShowDigStatus("Walking back...")
    walk := WalkToDigSpot(homeSpot, NewWalkHops(0))
    if (!walk.ok)
        throw Error(Format("Could not walk back after selling ({}).", walk.reason))
    return sold
}

class MerchantMissing extends Error {
}

; { name, position, studs } of the nearest Merchant within MERCHANT_MAX_STUDS,
; or "".
NearestMerchant(position) {
    npcs := FindChildPath(GetWorkspaceRoot(), MERCHANT_NPCS_PATH)
    if (!npcs)
        throw Error("Cannot find the NPCs. Roblox may have updated.")
    nearest := ""
    for npc in ReadChildren(npcs) {
        root := FindChildByName(npc, "HumanoidRootPart")
        frame := root ? ReadPartFrame(root) : ""
        if (!frame)
            continue
        studs := StudsBetween(frame.position, position)
        if (studs <= MERCHANT_MAX_STUDS && (!nearest || studs < nearest.studs) && IsMerchant(root))
            nearest := { name: ReadInstanceName(npc), position: frame.position, studs: studs }
    }
    return nearest
}

; The header over a Merchant holds a label reading "Merchant", one or two levels
; under its NPC_Header.
IsMerchant(npcRoot) {
    header := FindChildByName(npcRoot, "NPC_Header")
    if (!header)
        return false
    for child in ReadChildren(header) {
        if (ReadGuiText(child) = MERCHANT_HEADER_TEXT)
            return true
        for inner in ReadChildren(child) {
            if (ReadGuiText(inner) = MERCHANT_HEADER_TEXT)
                return true
        }
    }
    return false
}

; Shift Lock holds the cursor in the middle of the screen, so it is switched off
; to reach the choice and the caller turns it on again.
SellThroughDialogue(parts, logStep) {
    before := ReadInventoryCount(parts).count
    choices := OpenMerchantDialogue()
    openedAt := QpcMs()
    button := WaitForMerchantChoice(choices, MERCHANT_SELL_CHOICE)
    logStep("merchant_open", [Round(QpcMs() - openedAt)])
    Send("{LShift}")
    WaitUntilQpc(QpcMs() + DIG_TURN_SETTLE_MS)
    point := MerchantChoicePoint(choices, button)
    HoverScreenPoint(point)
    ClickGame()
    MoveCursorToRobloxCentre()
    logStep("merchant_click", [Round(point[1]), Round(point[2])])
    after := WaitForCountBelow(parts, before)
    logStep("merchant_result", [before, after])
    EnsureShiftLock()
    if (after = "")
        throw Error(Format("The Merchant did not buy anything (still {} items).", before))
    return before - after
}

; The Choices billboard once the dialogue is open.
OpenMerchantDialogue() {
    Loop MERCHANT_OPEN_ATTEMPTS {
        Send("{" KEY_INTERACT "}")
        deadline := QpcMs() + MERCHANT_OPEN_MS
        while (QpcMs() < deadline) {
            choices := FindChildByName(FindPlayerGui(), "Choices")
            if (choices)
                return choices
            WaitUntilQpc(QpcMs() + MERCHANT_POLL_MS)
        }
    }
    throw Error("The Merchant's dialogue did not open on E.")
}

; The screen point at the centre of the choice button.
MerchantChoicePoint(choices, button) {
    rect := WaitForSteadyRect(button)
    view := ReadCameraView()
    anchor := view ? ProjectToClient(view, FindChoicesAnchor(choices)) : ""
    if (!rect || !anchor)
        throw Error("Cannot find the Merchant's choices on screen.")
    offset := GuiToClient(view, rect.x + rect.w / 2, rect.y + rect.h / 2)
    return [view.clientX + anchor[1] + offset[1], view.clientY + anchor[2] + offset[2]]
}

; The TextButton of the choice reading text. The choices are filled in after
; the billboard appears, once the Merchant has spoken, later the more the game
; lags.
WaitForMerchantChoice(choices, text) {
    deadline := QpcMs() + MERCHANT_CHOICES_MS
    readable := false
    while (QpcMs() < deadline) {
        if (FindChildByName(FindPlayerGui(), "Choices") != choices)
            throw Error("The Merchant's dialogue closed before its choices showed.")
        background := FindChildByName(choices, "Background")
        template := background ? FindChildPath(background, ["Template", "TextButton"]) : 0
        textOffset := template ? FindButtonTextOffset(template, MERCHANT_TEMPLATE_TEXT) : ""
        readable := readable || textOffset != ""
        button := (textOffset = "") ? 0 : FindChoiceButton(background, textOffset, text)
        if (button)
            return button
        WaitUntilQpc(QpcMs() + MERCHANT_POLL_MS)
    }
    throw Error(readable ? Format("This Merchant offers no '{}'.", text) : "Cannot read the Merchant's choices. Roblox may have updated.")
}

FindChoiceButton(background, textOffset, text) {
    for option in ReadChildren(background) {
        button := FindChildByName(option, "TextButton")
        if (button && ReadTextAt(button + textOffset) = text)
            return button
    }
    return 0
}

FindButtonTextOffset(button, text) {
    offset := OFFSETS["TextLabelText"] - BUTTON_TEXT_SEARCH_BYTES
    while (offset <= OFFSETS["TextLabelText"] + BUTTON_TEXT_SEARCH_BYTES) {
        if (ReadTextAt(button + offset) = text)
            return offset
        offset += 8
    }
    return ""
}

; The world point the billboard's top left corner is drawn at.
FindChoicesAnchor(choices) {
    root := ReadRootFrame().position
    floats := ReadFloats(choices + MERCHANT_ANCHOR_SEARCH[1], (MERCHANT_ANCHOR_SEARCH[2] - MERCHANT_ANCHOR_SEARCH[1]) // 4)
    found := ""
    Loop floats.Length - 2 {
        point := [floats[A_Index], floats[A_Index + 1], floats[A_Index + 2]]
        if (!IsChoicesAnchor(point, root))
            continue
        if (found)
            throw Error("Cannot tell where the Merchant's choices are drawn. Roblox may have updated.")
        found := point
    }
    if (!found)
        throw Error("Cannot find where the Merchant's choices are drawn. Roblox may have updated.")
    return found
}

; Near the character and above its root part, but not the root part itself.
IsChoicesAnchor(point, root) {
    rise := point[2] - root[2]
    if (rise <= 0 || rise > MERCHANT_ANCHOR_MAX_STUDS)
        return false
    return Abs(point[1] - root[1]) <= MERCHANT_ANCHOR_MAX_STUDS && Abs(point[3] - root[3]) <= MERCHANT_ANCHOR_MAX_STUDS
}

; Listed at Start with the other things that will not work.
SellStartProblems() {
    if (g_AutoSellAt = AUTO_SELL_OFF || g_SellMethod != SELL_AT_MERCHANT)
        return []
    if (NearestMerchant(ReadRootFrame().position))
        return []
    return [Format("Auto Sell: no Merchant within {} studs.", MERCHANT_MAX_STUDS)]
}

; Returns the list.
AddSellMethodSettings(dialog) {
    dialog.AddText(GroupRow(10) " w" DIG_SETTINGS_LABEL_WIDTH, "With:")
    labels := []
    chosen := 1
    for choice in SELL_METHOD_CHOICES {
        labels.Push(Format(choice.label, MERCHANT_MAX_STUDS))
        if (choice.method = g_SellMethod)
            chosen := A_Index
    }
    method := dialog.AddDropDownList("x+6 yp-3 w" DIG_GROUP_FIELD_WIDTH " Choose" chosen, labels)
    method.OnEvent("Change", (control, *) => OnSellMethodChanged(control))
    return method
}

OnSellMethodChanged(control) {
    global g_SellMethod

    g_SellMethod := SELL_METHOD_CHOICES[control.Value].method
    SaveDigSettings()
}

LoadSellMethodSettings(saved) {
    global g_SellMethod

    if (!saved.HasOwnProp("sellMethod"))
        return
    for choice in SELL_METHOD_CHOICES {
        if (choice.method = saved.sellMethod)
            g_SellMethod := choice.method
    }
}
