# dig-macro, based on OpenMacro XTernal
# SPDX-License-Identifier: AGPL-3.0-only
#
# Signs a release ZIP: writes <Zip>.sig, the RSA PKCS#1 v1.5 SHA-256 signature
# of the ZIP in Base64, which the macro checks before it installs an update.
# The private key stays on the maintainer's PC (Key); its public half is
# UPDATE_KEY_MODULUS and UPDATE_KEY_EXPONENT in shared/DigUpdateSignature.ahk.
param(
    [Parameter(Mandatory = $true)][string]$Zip,
    [string]$Key = (Join-Path $env:USERPROFILE '.dig-macro\release-signing-key.xml')
)
$ErrorActionPreference = 'Stop'

$rsa = New-Object System.Security.Cryptography.RSACryptoServiceProvider
$rsa.PersistKeyInCsp = $false
$rsa.FromXmlString([IO.File]::ReadAllText($Key))
$signature = $rsa.SignData([IO.File]::ReadAllBytes($Zip), 'SHA256')
$rsa.Dispose()
$sigPath = "$Zip.sig"
[IO.File]::WriteAllText($sigPath, [Convert]::ToBase64String($signature), (New-Object Text.UTF8Encoding $false))
"Signed: $sigPath"
