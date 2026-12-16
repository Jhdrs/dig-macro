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

; With Move like a player, the walks to the Merchant and back hop as players do
; on a long walk, and on the way there the glider opens at a moderate distance:
; Space pressed again in the air opens it, as the server sees the jump. Space is
; held until the character rises, as for Jump. Every value here is a first
; guess, not measured: merchant_hop and merchant_glide in the log record them.

global KEY_JUMP := "sc039"
; No hop is started this close to the stop point, so the walk ends on the ground.
global HOP_STOP_STUDS := 6
; From one take-off to the next; a jump in DIG is about 0.5 s in the air.
global HOP_GAP_MIN_MS := 650
global HOP_GAP_MAX_MS := 1400
global HOP_GLIDE_CHANCE := 0.7
global HOP_GLIDE_FROM_MIN_STUDS := 20
global HOP_GLIDE_FROM_MAX_STUDS := 35
global HOP_GLIDE_TAPS_MIN := 3
global HOP_GLIDE_TAPS_MAX := 5
global HOP_GLIDE_FIRST_MIN_MS := 120
global HOP_GLIDE_FIRST_MAX_MS := 220
global HOP_GLIDE_TAP_MIN_MS := 50
global HOP_GLIDE_TAP_MAX_MS := 90
global HOP_GLIDE_GAP_MIN_MS := 60
global HOP_GLIDE_GAP_MAX_MS := 120

; Hops for a walk, or "" without Move like a player. glideStuds is how far from
; the stop point the glider opens, 0 for none.
NewWalkHops(glideStuds) {
    if (!DigRun || !DigRun.human)
        return ""
    return { nextAt: 0, heldAt: 0, startY: 0, glideStuds: glideStuds, gliding: false, tapsLeft: 0, tapAt: 0, tapDown: false }
}

; How far from the Merchant the glider opens on this walk, 0 when it does not.
ChooseGlideStuds() {
    if (Random(0.0, 1.0) >= HOP_GLIDE_CHANCE)
        return 0
    return Random(HOP_GLIDE_FROM_MIN_STUDS, HOP_GLIDE_FROM_MAX_STUDS)
}

; Called on every poll of a walk with the root frame and the studs left.
StepWalkHops(hops, root, remaining) {
    now := QpcMs()
    if (hops.heldAt) {
        ReleaseJumpWhenRisen(hops, root, now)
        return
    }
    if (hops.tapsLeft) {
        StepGlideTaps(hops, now)
        return
    }
    if (hops.gliding || remaining <= HOP_STOP_STUDS || now < hops.nextAt)
        return
    if (hops.glideStuds && remaining <= hops.glideStuds) {
        hops.gliding := true
        LogDigEvent("merchant_glide", "", [Round(remaining, 1)])
    } else {
        LogDigEvent("merchant_hop", "", [Round(remaining, 1)])
    }
    hops.heldAt := now
    hops.startY := root.position[2]
    hops.nextAt := now + Random(HOP_GAP_MIN_MS, HOP_GAP_MAX_MS)
    Send("{" KEY_JUMP " down}")
}

ReleaseJumpWhenRisen(hops, root, now) {
    if (root.position[2] < hops.startY + DIG_JUMP_RISE_STUDS && now - hops.heldAt < DIG_JUMP_HOLD_MS)
        return
    Send("{" KEY_JUMP " up}")
    hops.heldAt := 0
    if (!hops.gliding)
        return
    hops.tapsLeft := Random(HOP_GLIDE_TAPS_MIN, HOP_GLIDE_TAPS_MAX)
    hops.tapAt := now + Random(HOP_GLIDE_FIRST_MIN_MS, HOP_GLIDE_FIRST_MAX_MS)
}

; Space pressed a few times in the air, each held briefly, to open the glider.
StepGlideTaps(hops, now) {
    if (now < hops.tapAt)
        return
    if (hops.tapDown) {
        Send("{" KEY_JUMP " up}")
        hops.tapDown := false
        hops.tapsLeft -= 1
        hops.tapAt := now + Random(HOP_GLIDE_GAP_MIN_MS, HOP_GLIDE_GAP_MAX_MS)
        return
    }
    Send("{" KEY_JUMP " down}")
    hops.tapDown := true
    hops.tapAt := now + Random(HOP_GLIDE_TAP_MIN_MS, HOP_GLIDE_TAP_MAX_MS)
}

; Lets go of Space when the walk ends in the middle of a hop.
EndWalkHops(hops) {
    if (GetKeyState(KEY_JUMP))
        Send("{" KEY_JUMP " up}")
    hops.heldAt := 0
    hops.tapsLeft := 0
    hops.tapDown := false
}
