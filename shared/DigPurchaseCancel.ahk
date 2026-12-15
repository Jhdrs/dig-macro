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

; A walk can take the character up to a shop, such as the Magnet Crates, and a
; dig click then opens the game's purchase window, which asks how many to buy
; and offers Purchase and Cancel. The game draws every such window in
; PlayerGui/Overlay (PurchasePrompt/Container/Options on 2026-12-15); any shown
; there with a Cancel button beside a Purchase button is closed with Cancel.
; Not in passive mode, where the player may have opened it.

global PURCHASE_DIALOG_GUI := "Overlay"
global PURCHASE_ACCEPT_TEXT := "Purchase"
global PURCHASE_CANCEL_TEXT := "Cancel"
global PURCHASE_BUTTON_DEPTH := 3
global PURCHASE_CHECK_MS := 250
global PURCHASE_CLOSE_MS := 1500
global PURCHASE_STATUS := "Closed a purchase window."

; True when a purchase window was open and has been closed.
CancelPurchaseWindow() {
    static checkAt := 0
    if (DigRun.passive || A_TickCount < checkAt)
        return false
    checkAt := A_TickCount + PURCHASE_CHECK_MS
    cancel := FindPurchaseCancel()
    if (!cancel)
        return false
    rect := ReadGuiRect(cancel)
    if (!rect)
        throw Error("A purchase window is open and its Cancel button cannot be read.")
    if (DigRun.human)
        StopWalking(DigRun.human.walker)
    ReleaseGameInputs()
    ClickCancel(rect)
    if (!WaitForPurchaseClosed())
        throw Error("Could not close the purchase window.")
    LogDigEvent("purchase_cancel")
    ShowDigStatus(PURCHASE_STATUS)
    return true
}

; Shift Lock holds the cursor in the middle of the screen, so it is switched
; off to reach the button and on again afterwards.
ClickCancel(rect) {
    TurnShiftLockBackOn()
    Send("{LShift}")
    WaitUntilQpc(QpcMs() + DIG_TURN_SETTLE_MS)
    HoverGuiRect(rect)
    ClickGame()
    MoveCursorToRobloxCentre()
    EnsureShiftLock()
}

WaitForPurchaseClosed() {
    deadline := QpcMs() + PURCHASE_CLOSE_MS
    while (QpcMs() < deadline) {
        if (!FindPurchaseCancel())
            return true
        WaitUntilQpc(QpcMs() + DIG_TURN_POLL_MS)
    }
    return false
}

; The Cancel button of a purchase window on screen, or 0.
FindPurchaseCancel() {
    overlay := FindChildByName(FindPlayerGui(), PURCHASE_DIALOG_GUI)
    if (!overlay)
        return 0
    for window in ReadChildren(overlay) {
        cancel := ReadGuiVisible(window) = 1 ? FindCancelBesidePurchase(window, PURCHASE_BUTTON_DEPTH) : 0
        if (cancel)
            return cancel
    }
    return 0
}

FindCancelBesidePurchase(node, depth) {
    for child in ReadChildren(node) {
        if (IsCancelBesidePurchase(child))
            return child
        found := depth > 1 ? FindCancelBesidePurchase(child, depth - 1) : 0
        if (found)
            return found
    }
    return 0
}

IsCancelBesidePurchase(button) {
    if (ReadClassName(button) != "TextButton" || ReadGuiVisible(button) != 1)
        return false
    textOffset := FindButtonTextOffset(button, PURCHASE_CANCEL_TEXT)
    if (textOffset = "")
        return false
    for sibling in ReadChildren(ReadParent(button)) {
        if (ReadClassName(sibling) = "TextButton" && ReadTextAt(sibling + textOffset) = PURCHASE_ACCEPT_TEXT)
            return true
    }
    return false
}
