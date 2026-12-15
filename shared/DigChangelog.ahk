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

; What changed in this version, shown once on its first start, before the main
; window, and from Info in Settings. Rewritten with each release.
global CHANGELOG_TITLE := "What's new in {}"
global CHANGELOG_CONTINUE_TEXT := "Continue"
global CHANGELOG_CLOSE_TEXT := "Close"
global CHANGELOG_BUTTON_TEXT := "What's new"
global CHANGELOG_BUTTON_NOTE := "What changed in this version."
global CHANGELOG_TEXT := "
(
0.4.18
- Move like a player (Settings > Dig, experimental): walks with WASD while the
  camera looks around. Pick a Style: Keep walking, Short steps, Steps away or
  A mix.
- Hops and opens the glider on the way to the Merchant.
- Guard tab in sections, with a chat guard and an option to stop turning
  towards a player while paused.
- Rejoins the server after a failed connection.
- Closes purchase windows opened by a stray click.
- Usernames over the player dots in the overlay (Settings > Display).
- Settings tabs scroll when they are taller than the window.
- Reads the camera zoom again after the latest game update.
)"
global g_ChangelogSeen := ""

ShowChangelogOnce() {
    if (g_ChangelogSeen = DIG_VERSION) {
        OpenMainWindow()
        return
    }
    ShowChangelog("", CHANGELOG_CONTINUE_TEXT, FinishChangelogAtStart)
}

FinishChangelogAtStart() {
    global g_ChangelogSeen

    g_ChangelogSeen := DIG_VERSION
    SaveDigSettings()
    OpenMainWindow()
}

; Settings stays disabled while the changelog is open over it, as Settings does
; with the main window.
ShowChangelogFromSettings(settings) {
    settings.Opt("+Disabled")
    ShowChangelog(settings, CHANGELOG_CLOSE_TEXT, () => ReturnToSettings(settings))
}

ReturnToSettings(settings) {
    settings.Opt("-Disabled")
    WinActivate(settings)
}

ShowChangelog(owner, buttonText, onClose) {
    dialog := DigGui("+AlwaysOnTop" (owner ? " +Owner" owner.Hwnd : ""), Format(CHANGELOG_TITLE, DIG_VERSION))
    dialog.SetFont("s9", "Segoe UI")
    dialog.AddEdit("w420 r18 ReadOnly -TabStop", CHANGELOG_TEXT)
    button := dialog.AddButton("w100 Default", buttonText)
    button.OnEvent("Click", (*) => CloseChangelog(dialog, onClose))
    dialog.OnEvent("Close", (*) => CloseChangelog(dialog, onClose))
    dialog.Show()
}

CloseChangelog(dialog, onClose) {
    dialog.Destroy()
    onClose()
}

AddChangelogButton(dialog) {
    button := dialog.AddButton("xs y+8 w" DIG_SETTINGS_BUTTON_WIDTH, CHANGELOG_BUTTON_TEXT)
    button.OnEvent("Click", (*) => ShowChangelogFromSettings(dialog))
    dialog.AddText("x+8 yp+5 w" (DIG_SETTINGS_TEXT_WIDTH - DIG_SETTINGS_BUTTON_WIDTH - 8), CHANGELOG_BUTTON_NOTE)
}

LoadChangelogSettings(saved) {
    global g_ChangelogSeen

    if (saved.HasOwnProp("changelogSeen"))
        g_ChangelogSeen := String(saved.changelogSeen)
}
