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

; How Move like a player gets from one dig to the next, as three kinds of
; player were seen to (2026-12-15): a short step and a dig where it is free, a
; walk a few steps away from the last hole, or walking on without stopping and
; clicking until the minigame opens. A mix changes between them now and then.

global HUMAN_STYLE_SHORT := "short"
global HUMAN_STYLE_AWAY := "away"
global HUMAN_STYLE_WALK := "walk"
global HUMAN_STYLE_MIX := "mix"
global HUMAN_STYLE_CHOICES := [
    { style: HUMAN_STYLE_SHORT, label: "Short steps" },
    { style: HUMAN_STYLE_AWAY, label: "Steps away" },
    { style: HUMAN_STYLE_WALK, label: "Keep walking" },
    { style: HUMAN_STYLE_MIX, label: "A mix" }
]
global HUMAN_STYLES_MIXED := [HUMAN_STYLE_SHORT, HUMAN_STYLE_AWAY, HUMAN_STYLE_WALK]
global HUMAN_MIX_MIN_MS := 3 * 60000
global HUMAN_MIX_MAX_MS := 8 * 60000
global g_HumanStyle := HUMAN_STYLE_WALK

; The style the run starts with: the chosen one, or a random one for a mix.
FirstHumanStyle() {
    if (g_HumanStyle != HUMAN_STYLE_MIX)
        return g_HumanStyle
    return HUMAN_STYLES_MIXED[Random(1, HUMAN_STYLES_MIXED.Length)]
}

; Between digs: a mix moves on to another style once its time is up.
UpdateMixedStyle(human) {
    if (g_HumanStyle != HUMAN_STYLE_MIX)
        return
    if (A_TickCount < human.styleUntil)
        return
    human.styleUntil := A_TickCount + Random(HUMAN_MIX_MIN_MS, HUMAN_MIX_MAX_MS)
    others := []
    for style in HUMAN_STYLES_MIXED {
        if (style != human.style)
            others.Push(style)
    }
    human.style := others[Random(1, others.Length)]
    LogDigEvent("human_style", "", [human.style])
}

; When a mix first changes style.
FirstStyleUntil() {
    if (g_HumanStyle != HUMAN_STYLE_MIX)
        return 0
    return A_TickCount + Random(HUMAN_MIX_MIN_MS, HUMAN_MIX_MAX_MS)
}

IsWalkingStyle(human) {
    return human && human.style = HUMAN_STYLE_WALK
}

; Read as a run starts, so it cannot change during one.
AddHumanStyleChoice(dialog) {
    labels := []
    chosen := 1
    for choice in HUMAN_STYLE_CHOICES {
        labels.Push(choice.label)
        if (choice.style = g_HumanStyle)
            chosen := A_Index
    }
    dialog.AddText(GroupRow(10) " w" DIG_SETTINGS_LABEL_WIDTH, "Style:")
    list := dialog.AddDropDownList("x+6 yp-3 w" DIG_GROUP_FIELD_WIDTH " Choose" chosen (DigRun ? " Disabled" : ""), labels)
    list.OnEvent("Change", OnHumanStyleChanged)
    return list
}

OnHumanStyleChanged(control, *) {
    global g_HumanStyle

    g_HumanStyle := HUMAN_STYLE_CHOICES[control.Value].style
    SaveDigSettings()
}

LoadHumanStyleSettings(saved) {
    global g_HumanStyle

    if (!saved.HasOwnProp("humanStyle"))
        return
    for choice in HUMAN_STYLE_CHOICES {
        if (choice.style = saved.humanStyle)
            g_HumanStyle := choice.style
    }
}
