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

; The odds that one Chisel meets the targets, from the player's own rolls of
; the charm in the chisel logs: how often each set of pips came up, and how
; often each stat reached each rank. Pips are rolled independently: in 10,185
; rolls of one charm, two stats came up SS together 21 times against 28 by
; chance. Logs from before the charm's name was logged count only when every
; roll in them fits the charm's stats.

global CHISEL_LOG_ROW := '^[^,]*,[^,]*,(\d*),[^,]*,[^,]*,[^,]*,"([^"]*)"(?:,"([^"]*)")?'
global CHISEL_LOGGED_PIP := "^(.+) \((%|\+)\) (\S+)$"
global CHISEL_NO_PIPS_TEXT := "no pips"
global CHISEL_ODDS_MIN_ROLLS := 30
; "1 in 12714" is shown as "1 in 12,700": the logs do not support more.
global CHISEL_ODDS_DIGITS := 3

; { rolls, layouts, ranks, price }: layouts maps each set of pips to how often
; it came up, ranks maps each pip key to its counts per rank (index 1 for an
; unknown rank, n + 1 for CHARM_RANKS[n]), and price is the last price paid.
LoadChiselOdds(charm) {
    odds := { rolls: 0, layouts: Map(), ranks: Map(), price: "" }
    Loop Files DIG_LOG_DIR "\chisel-*.csv" {
        for row in CharmRowsInLog(FileRead(A_LoopFileFullPath, "UTF-8"), charm)
            AddChiselRoll(odds, row.pips, row.price)
    }
    return odds
}

; The rows of one log that are rolls of charm.
CharmRowsInLog(text, charm) {
    named := []
    unnamed := []
    unnamedFit := true
    for line in StrSplit(text, "`n", "`r") {
        if (!RegExMatch(line, CHISEL_LOG_ROW, &match))
            continue
        pips := ParseLoggedPips(match[2])
        if (pips = "")
            continue
        row := { price: match[1], pips: pips }
        if (match[3] != "") {
            if (match[3] = charm.name)
                named.Push(row)
            continue
        }
        unnamed.Push(row)
        unnamedFit := unnamedFit && FitsCharm(pips, charm.possible)
    }
    if (unnamedFit)
        named.Push(unnamed*)
    return named
}

; [{ key, rank }] from "Luck (%) A, Carry Load (+) C", or "" when unreadable.
ParseLoggedPips(text) {
    pips := []
    if (text = CHISEL_NO_PIPS_TEXT)
        return pips
    for part in StrSplit(text, ", ") {
        if (!RegExMatch(part, CHISEL_LOGGED_PIP, &match))
            return ""
        pips.Push({ key: PipKey(match[1], match[2] = "%" ? "Percent" : "Add"), rank: RankIndex(match[3]) })
    }
    return pips
}

FitsCharm(pips, possible) {
    if (pips.Length > possible.maxPips)
        return false
    for pip in pips {
        if (!IsPossibleKey(possible, pip.key))
            return false
    }
    return true
}

IsPossibleKey(possible, key) {
    for stat in possible.stats {
        if (stat.key = key)
            return true
    }
    return false
}

; A roll just made, counted with the logged ones.
AddChiselRollOf(odds, charm, price) {
    pips := []
    for pip in charm.pips
        pips.Push({ key: pip.key, rank: RankIndex(pip.rank) })
    AddChiselRoll(odds, pips, price)
}

AddChiselRoll(odds, pips, price) {
    odds.rolls += 1
    if (price != "")
        odds.price := price
    counts := Map()
    for pip in pips {
        counts[pip.key] := counts.Get(pip.key, 0) + 1
        if (!odds.ranks.Has(pip.key))
            odds.ranks[pip.key] := NewRankCounts()
        odds.ranks[pip.key][pip.rank + 1] += 1
    }
    name := ""
    for key, count in counts
        name .= key "=" count "|"
    if (!odds.layouts.Has(name))
        odds.layouts[name] := { count: 0, keys: counts }
    odds.layouts[name].count += 1
}

NewRankCounts() {
    counts := []
    Loop CHARM_RANKS.Length + 1
        counts.Push(0)
    return counts
}

; "Odds: 1 in 12,700, about $ 24,200,000", or "" with no target.
DescribeChiselOdds(charm) {
    if (!HasAnyTarget(charm.targets))
        return ""
    odds := charm.odds
    if (odds.rolls < CHISEL_ODDS_MIN_ROLLS)
        return Format("Odds: after {} Chisels ({} so far)", CHISEL_ODDS_MIN_ROLLS, odds.rolls)
    chance := ChanceOfTargets(odds, charm.targets)
    if (chance <= 0)
        return Format("Odds: not seen in {} Chisels", FormatMoney(odds.rolls))
    text := Format("Odds: 1 in {}", FormatMoney(RoundForOdds(1 / chance)))
    if (odds.price != "")
        text .= Format(", about $ {}", FormatMoney(RoundForOdds(odds.price / chance)))
    return text
}

ChanceOfTargets(odds, targets) {
    chance := 0
    for , layout in odds.layouts
        chance += layout.count / odds.rolls * ChanceInLayout(odds, layout.keys, targets)
    return chance
}

; The chance that a roll with these pips (key -> how many) meets the targets.
ChanceInLayout(odds, keys, targets) {
    pipCount := 0
    for , count in keys
        pipCount += count
    if (pipCount < targets.minPips)
        return 0
    chance := 1
    for key, target in targets.stats {
        if (target.rank)
            chance *= ChanceOfAtLeast(keys.Get(key, 0), ShareAtRank(odds, key, target.rank), target.count)
    }
    return chance
}

; The share of a stat's pips that came up at lowest (an index into CHARM_RANKS)
; or better.
ShareAtRank(odds, key, lowest) {
    if (!odds.ranks.Has(key))
        return 0
    atRank := 0
    total := 0
    for count in odds.ranks[key] {
        total += count
        if (A_Index - 1 >= lowest)
            atRank += count
    }
    return total ? atRank / total : 0
}

; At least wanted of tries pips reaching the rank, each with chance share.
ChanceOfAtLeast(tries, share, wanted) {
    chance := 0
    hits := wanted
    while (hits <= tries) {
        chance += Combinations(tries, hits) * share ** hits * (1 - share) ** (tries - hits)
        hits += 1
    }
    return chance
}

Combinations(total, chosen) {
    result := 1
    Loop chosen
        result := result * (total - A_Index + 1) / A_Index
    return result
}

RoundForOdds(value) {
    if (value < 10 ** CHISEL_ODDS_DIGITS)
        return Max(Round(value), 1)
    scale := 10 ** (Floor(Log(value)) - CHISEL_ODDS_DIGITS + 1)
    return Round(value / scale) * scale
}
