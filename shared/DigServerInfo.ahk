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

; Server info the overlay shows: where the Traveling Merchant stands and when it
; leaves, and where the meteor of a Meteor Shower fell and what it holds.
; The server keeps the Merchant's place in Rules/TravelingMerchant_Location, "" while
; it is away, and the seconds it stays in TravelingMerchant_Timer. Its cart moves
; between places and stands under the map while it is away (seen 2026-12-11).
global TRAVELING_MERCHANT_LOCATION_RULE := "TravelingMerchant_Location"
global TRAVELING_MERCHANT_TIMER_RULE := "TravelingMerchant_Timer"
global TRAVELING_MERCHANT_CART_PATH := ["World", "NPCs", "Merchant Cart", "Center"]
global TRAVELING_MERCHANT_NAME := "Traveling Merchant"
global OVERLAY_MERCHANT_COLOR := 0xFFFFD040
; The cart's Center part is at its middle; the dot stands over its roof.
global OVERLAY_MERCHANT_ABOVE_STUDS := 8
; Found again whenever the Merchant moves, so a cart the game rebuilt is not
; read through a stale address.
global g_CachedMerchantCart := { dataModel: 0, location: "", center: 0 }

DrawMerchantLayer(painter) {
    if (!g_OverlayLayers.merchant)
        return
    merchant := ReadTravelingMerchant()
    if (!merchant)
        return
    point := [merchant.position[1], merchant.position[2] + OVERLAY_MERCHANT_ABOVE_STUDS, merchant.position[3]]
    DrawWorldMark(painter, point, { color: OVERLAY_MERCHANT_COLOR, dot: true, text: DescribeMerchant(merchant) })
}

DescribeMerchant(merchant) {
    left := Max(merchant.secondsLeft, 0)
    return Format("{}`n{}`nLeaves in {}:{:02}", TRAVELING_MERCHANT_NAME, PlaceWithStuds(merchant.location, merchant.position)
        , left // 60, Mod(left, 60))
}

; "Place, 120 studs", the place alone when your own position cannot be read, or
; the studs alone when the place is not known.
PlaceWithStuds(place, position) {
    me := ReadPartFrame(GetRootPart(GetCharacter()))
    if (!me)
        return place
    studs := Round(StudsBetween(position, me.position)) " studs"
    return place = "" ? studs : place ", " studs
}

MerchantLayerKey() {
    if (!g_OverlayLayers.merchant)
        return ""
    try
        merchant := ReadTravelingMerchant()
    catch as err
        return "merchant|" err.Message
    if (!merchant)
        return "merchant|away"
    return "merchant|" merchant.secondsLeft RoundedPoint(merchant.position)
}

; { location, secondsLeft, position }, or "" while the Merchant is away or on a
; server without one.
ReadTravelingMerchant() {
    rules := WorldRuleAddresses()
    if (!rules.Has(TRAVELING_MERCHANT_LOCATION_RULE) || !rules.Has(TRAVELING_MERCHANT_TIMER_RULE))
        return ""
    location := ReadString(rules[TRAVELING_MERCHANT_LOCATION_RULE])
    if (location = "")
        return ""
    frame := ReadPartFrame(MerchantCartCenter(location))
    if (!frame)
        return ""
    return { location: location, secondsLeft: ReadInt(rules[TRAVELING_MERCHANT_TIMER_RULE]), position: frame.position }
}

; The cart's Center part, or 0 when it cannot be found. It is looked for among
; about 150 NPCs, so it is kept for every frame until
; the game session or the Merchant's place changes.
MerchantCartCenter(location) {
    dataModel := GetDataModel()
    cache := g_CachedMerchantCart
    if (cache.center && cache.dataModel = dataModel && cache.location = location)
        return cache.center
    cache.center := FindChildPath(GetWorkspaceRoot(), TRAVELING_MERCHANT_CART_PATH)
    cache.dataModel := dataModel
    cache.location := location
    return cache.center
}

; The meteor of a Meteor Shower is Workspace/Active/ActiveMeteor: its Handle
; part is the rock, and the item it holds is a Model with a purchase prompt
; beside its Details. Spawns/MeteorNodes holds a part named after the place,
; where it lands (seen 2026-12-11, a Blood Crown in Verdant Vale).
global METEOR_PATH := ["Active", "ActiveMeteor"]
global METEOR_NODES_PATH := ["Spawns", "MeteorNodes"]
global METEOR_DETAILS_NAME := "Details"
global METEOR_NAME := "Meteor"
global OVERLAY_METEOR_COLOR := 0xFFFF7040
global OVERLAY_METEOR_ABOVE_STUDS := 6
; Active holds every falling star of the shower too, so the meteor is looked
; for at most this often rather than every frame.
global METEOR_LOOKUP_MS := 1000
global g_CachedMeteor := { foundAt: 0, meteor: "" }

DrawMeteorLayer(painter) {
    if (!g_OverlayLayers.meteor)
        return
    meteor := ReadMeteor()
    if (!meteor)
        return
    point := [meteor.position[1], meteor.position[2] + OVERLAY_METEOR_ABOVE_STUDS, meteor.position[3]]
    text := METEOR_NAME (meteor.items = "" ? "" : ": " meteor.items) "`n" PlaceWithStuds(meteor.place, meteor.position)
    DrawWorldMark(painter, point, { color: OVERLAY_METEOR_COLOR, dot: true, text: text })
}

MeteorLayerKey() {
    if (!g_OverlayLayers.meteor)
        return ""
    meteor := ReadMeteor()
    if (!meteor)
        return "meteor|none"
    return "meteor|" meteor.items RoundedPoint(meteor.position)
}

; { position, items, place } of the meteor, or "" when there is none.
ReadMeteor() {
    if (A_TickCount - g_CachedMeteor.foundAt < METEOR_LOOKUP_MS)
        return g_CachedMeteor.meteor
    g_CachedMeteor.foundAt := A_TickCount
    g_CachedMeteor.meteor := FindMeteor()
    return g_CachedMeteor.meteor
}

FindMeteor() {
    workspace := GetWorkspaceRoot()
    model := FindChildPath(workspace, METEOR_PATH)
    frame := model ? ReadPartFrame(FindChildByName(model, "Handle")) : ""
    if (!frame)
        return ""
    items := ""
    for child in ReadChildren(model) {
        name := ReadInstanceName(child)
        if (name != METEOR_DETAILS_NAME && ReadClassName(child) = "Model")
            items .= (items = "" ? "" : ", ") name
    }
    return { position: frame.position, items: items, place: NearestPartName(FindChildPath(workspace, METEOR_NODES_PATH), frame.position) }
}

; The name of the part under folder nearest to position, or "" when there is none.
NearestPartName(folder, position) {
    nearest := { name: "", studs: "" }
    for part in (folder ? ReadChildren(folder) : []) {
        frame := ReadPartFrame(part)
        studs := frame ? StudsBetween(frame.position, position) : ""
        if (studs != "" && (nearest.studs = "" || studs < nearest.studs))
            nearest := { name: ReadInstanceName(part), studs: studs }
    }
    return nearest.name
}
