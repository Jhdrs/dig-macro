# dig-macro, based on OpenMacro XTernal
# SPDX-License-Identifier: AGPL-3.0-only
#
# Publishes a signed release ZIP to the backup update source
# (tools/update-worker). The ZIP must have been signed first with
# SignRelease.ps1, which leaves <Zip>.sig next to it. The Worker address and
# admin token are read from Config, which stays on this PC:
#   { "url": "https://<worker>.workers.dev", "token": "<ADMIN_TOKEN>" }
param(
    [Parameter(Mandatory = $true)][string]$Zip,
    [Parameter(Mandatory = $true)][string]$Version,
    [string]$Config = (Join-Path $env:USERPROFILE '.dig-macro\update-backup.json')
)
$ErrorActionPreference = 'Stop'

$settings = Get-Content -LiteralPath $Config -Raw | ConvertFrom-Json
$signature = ([IO.File]::ReadAllText("$Zip.sig")).Trim()
$headers = @{
    Authorization = "Bearer $($settings.token)"
    'X-Version'   = $Version
    'X-Signature' = $signature
}
Invoke-RestMethod -Uri "$($settings.url.TrimEnd('/'))/release" -Method Put -Headers $headers -InFile $Zip -ContentType 'application/zip' | Out-Null
$latest = Invoke-RestMethod -Uri "$($settings.url.TrimEnd('/'))/latest"
"Backup now serves version $($latest.version)"
