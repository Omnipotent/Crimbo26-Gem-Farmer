# Standing verification gate for scripts/crimbo26_hell_gems.ash (ADR 27).
# Run from the repo root:  powershell -NoProfile -File tools\ash_gate.ps1
#
# All checks run on CODE ONLY: string literals (with backslash escapes) and
# // comments are stripped first, so counts are structural, not cosmetic.
# Checks (all must pass before committing):
#   1. brace delta == 0        (code-only; the raw-file baseline of 2 comes
#                               from braces inside strings/comments)
#   2. paren depth == 0        (EOF; the 2026-12-23 ship failed to compile on
#                               a missing paren the raw brace gate cannot see)
#   3. no one-arg group( calls (ASH requires group(int index, int count))
#   4. no code-level estReqRes * 2 (payout law is estimate_payout_gems only;
#                                  the 2 historical mentions are comments)
#   5. maximize( call sites == 4  (get_unbuffed + get_planned_build simulate
#                                  x2, per-element equip block, sweep guard)
#   6. no unterminated string literals, no negative paren depth
#   7. map value-type vs assigned literals (the 2026-12-27 ELEM_PAYOUT_OFFSET
#      ship declared string[string] but assigned int literals, so every lookup
#      yielded a string and "g += MAP[elem]" failed to compile with "Cannot
#      store string in g of type int" - the static gate cannot type-check, but
#      literal-vs-declaration mismatches are mechanically catchable)

param([string]$Path = (Join-Path $PSScriptRoot '..\scripts\crimbo26_hell_gems.ash'))

$lines = Get-Content $Path
$braceDelta = 0
$parenDepth = 0
$anomalies = @()
$oneArgGroup = @()
$estReqResHits = @()
$maximizeSites = 0

for ($i = 0; $i -lt $lines.Count; $i++) {
    $line = $lines[$i]
    $inStr = $false
    $code = New-Object System.Text.StringBuilder
    for ($j = 0; $j -lt $line.Length; $j++) {
        $ch = $line[$j]
        if ($inStr) {
            if ($ch -eq '\') { $j++; continue }   # backslash escape: skip next char
            if ($ch -eq '"') { $inStr = $false }
            continue
        }
        if ($ch -eq '"') { $inStr = $true; continue }
        if ($ch -eq '/' -and ($j + 1) -lt $line.Length -and $line[$j + 1] -eq '/') { break }  # // comment
        [void]$code.Append($ch)
    }
    if ($inStr) { $anomalies += ('line ' + ($i + 1) + ': unterminated string literal') }
    $codeText = $code.ToString()
    foreach ($c2 in $codeText.ToCharArray()) {
        if ($c2 -eq '{') { $braceDelta++ }
        elseif ($c2 -eq '}') { $braceDelta-- }
        elseif ($c2 -eq '(') { $parenDepth++ }
        elseif ($c2 -eq ')') {
            $parenDepth--
            if ($parenDepth -lt 0) { $anomalies += ('line ' + ($i + 1) + ': paren depth went negative'); $parenDepth = 0 }
        }
    }
    if ($codeText -match 'group\(\s*[A-Za-z0-9_.]+\s*\)') { $oneArgGroup += ('line ' + ($i + 1)) }
    if ($codeText -match 'estReqRes\s*\*\s*2') { $estReqResHits += ('line ' + ($i + 1)) }
    $maximizeSites += ([regex]::Matches($codeText, 'maximize\s*\(')).Count
}

# 7. map value-type vs assigned literals (declaration regex captures the
#    VALUE type; every literal assignment to that map must agree with it)
$mapDecls = @{}
for ($i = 0; $i -lt $lines.Count; $i++) {
    $m = [regex]::Match($lines[$i], '^\s*(int|string|float|boolean|item|effect|loc|monster|player|skill|familiar)\[(int|string)\]\s+([A-Za-z_][A-Za-z0-9_]*)\s*;')
    if ($m.Success) { $mapDecls[$m.Groups[3].Value] = $m.Groups[1].Value }
}
$mapMismatch = @()
for ($i = 0; $i -lt $lines.Count; $i++) {
    foreach ($name in $mapDecls.Keys) {
        $vt = $mapDecls[$name]
        if ($lines[$i] -match ('(^|[^A-Za-z0-9_])' + [regex]::Escape($name) + '\s*\[[^\]]*\]\s*=\s*-?\d+\s*;')) {
            if ($vt -ne 'int' -and $vt -ne 'float') { $mapMismatch += ('line ' + ($i + 1) + ': ' + $name + ' is ' + $vt + '[] but gets an int literal') }
        }
        if ($lines[$i] -match ('(^|[^A-Za-z0-9_])' + [regex]::Escape($name) + '\s*\[[^\]]*\]\s*=\s*"')) {
            if ($vt -ne 'string') { $mapMismatch += ('line ' + ($i + 1) + ': ' + $name + ' is ' + $vt + '[] but gets a string literal') }
        }
    }
}

$fail = $false
function Report([string]$name, [bool]$ok, [string]$detail) {
    if ($ok) { Write-Output ('PASS  ' + $name + '  ' + $detail) }
    else { Write-Output ('FAIL  ' + $name + '  ' + $detail); $script:fail = $true }
}

Report 'brace delta (code-only)' ($braceDelta -eq 0) ('= ' + $braceDelta + ' (expect 0)')
Report 'paren depth at EOF' ($parenDepth -eq 0) ('= ' + $parenDepth + ' (expect 0)')
Report 'anomalies' ($anomalies.Count -eq 0) ($(if ($anomalies.Count -eq 0) { 'none' } else { $anomalies -join ' | ' }))
Report 'one-arg group(' ($oneArgGroup.Count -eq 0) ($(if ($oneArgGroup.Count -eq 0) { 'none' } else { $oneArgGroup -join ', ' }))
Report 'code-level estReqRes * 2' ($estReqResHits.Count -eq 0) ($(if ($estReqResHits.Count -eq 0) { 'none (comments excluded)' } else { $estReqResHits -join ', ' }))
Report 'maximize( sites' ($maximizeSites -eq 4) ('= ' + $maximizeSites + ' (expect 4)')
Report 'map value-type vs literals' ($mapMismatch.Count -eq 0) ($(if ($mapMismatch.Count -eq 0) { 'none' } else { $mapMismatch -join ' | ' }))

if ($fail) { Write-Output 'GATE FAILED - do not commit.'; exit 1 }
Write-Output 'GATE PASSED.'