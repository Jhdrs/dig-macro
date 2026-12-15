# ============================================================================
#  dig-macro, based on OpenMacro XTernal
#  SPDX-License-Identifier: AGPL-3.0-only
#  SPDX-FileCopyrightText: (c) 2026 OpenMacro XTernal (@anorexc)
#
#  Licensed under the GNU Affero General Public License, version 3.0 ONLY.
#  Full terms: see the LICENSE file in the project root, or
#  https://www.gnu.org/licenses/agpl-3.0.txt
# ============================================================================

# Keeps the player's Discord bot connected to Discord's gateway, which a button
# press reaches only through. AutoHotkey cannot: its WebSocket receive blocks
# with no time limit, so it could not send the heartbeat Discord asks for. Each
# press is answered at once (Discord allows 3 s) as "thinking", visible to the
# presser only, and written to the inbox as one JSON line for the macro, which
# does the rest. The token comes in DIG_BOT_TOKEN, kept off the command line.
# Ends with the macro.

param([string]$Inbox, [int]$ParentPid)

$ErrorActionPreference = 'Stop'
# Windows PowerShell 5.1 may offer only older TLS, which Discord refuses.
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$gatewayUrl = 'wss://gateway.discord.gg/?v=10&encoding=json'
$apiBase = 'https://discord.com/api/v10'
$token = $env:DIG_BOT_TOKEN
$utf8 = New-Object Text.UTF8Encoding $false
$waitMs = 1000
$retryMs = 5000
$maxRetryMs = 60000
# Discord closes with these when the token or the bot's set-up is wrong;
# trying again cannot help.
$fatalCloses = @(4004, 4010, 4011, 4012, 4013, 4014)

function Write-Inbox($entry) {
    $line = ($entry | ConvertTo-Json -Compress) + "`n"
    [IO.File]::AppendAllText($Inbox, $line, $utf8)
}

function Test-ParentAlive {
    return [bool](Get-Process -Id $ParentPid -ErrorAction SilentlyContinue)
}

function Send-Gateway($socket, $payload) {
    $bytes = $utf8.GetBytes(($payload | ConvertTo-Json -Compress -Depth 5))
    $segment = New-Object ArraySegment[byte] -ArgumentList @(, $bytes)
    $socket.SendAsync($segment, 'Text', $true, [Threading.CancellationToken]::None).Wait()
}

function Send-Identify($socket) {
    $properties = @{ os = 'windows'; browser = 'dig-macro'; device = 'dig-macro' }
    Send-Gateway $socket @{ op = 2; d = @{ token = $token; intents = 0; properties = $properties } }
}

# Answered as "thinking", for the presser only, before the macro looks at it.
function Receive-Button($interaction) {
    if ($interaction.type -ne 3) { return }
    $body = '{"type":5,"data":{"flags":64}}'
    $url = "$apiBase/interactions/$($interaction.id)/$($interaction.token)/callback"
    Invoke-RestMethod -Method Post -Uri $url -Body $body -ContentType 'application/json' | Out-Null
    $user = if ($interaction.member) { $interaction.member.user.id } else { $interaction.user.id }
    Write-Inbox @{ button = $interaction.data.custom_id; token = $interaction.token; user = $user }
}

# One whole message, which Discord may send in several frames.
function Read-Message($socket, $buffer, $pending) {
    $text = New-Object Text.StringBuilder
    $result = $pending.Result
    $text.Append($utf8.GetString($buffer, 0, $result.Count)) | Out-Null
    while (-not $result.EndOfMessage) {
        $segment = New-Object ArraySegment[byte] -ArgumentList @(, $buffer)
        $result = $socket.ReceiveAsync($segment, [Threading.CancellationToken]::None).Result
        $text.Append($utf8.GetString($buffer, 0, $result.Count)) | Out-Null
    }
    if ($result.MessageType -eq 'Close') { return $null }
    return $text.ToString() | ConvertFrom-Json
}

# Returns the close code, or 0 when the connection just dropped.
function Use-Gateway {
    $socket = New-Object Net.WebSockets.ClientWebSocket
    $socket.ConnectAsync([Uri]$gatewayUrl, [Threading.CancellationToken]::None).Wait()
    $buffer = New-Object byte[] 65536
    $state = @{ sequence = $null; beatMs = 0; beatAt = [DateTime]::MaxValue }
    $pending = $null
    while ($socket.State -eq 'Open') {
        if (-not (Test-ParentAlive)) { exit 0 }
        if ($null -eq $pending) {
            $segment = New-Object ArraySegment[byte] -ArgumentList @(, $buffer)
            $pending = $socket.ReceiveAsync($segment, [Threading.CancellationToken]::None)
        }
        if ([DateTime]::UtcNow -ge $state.beatAt) {
            Send-Gateway $socket @{ op = 1; d = $state.sequence }
            $state.beatAt = [DateTime]::UtcNow.AddMilliseconds($state.beatMs)
        }
        if (-not $pending.Wait($waitMs)) { continue }
        $message = Read-Message $socket $buffer $pending
        $pending = $null
        if ($null -eq $message) { break }
        if ($null -ne $message.s) { $state.sequence = $message.s }
        switch ($message.op) {
            10 {
                $state.beatMs = $message.d.heartbeat_interval
                $state.beatAt = [DateTime]::UtcNow.AddMilliseconds($state.beatMs * (Get-Random -Minimum 0.0 -Maximum 1.0))
                Send-Identify $socket
            }
            1 { Send-Gateway $socket @{ op = 1; d = $state.sequence } }
            7 { return 0 }
            9 { return 0 }
            0 {
                if ($message.t -eq 'READY') { Write-Inbox @{ event = 'ready' } }
                elseif ($message.t -eq 'INTERACTION_CREATE') { Receive-Button $message.d }
            }
        }
    }
    if ($socket.CloseStatus) { return [int]$socket.CloseStatus }
    return 0
}

$delay = $retryMs
while (Test-ParentAlive) {
    try {
        $closed = Use-Gateway
        if ($fatalCloses -contains $closed) {
            Write-Inbox @{ event = 'refused'; code = $closed }
            exit 1
        }
        $delay = $retryMs
    } catch {
        Write-Inbox @{ event = 'dropped'; reason = $_.Exception.Message }
        $delay = [Math]::Min($delay * 2, $maxRetryMs)
    }
    Start-Sleep -Milliseconds $delay
}
