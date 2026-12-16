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

; Every release ZIP comes with UPDATE_SIG_NAME, its RSA PKCS#1 v1.5 SHA-256
; signature in Base64, made with a private key that stays on the maintainer's
; PC (tools/SignRelease.ps1). An update is installed only when the signature
; checks against this public key, so a release that did not come from that PC,
; from whichever source, is never installed. Checked with Windows' own CNG.

global UPDATE_SIG_NAME := UPDATE_ZIP_NAME ".sig"
global UPDATE_KEY_EXPONENT := "AQAB"
global UPDATE_KEY_MODULUS := "sK7Iapa17Po0eeF4G3B7bZGb6SEHX6uh3SDakWdaMmYx34JjyS533+7eMMx+P3O0JCZV4IcROc8adCqe77TR2NoU6CZ/bZyE8PKlSF1lCL4IQ9LkOvg4l6E75prXCjKF1GmFFVbUI2he/BTjpGeafwSiabP1MUspKjEVHRfxQP5A6Ehum+0sCfJ+CM1etPNIz7ZOWTZeWXenz7H5Oeo2p9dtIWtEkPRuVs4qkQpi28tH8LXexzF869qlFrb0mLgulfMiedC/7KHZLl4iehHYtCE8VhM3WdlUViAObOKGqQFUXiNRG3uByzTZRL85/dP/134lwPM06DyG1mgdMVJPZxtpAv+zhNX9bGTU/gZLwzWVAaUtL0DcW0V0+VQiYS7b9CR/LiNrqWWOFsmb0mi13OzA6+E1mINAefWhj3MQw/JkkXUGL/f9hHk+lro7BdrJFpfHw0pcz7AW4xS3FVXQ9rHvYSa8wfhIWbCCglaoKKGlxlBWOYx+i9Q212Pe4sd5"
; CNG names and values.
global BCRYPT_RSAPUBLIC_MAGIC := 0x31415352
global BCRYPT_RSAKEY_BLOB_HEADER_BYTES := 24
global BCRYPT_PAD_PKCS1 := 2
global SHA256_BYTES := 32
global CRYPT_STRING_BASE64 := 1

; True when sigText signs the file at zipPath under the release key.
IsSignedRelease(zipPath, sigText) {
    signature := Base64ToBuffer(Trim(sigText))
    if (!signature)
        return false
    return VerifyReleaseSignature(Sha256OfBuffer(FileRead(zipPath, "RAW")), signature)
}

VerifyReleaseSignature(digest, signature) {
    blob := ReleaseKeyBlob()
    CheckCng(DllCall("bcrypt\BCryptOpenAlgorithmProvider", "Ptr*", &alg := 0, "WStr", "RSA", "Ptr", 0, "UInt", 0, "UInt"))
    try {
        CheckCng(DllCall("bcrypt\BCryptImportKeyPair", "Ptr", alg, "Ptr", 0, "WStr", "RSAPUBLICBLOB", "Ptr*", &key := 0, "Ptr", blob, "UInt", blob.Size, "UInt", 0, "UInt"))
        hashName := "SHA256"
        padding := Buffer(A_PtrSize, 0)
        NumPut("Ptr", StrPtr(hashName), padding)
        status := DllCall("bcrypt\BCryptVerifySignature", "Ptr", key, "Ptr", padding, "Ptr", digest, "UInt", digest.Size
            , "Ptr", signature, "UInt", signature.Size, "UInt", BCRYPT_PAD_PKCS1, "UInt")
        DllCall("bcrypt\BCryptDestroyKey", "Ptr", key)
        return status = 0
    } finally {
        DllCall("bcrypt\BCryptCloseAlgorithmProvider", "Ptr", alg, "UInt", 0)
    }
}

; BCRYPT_RSAKEY_BLOB: magic, bit length and the sizes of the exponent, modulus
; and (absent) primes, then the exponent and the modulus, big-endian.
ReleaseKeyBlob() {
    exponent := Base64ToBuffer(UPDATE_KEY_EXPONENT)
    modulus := Base64ToBuffer(UPDATE_KEY_MODULUS)
    blob := Buffer(BCRYPT_RSAKEY_BLOB_HEADER_BYTES + exponent.Size + modulus.Size, 0)
    for value in [BCRYPT_RSAPUBLIC_MAGIC, modulus.Size * 8, exponent.Size, modulus.Size]
        NumPut("UInt", value, blob, (A_Index - 1) * 4)
    DllCall("RtlMoveMemory", "Ptr", blob.Ptr + BCRYPT_RSAKEY_BLOB_HEADER_BYTES, "Ptr", exponent, "UPtr", exponent.Size)
    DllCall("RtlMoveMemory", "Ptr", blob.Ptr + BCRYPT_RSAKEY_BLOB_HEADER_BYTES + exponent.Size, "Ptr", modulus, "UPtr", modulus.Size)
    return blob
}

Sha256OfBuffer(data) {
    CheckCng(DllCall("bcrypt\BCryptOpenAlgorithmProvider", "Ptr*", &alg := 0, "WStr", "SHA256", "Ptr", 0, "UInt", 0, "UInt"))
    try {
        CheckCng(DllCall("bcrypt\BCryptCreateHash", "Ptr", alg, "Ptr*", &hash := 0, "Ptr", 0, "UInt", 0, "Ptr", 0, "UInt", 0, "UInt", 0, "UInt"))
        digest := Buffer(SHA256_BYTES)
        CheckCng(DllCall("bcrypt\BCryptHashData", "Ptr", hash, "Ptr", data, "UInt", data.Size, "UInt", 0, "UInt"))
        CheckCng(DllCall("bcrypt\BCryptFinishHash", "Ptr", hash, "Ptr", digest, "UInt", digest.Size, "UInt", 0, "UInt"))
        DllCall("bcrypt\BCryptDestroyHash", "Ptr", hash)
        return digest
    } finally {
        DllCall("bcrypt\BCryptCloseAlgorithmProvider", "Ptr", alg, "UInt", 0)
    }
}

; The decoded bytes, or "" when text is not Base64.
Base64ToBuffer(text) {
    size := 0
    if (!DllCall("crypt32\CryptStringToBinaryW", "Str", text, "UInt", 0, "UInt", CRYPT_STRING_BASE64, "Ptr", 0, "UInt*", &size, "Ptr", 0, "Ptr", 0))
        return ""
    bytes := Buffer(size)
    if (!DllCall("crypt32\CryptStringToBinaryW", "Str", text, "UInt", 0, "UInt", CRYPT_STRING_BASE64, "Ptr", bytes, "UInt*", &size, "Ptr", 0, "Ptr", 0))
        return ""
    return bytes
}

CheckCng(status) {
    if (status != 0)
        throw Error(Format("Windows could not check the signature (0x{:08X}).", status))
}
