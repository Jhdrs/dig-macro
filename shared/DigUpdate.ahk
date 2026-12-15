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

; Once per start, asks the update Worker (tools/update-worker) for the latest
; release: its version and where to download its ZIP and signature. The answer is awaited on a timer, so a slow or blocked
; connection never holds the window up.

; An update checks this line in the downloaded copy (see CheckStagedVersion),
; so it keeps this form.
global DIG_VERSION := "0.4.18"
global UPDATE_ZIP_NAME := "dig-macro.zip"
global UPDATE_LATEST_URL := "https://dig-updates.larinkos.workers.dev/latest"

; { version, zipUrl, sigUrl } of a newer release once one is found.
global g_NewerRelease := ""

StartUpdateCheck() {
    SendHttpAsync("GET", UPDATE_LATEST_URL, { onDone: TakeLatestRelease })
}

TakeLatestRelease(request) {
    global g_NewerRelease

    try {
        release := (request.Status = 200) ? ReadLatestRelease(JSON.parse(request.ResponseText)) : ""
    } catch {
        return
    }
    if (!release || release.zipUrl = "" || release.sigUrl = "" || !IsNewerVersion(release.version, DIG_VERSION))
        return
    g_NewerRelease := release
    if (DigRun = "" && ChiselRun = "")
        ShowDigStatus(Format("Version {} is available.", release.version))
}

ReadLatestRelease(parsed) {
    return { version: parsed["version"], zipUrl: parsed["zip"], sigUrl: parsed["sig"] }
}

; Versions are major.minor.patch; one in any other form is never newer.
IsNewerVersion(version, current) {
    if (!RegExMatch(version, "^(\d+)\.(\d+)\.(\d+)$", &newer) || !RegExMatch(current, "^(\d+)\.(\d+)\.(\d+)$", &now))
        return false
    Loop 3 {
        if (Integer(newer[A_Index]) != Integer(now[A_Index]))
            return Integer(newer[A_Index]) > Integer(now[A_Index])
    }
    return false
}

AddVersionInfo(dialog) {
    dialog.AddText("xs y+16 w" DIG_SETTINGS_TEXT_WIDTH, Format("Version {}", DIG_VERSION))
    if (g_NewerRelease)
        dialog.AddLink("xs y+4 w" DIG_SETTINGS_TEXT_WIDTH, Format('Version {} is available: <a href="{}">download it</a>.', g_NewerRelease.version, g_NewerRelease.zipUrl))
}
