# ============================================================================
#  dig-macro, based on OpenMacro XTernal
#  SPDX-License-Identifier: AGPL-3.0-only
#  SPDX-FileCopyrightText: (c) 2026 OpenMacro XTernal (@anorexc)
#
#  Licensed under the GNU Affero General Public License, version 3.0 ONLY.
#  Full terms: see the LICENSE file in the project root, or
#  https://www.gnu.org/licenses/agpl-3.0.txt
# ============================================================================

# Background set up, run as administrator from Settings, Background, after the
# player accepted its warnings. Does only what is missing, so it also repairs
# RDP Wrapper after a Windows update, shares a folder with the session account
# and makes the macro its shell, so it signs in to no desktop. Exit codes:
# 0 done, 1 failed, 2 the ZIP is not the original release, 3 neither the
# version list nor RDPWrapOffsetFinder knows this Windows, 4 no password was
# given for the new account, 5 done but Remote Desktop does not accept
# connections.

param(
    [string]$Zip,
    [Parameter(Mandatory)][string]$Ini,
    [Parameter(Mandatory)][string]$Log,
    [Parameter(Mandatory)][string]$Account,
    [Parameter(Mandatory)][string]$Owner,
    [Parameter(Mandatory)][string]$Shared
)
$ErrorActionPreference = 'Stop'

# RDPWrap-v1.6.2.zip as published by stascorp on GitHub, 1598578 bytes.
$ZipSha256 = '35A9481DDBED5177431A9EA4BD09468FE987797D7B1231D64942D17EB54EC269'
$WrapperDir = Join-Path $env:ProgramFiles 'RDP Wrapper'
# RDPWrapOffsetFinder-1.0.zip as published by llccd on GitHub, 1776231 bytes.
# It lives under $WrapperDir because Defender flags it too.
$FinderUrl = 'https://github.com/llccd/RDPWrapOffsetFinder/releases/download/v1.0/RDPWrapOffsetFinder-1.0.zip'
$FinderSha256 = '1A69FDC7182D3EC1110FD09D8AD4E9C9D0211FCC75ECE30B5920218D6887441E'
$FinderDir = Join-Path $WrapperDir 'offsetfinder'
$SymbolServer = 'https://msdl.microsoft.com/download/symbols'
$ServiceKey = 'HKLM:\SYSTEM\CurrentControlSet\Services\TermService\Parameters'
$TerminalServerKey = 'HKLM:\SYSTEM\CurrentControlSet\Control\Terminal Server'
$PolicyKey = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows NT\Terminal Services'
$RemoteDesktopUsersSid = 'S-1-5-32-555'
$RemoteSignInRight = 'SeRemoteInteractiveLogonRight'
$WinStationsKey = "$TerminalServerKey\WinStations"
# What Remote Desktop Users get in Windows' default connection permissions:
# query, sign in and connect.
$RemoteDesktopUserAccess = 0x121
# LsaAddAccountRights adds a right and keeps the account's others. AddRight
# returns a Windows error code, 0 when it worked.
$LsaRightsCode = @'
[StructLayout(LayoutKind.Sequential)]
struct LsaString { public ushort Length; public ushort MaximumLength; [MarshalAs(UnmanagedType.LPWStr)] public string Buffer; }
[StructLayout(LayoutKind.Sequential)]
struct LsaAttributes { public int Length; public IntPtr RootDirectory; public IntPtr ObjectName; public uint Attributes; public IntPtr SecurityDescriptor; public IntPtr SecurityQualityOfService; }
[DllImport("advapi32.dll")] static extern uint LsaOpenPolicy(IntPtr system, ref LsaAttributes attributes, uint access, out IntPtr policy);
[DllImport("advapi32.dll")] static extern uint LsaAddAccountRights(IntPtr policy, byte[] sid, LsaString[] rights, uint count);
[DllImport("advapi32.dll")] static extern uint LsaClose(IntPtr policy);
[DllImport("advapi32.dll")] static extern int LsaNtStatusToWinError(uint status);
// POLICY_CREATE_ACCOUNT | POLICY_LOOKUP_NAMES
const uint PolicyAccess = 0x810;
public static int AddRight(byte[] sid, string right) {
    LsaAttributes attributes = new LsaAttributes();
    attributes.Length = Marshal.SizeOf(attributes);
    IntPtr policy;
    uint status = LsaOpenPolicy(IntPtr.Zero, ref attributes, PolicyAccess, out policy);
    if (status != 0) return LsaNtStatusToWinError(status);
    LsaString name = new LsaString();
    name.Buffer = right;
    name.Length = (ushort)(right.Length * 2);
    name.MaximumLength = (ushort)(name.Length + 2);
    status = LsaAddAccountRights(policy, sid, new LsaString[] { name }, 1);
    LsaClose(policy);
    return LsaNtStatusToWinError(status);
}
'@
$AgentTaskName = 'DIG Macro background session'

function Write-Log([string]$Text) {
    Add-Content -LiteralPath $Log -Value ('{0}  {1}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Text) -Encoding UTF8
}

function Test-WrapperInstalled {
    return (Get-ItemProperty -LiteralPath $ServiceKey).ServiceDll -like '*\rdpwrap.dll'
}

# Defender flags RDP Wrapper; without the exclusion it removes its files.
function Add-DefenderExclusion {
    try {
        Add-MpPreference -ExclusionPath $WrapperDir
        Write-Log "Added a Windows Defender exclusion for $WrapperDir."
    } catch {
        Write-Log "Could not add a Windows Defender exclusion ($($_.Exception.Message)); another antivirus may remove RDP Wrapper."
    }
}

function Install-Wrapper {
    if (-not $Zip) { throw 'RDP Wrapper is not installed and no package was downloaded.' }
    if ((Get-FileHash -LiteralPath $Zip -Algorithm SHA256).Hash -ne $ZipSha256) {
        Write-Log 'The downloaded RDP Wrapper package is not the original release. Nothing was installed.'
        exit 2
    }
    $package = Join-Path $WrapperDir 'package'
    New-Item -ItemType Directory -Force -Path $package | Out-Null
    Expand-Archive -LiteralPath $Zip -DestinationPath $package -Force
    Start-Process -FilePath (Join-Path $package 'RDPWInst.exe') -ArgumentList '-i' -Wait -WindowStyle Hidden
    if (-not (Test-WrapperInstalled)) { throw 'RDP Wrapper did not install; an antivirus may have removed it.' }
    Write-Log "Installed RDP Wrapper 1.6.2. Its package, with uninstall.bat, is in $package."
}

function Get-OffsetFinder {
    $build = if ([Environment]::Is64BitOperatingSystem) { '64bit' } else { '32bit' }
    $exe = Join-Path $FinderDir "$build\RDPWrapOffsetFinder.exe"
    if (Test-Path -LiteralPath $exe) { return $exe }
    New-Item -ItemType Directory -Force -Path $FinderDir | Out-Null
    $zip = Join-Path $FinderDir 'RDPWrapOffsetFinder-1.0.zip'
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    $ProgressPreference = 'SilentlyContinue'
    Invoke-WebRequest -UseBasicParsing -Uri $FinderUrl -OutFile $zip
    if ((Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash -ne $FinderSha256) {
        Remove-Item -LiteralPath $zip
        throw 'the download is not the original release'
    }
    Expand-Archive -LiteralPath $zip -DestinationPath $FinderDir -Force
    Remove-Item -LiteralPath $zip
    Write-Log "Downloaded RDPWrapOffsetFinder 1.0 to $FinderDir."
    return $exe
}

# Works out this Windows' offsets from Microsoft's debug symbols and adds them
# to the downloaded version list, which Update-VersionList then puts in place.
function Add-FoundOffsets([string]$Version) {
    try {
        $exe = Get-OffsetFinder
        $env:_NT_SYMBOL_PATH = 'srv*{0}*{1}' -f (Join-Path $FinderDir 'symbols'), $SymbolServer
        $found = (& $exe) -join "`r`n"
        $finderExit = $LASTEXITCODE
    } catch {
        Write-Log "RDPWrapOffsetFinder could not run: $($_.Exception.Message)"
        return $false
    }
    if ($finderExit -ne 0 -or $found -match 'ERROR|not found' -or -not $found.Contains("[$Version-SLInit]")) {
        Write-Log "RDPWrapOffsetFinder could not work out the offsets for $Version (exit $finderExit): $($found -replace "`r`n", ' | ')"
        return $false
    }
    Add-Content -LiteralPath $Ini -Value "`r`n; Worked out on this PC by RDPWrapOffsetFinder 1.0`r`n$found" -Encoding ASCII
    Write-Log "RDPWrapOffsetFinder worked out the offsets for $Version."
    return $true
}

# Restarting Remote Desktop ends any session open on it, so only when the list changed.
function Update-VersionList {
    $target = Join-Path $WrapperDir 'rdpwrap.ini'
    if ((Test-Path -LiteralPath $target) -and (Get-FileHash -LiteralPath $target).Hash -eq (Get-FileHash -LiteralPath $Ini).Hash) {
        Write-Log 'The RDP Wrapper version list is already the latest.'
        return
    }
    Copy-Item -LiteralPath $Ini -Destination $target -Force
    Restart-Service -Name TermService -Force
    Write-Log 'Put the latest RDP Wrapper version list in place and restarted Remote Desktop.'
}

function Enable-RemoteDesktop {
    Set-ItemProperty -LiteralPath $TerminalServerKey -Name fDenyTSConnections -Value 0
    New-Item -Path $PolicyKey -Force | Out-Null
    Set-ItemProperty -LiteralPath $PolicyKey -Name bEnumerateHWBeforeSW -Value 1 -Type DWord
    Write-Log 'Remote Desktop is on and remote sessions use the graphics card.'
}

function Add-SessionAccount {
    if (-not (Get-LocalUser -Name $Account -ErrorAction SilentlyContinue)) {
        $credential = Get-Credential -UserName $Account -Message "Choose a password for the Windows account $Account. You sign in to it over Remote Desktop."
        if (-not $credential -or $credential.Password.Length -eq 0) {
            Write-Log "No password was given, so the account $Account was not created."
            exit 4
        }
        New-LocalUser -Name $Account -Password $credential.Password -PasswordNeverExpires -AccountNeverExpires -Description 'Second session for digging in the background' | Out-Null
        Write-Log "Created the Windows account $Account."
    }
    if (Get-LocalGroup -SID $RemoteDesktopUsersSid -ErrorAction SilentlyContinue) {
        Add-RemoteDesktopUser
    } else {
        Grant-RemoteSignIn
    }
}

function Add-RemoteDesktopUser {
    if (Get-LocalGroupMember -SID $RemoteDesktopUsersSid | Where-Object { $_.Name -like "*\$Account" }) { return }
    Add-LocalGroupMember -SID $RemoteDesktopUsersSid -Member $Account
    Write-Log "Allowed $Account to sign in over Remote Desktop."
}

# Windows Home has no Remote Desktop Users group, so the account is given what
# membership grants: the right to sign in over Remote Desktop and user access
# to its connection.
function Grant-RemoteSignIn {
    $sid = (Get-LocalUser -Name $Account).SID
    Grant-RemoteSignInRight $sid
    Grant-RemoteConnection $sid
    Write-Log "Allowed $Account to sign in over Remote Desktop (this Windows has no Remote Desktop Users group)."
}

# Granting the right again changes nothing.
function Grant-RemoteSignInRight([System.Security.Principal.SecurityIdentifier]$Sid) {
    Add-Type -Namespace DigMacro -Name Lsa -MemberDefinition $LsaRightsCode
    $sidBytes = New-Object byte[] $Sid.BinaryLength
    $Sid.GetBinaryForm($sidBytes, 0)
    $lsaError = [DigMacro.Lsa]::AddRight($sidBytes, $RemoteSignInRight)
    if ($lsaError -ne 0) { throw ('Could not let {0} sign in over Remote Desktop (error {1}).' -f $Account, $lsaError) }
}

# The connection's own permissions, or Windows' default ones while it has none,
# with the account added. Windows Home has no WMI class for this
# (root\cimv2\TerminalServices), so they are written where Remote Desktop
# keeps them, and it is restarted to read them.
function Grant-RemoteConnection([System.Security.Principal.SecurityIdentifier]$Sid) {
    $connectionKey = "$WinStationsKey\RDP-Tcp"
    $current = (Get-ItemProperty -LiteralPath $connectionKey).Security
    if (-not $current) { $current = (Get-ItemProperty -LiteralPath $WinStationsKey).DefaultSecurity }
    if (-not $current) { throw 'Remote Desktop has no connection permissions to add the account to.' }
    $descriptor = New-Object System.Security.AccessControl.RawSecurityDescriptor -ArgumentList ([byte[]]$current), 0
    $acl = $descriptor.DiscretionaryAcl
    if ($acl | Where-Object { $_.SecurityIdentifier -eq $Sid -and ($_.AccessMask -band $RemoteDesktopUserAccess) -eq $RemoteDesktopUserAccess }) { return }
    $ace = New-Object System.Security.AccessControl.CommonAce -ArgumentList 'None', 'AccessAllowed', $RemoteDesktopUserAccess, $Sid, $false, $null
    $acl.InsertAce($acl.Count, $ace)
    $bytes = New-Object byte[] $descriptor.BinaryLength
    $descriptor.GetBinaryForm($bytes, 0)
    Set-ItemProperty -LiteralPath $connectionKey -Name Security -Value $bytes -Type Binary
    Restart-Service -Name TermService -Force
}

# Windows makes the profile at the first sign in; making it now lets the
# session's settings be written before that.
function Get-SessionProfilePath([string]$Sid) {
    $userProfile = Get-CimInstance Win32_UserProfile -Filter "SID='$Sid'"
    if ($userProfile) { return $userProfile.LocalPath }
    Add-Type -Namespace DigMacro -Name UserEnv -MemberDefinition '[DllImport("userenv.dll", CharSet = CharSet.Unicode)] public static extern int CreateProfile(string sid, string userName, System.Text.StringBuilder path, uint size);'
    $path = New-Object System.Text.StringBuilder 260
    $result = [DigMacro.UserEnv]::CreateProfile($Sid, $Account, $path, 260)
    if ($result -ne 0) { throw ('Could not make the profile of {0} (0x{1:X8}).' -f $Account, $result) }
    return $path.ToString()
}

# A hive left loaded would make Windows give the account a temporary profile at
# its next sign in, so the unload is retried while Windows lets go of it.
function Dismount-SessionHive([string]$Hive) {
    for ($try = 0; $try -lt 5; $try++) {
        [GC]::Collect()
        & reg.exe unload $Hive | Out-Null
        if ($LASTEXITCODE -eq 0) { return }
        Start-Sleep -Seconds 1
    }
    throw "Could not close the settings of $Account; restart the PC before it signs in."
}

# The session account has no desktop: the macro is its shell, so the session
# shows only Roblox and the macro's own windows. Programs set to start at sign
# in, for every account (clip recorders, device software) or for this one, are
# off too, in case Windows starts the desktop anyway.
function Set-SessionShell {
    $sid = (Get-LocalUser -Name $Account).SID.Value
    $hiveName = $sid
    $loadedHere = -not (Test-Path -LiteralPath "Registry::HKEY_USERS\$sid")
    if ($loadedHere) {
        $hiveName = 'DigMacroSession'
        & reg.exe load "HKU\$hiveName" (Join-Path (Get-SessionProfilePath $sid) 'NTUSER.DAT') | Out-Null
        if ($LASTEXITCODE -ne 0) { throw "Could not open the settings of $Account." }
    }
    try {
        Write-SessionPolicies $hiveName
    } finally {
        if ($loadedHere) { Dismount-SessionHive "HKU\$hiveName" }
    }
    Write-Log "$Account signs in to the macro and Roblox only, without a desktop, from its next sign in."
}

function Write-SessionPolicies([string]$HiveName) {
    $policies = "$HiveName\Software\Microsoft\Windows\CurrentVersion\Policies"
    $explorer = [Microsoft.Win32.Registry]::Users.CreateSubKey("$policies\Explorer")
    $system = [Microsoft.Win32.Registry]::Users.CreateSubKey("$policies\System")
    try {
        $explorer.SetValue('DisableLocalMachineRun', 1, [Microsoft.Win32.RegistryValueKind]::DWord)
        $explorer.SetValue('DisableCurrentUserRun', 1, [Microsoft.Win32.RegistryValueKind]::DWord)
        $system.SetValue('Shell', ('"{0}" "{1}" /agent' -f (Join-Path $Shared 'app\AutoHotkey.exe'), (Join-Path $Shared 'app\DigMacro.ahk')))
    } finally {
        $explorer.Dispose()
        $system.Dispose()
    }
}

# Earlier set ups started the macro from a scheduled task at sign in; with the
# macro as the shell it would start twice.
function Remove-AgentTask {
    if (-not (Get-ScheduledTask -TaskName $AgentTaskName -ErrorAction SilentlyContinue)) { return }
    Unregister-ScheduledTask -TaskName $AgentTaskName -Confirm:$false
    Write-Log "Removed the scheduled task $AgentTaskName."
}

# Only the player's account and the session account may change the copy of the
# macro that the session account runs.
function Add-SharedFolder {
    New-Item -ItemType Directory -Force -Path $Shared | Out-Null
    & icacls.exe $Shared /inheritance:r /grant:r '*S-1-5-18:(OI)(CI)F' '*S-1-5-32-544:(OI)(CI)F' "${Owner}:(OI)(CI)M" "${Account}:(OI)(CI)M" | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "Could not set who may use $Shared." }
    Write-Log "$Shared is shared by $Owner and $Account."
}

# Remote Desktop can take a few seconds to listen after it restarts. On some
# Windows Home builds it does not listen until the PC restarts.
function Test-RemoteDesktopListening {
    $port = (Get-ItemProperty -LiteralPath "$TerminalServerKey\WinStations\RDP-Tcp" -ErrorAction SilentlyContinue).PortNumber
    if (-not $port) { $port = 3389 }
    for ($second = 0; $second -lt 15; $second++) {
        if (Get-NetTCPConnection -State Listen -LocalPort $port -ErrorAction SilentlyContinue) { return $true }
        Start-Sleep -Seconds 1
    }
    Write-Log "Remote Desktop does not accept connections on port $port. Restarting the PC usually fixes it."
    return $false
}

try {
    $version = (Get-Item -LiteralPath "$env:WINDIR\System32\termsrv.dll").VersionInfo.FileVersionRaw.ToString()
    Write-Log "Set up started for Windows Remote Desktop $version."
    Add-DefenderExclusion
    if (-not (Select-String -LiteralPath $Ini -SimpleMatch "[$version]" -Quiet)) {
        Write-Log "The RDP Wrapper version list does not know $version yet; asking RDPWrapOffsetFinder."
        if (-not (Add-FoundOffsets $version)) {
            Write-Log 'RDP Wrapper was not set up.'
            exit 3
        }
    }
    if (-not (Test-WrapperInstalled)) { Install-Wrapper }
    Update-VersionList
    Enable-RemoteDesktop
    Add-SessionAccount
    Add-SharedFolder
    Set-SessionShell
    Remove-AgentTask
    Write-Log 'Set up finished.'
    if (-not (Test-RemoteDesktopListening)) { exit 5 }
    exit 0
} catch {
    Write-Log "Set up failed: $($_.Exception.Message)"
    exit 1
}
