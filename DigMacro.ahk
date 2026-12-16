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
#SingleInstance Force

#Include shared\DigCore.ahk
#Include shared\DigTheme.ahk
#Include shared\DigCheckbox.ahk
#Include shared\DigGame.ahk
#Include shared\DigAim.ahk
#Include shared\DigWorld.ahk
#Include shared\DigTurn.ahk
#Include shared\DigAnchor.ahk
#Include shared\DigPlayerFilter.ahk
#Include shared\DigGuard.ahk
#Include shared\DigServerGuard.ahk
#Include shared\DigWatcherGuard.ahk
#Include shared\DigFollowerGuard.ahk
#Include shared\DigStaffGuard.ahk
#Include shared\DigChatGuard.ahk
#Include shared\DigBlockHop.ahk
#Include shared\DigWalk.ahk
#Include shared\DigHumanMove.ahk
#Include shared\DigHumanHops.ahk
#Include shared\DigHumanStyle.ahk
#Include shared\DigHumanWalker.ahk
#Include shared\DigView.ahk
#Include shared\DigArea.ahk
#Include shared\DigAreaPlan.ahk
#Include shared\DigAreaSelect.ahk
#Include shared\DigOverlay.ahk
#Include shared\DigOverlayLayers.ahk
#Include shared\DigServerInfo.ahk
#Include shared\DigShowcase.ahk
#Include shared\DigSell.ahk
#Include shared\DigFavorite.ahk
#Include shared\DigMerchant.ahk
#Include shared\DigHotbar.ahk
#Include shared\DigHorn.ahk
#Include shared\DigTotem.ahk
#Include shared\DigGear.ahk
#Include shared\DigReconnect.ahk
#Include shared\DigServerHop.ahk
#Include shared\DigDiscord.ahk
#Include shared\DigBot.ahk
#Include shared\DigBotActions.ahk
#Include shared\DigCharm.ahk
#Include shared\DigChisel.ahk
#Include shared\DigChiselOdds.ahk
#Include shared\DigPerf.ahk
#Include shared\DigSummary.ahk
#Include shared\DigHistory.ahk
#Include shared\DigNearbyPlayers.ahk
#Include shared\DigPromptButtons.ahk
#Include shared\DigPurchaseCancel.ahk
#Include shared\DigClip.ahk
#Include shared\DigBackground.ahk
#Include shared\DigBackgroundAgent.ahk
#Include shared\DigBackgroundRoblox.ahk
#Include shared\DigBackgroundRemote.ahk
#Include shared\DigMacro.ahk
#Include shared\DigWindow.ahk
#Include shared\DigSettingsScroll.ahk
#Include shared\DigMiniStatus.ahk
#Include shared\DigChangelog.ahk
#Include shared\DigChiselPanel.ahk
#Include shared\DigUpdate.ahk
#Include shared\DigUpdateInstall.ahk
#Include shared\DigUpdateSignature.ahk

; A click, an arrow or W/S must never be left held down if the script exits.
OnExit((*) => ReleaseGameInputs())
OnExit((*) => SaveDigSettings())

CopyLegacyUserFiles()
g_Area := LoadArea()
LoadDigSettings()
SetProgramIcon()
g_OverlayExtraLayers.Push({ draw: DrawSellButtonLayer, key: () => "" })
AddOverlayLayers()
g_OverlayTextSink := PutOverlayLinesInWindow
g_OffsetsProgressSink := OnOffsetsProgress

if (DIG_IS_AGENT)
    StartBackgroundAgent()
else
    StartPlayerWindows()
; After the window opens: after a Roblox update, finding the new offsets can
; take half a minute, which the window shows as it goes.
CheckRobloxOffsets()
SetTimer(CheckRobloxOffsets, DIG_OFFSETS_CHECK_MS)

; The background session is run from the player's own window only. The keys act
; only from Roblox or a window of the macro: F3 is Find in most programs, and a
; key pressed in another program must not change a run.
#HotIf !DIG_IS_AGENT && g_DigWindow && IsDigHotkeyWindowActive()
F1::ToggleActiveMode()
F2::ToggleDigCalibration()
F3::ToggleMacroOverlay()
F4::SelectMacroArea()
F5::ClearMacroArea()
F8::ExitApp()
#HotIf

#HotIf g_Selection
Esc::CancelAreaSelection()
#HotIf

; While a charm is being chosen, a click on the game picks the card under it
; instead of reaching the game.
#HotIf g_CharmPicking && !IsMouseOverDigWindow()
LButton::PickCharmAtCursor()
#HotIf g_CharmPicking
Esc::CancelCharmPick()
#HotIf
