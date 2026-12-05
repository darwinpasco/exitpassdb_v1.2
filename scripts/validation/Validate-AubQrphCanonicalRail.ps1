[CmdletBinding()]
param([string]$RepoRoot)

$ErrorActionPreference = 'Stop'
if ([string]::IsNullOrWhiteSpace($RepoRoot)) {
    $RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
}

$referencePaths = @(
    (Join-Path $RepoRoot 'reference-data\ExitPass_Reference_Data_v1.2.sql'),
    (Join-Path $RepoRoot 'objects\reference-data\exitpass.reference-data-v1.2.sql'),
    (Join-Path $RepoRoot 'build\generated\exitpass-full-object.generated.sql')
)
$routinePaths = @(
    (Join-Path $RepoRoot 'objects\schemas\core\functions\core.create_or_reuse_payment_attempt.sql'),
    (Join-Path $RepoRoot 'build\generated\exitpass-full-object.generated.sql')
)
$migrationPath = Join-Path $RepoRoot 'migrations\20261205120000_aub_qrph_canonical_rail.sql'
$atlasSumPath = Join-Path $RepoRoot 'migrations\atlas.sum'
$upgradeBeforePath = Join-Path $RepoRoot 'scripts\validation\fixtures\AubQrphCanonicalRailUpgrade.Before.sql'
$upgradeAfterPath = Join-Path $RepoRoot 'scripts\validation\fixtures\AubQrphCanonicalRailUpgrade.After.sql'

foreach ($path in $referencePaths + $routinePaths + @($migrationPath, $atlasSumPath, $upgradeBeforePath, $upgradeAfterPath)) {
    if (-not (Test-Path -LiteralPath $path)) {
        throw "Missing canonical AUB QRPh artifact: $path"
    }
}

foreach ($path in $referencePaths) {
    $content = Get-Content -LiteralPath $path -Raw
    if ($content -notmatch "'AUB_QRPH','AUB QRPh','AUB','QRPH','PHP'") {
        throw "Canonical AUB_QRPH reference row is missing from $path"
    }
    if ($content.Contains("'AUB_QRPH_DEV'")) {
        throw "Active reference data still contains AUB_QRPH_DEV in $path"
    }
    if ($content.Contains('payment-rail/aub/qrph/dev')) {
        throw "Active reference data still contains an environment-suffixed AUB rail configuration in $path"
    }
}

foreach ($path in $routinePaths) {
    $content = Get-Content -LiteralPath $path -Raw
    foreach ($required in @(
        "upper(btrim(p_payment_provider_code)) = 'AUB_QRPH'",
        "pr.rail_code = 'AUB_QRPH'",
        "pr.provider_code = 'AUB'",
        "pr.rail_type = 'QRPH'",
        "upper(btrim(p_payment_provider_code)) IS DISTINCT FROM 'AUB_QRPH'",
        "'PAYMENT_RAIL_NOT_FOUND'::text"
    )) {
        if (-not $content.Contains($required)) {
            throw "Exact AUB_QRPH lookup marker '$required' is missing from $path"
        }
    }
    if ($content -match "(?i)AUB_QRPH[_%].*(LIKE|SIMILAR|~)|(?:LIKE|SIMILAR|~).*AUB_QRPH[_%]") {
        throw "Wildcard AUB QRPh lookup remains in $path"
    }
}

$migration = Get-Content -LiteralPath $migrationPath -Raw
foreach ($required in @(
    "WHERE rail_code = 'AUB_QRPH_DEV'",
    "SET rail_code = 'AUB_QRPH'",
    'v_legacy_id IS NOT NULL AND v_canonical_id IS NOT NULL',
    'AUB_QRPH_DEV payment_rail_id=% and AUB_QRPH payment_rail_id=%',
    "v_legacy_currency IS DISTINCT FROM 'PHP'",
    "v_canonical_currency IS DISTINCT FROM 'PHP'",
    'row_version = row_version + 1',
    'CREATE OR REPLACE FUNCTION core.create_or_reuse_payment_attempt(',
    "upper(btrim(p_payment_provider_code)) = 'AUB_QRPH'",
    "pr.rail_code = 'AUB_QRPH'",
    "pr.provider_code = 'AUB'",
    "pr.rail_type = 'QRPH'",
    "upper(btrim(p_payment_provider_code)) IS DISTINCT FROM 'AUB_QRPH'",
    "'PAYMENT_RAIL_NOT_FOUND'::text"
)) {
    if (-not $migration.Contains($required)) {
        throw "Legacy upgrade marker '$required' is missing from $migrationPath"
    }
}
if ($migration -match '(?im)^\s*INSERT\s+INTO\s+payments\.payment_rails') {
    throw 'Legacy upgrade must rename the existing rail in place, not insert a replacement rail.'
}
if ($migration -match "(?is)upper\(btrim\(p_payment_provider_code\)\)\s*=\s*'AUB_QRPH'.*?IF\s+v_payment_rail_id\s+IS\s+NULL\s+THEN\s+SELECT\s+pr\.payment_rail_id") {
    throw 'The upgraded canonical AUB resolver must fail closed instead of falling back to an unrelated active rail.'
}

$atlasSum = Get-Content -LiteralPath $atlasSumPath -Raw
if (-not $atlasSum.Contains('20261205120000_aub_qrph_canonical_rail.sql')) {
    throw 'Atlas checksum manifest does not include the canonical AUB QRPh migration.'
}

$upgradeBefore = Get-Content -LiteralPath $upgradeBeforePath -Raw
$upgradeAfter = Get-Content -LiteralPath $upgradeAfterPath -Raw
foreach ($required in @(
    "WHERE rail_code = 'AUB_QRPH_DEV'",
    "'pr44-legacy-reference'",
    'pre_upgrade_row_version'
)) {
    if (-not $upgradeBefore.Contains($required)) {
        throw "Pre-upgrade fixture marker '$required' is missing from $upgradeBeforePath"
    }
}
foreach ($required in @(
    "pr.rail_code = 'AUB_QRPH'",
    'v_expected.pre_upgrade_row_version + 1',
    "v_result.outcome_code IS DISTINCT FROM 'PAYMENT_RAIL_NOT_FOUND'",
    "provider_code = 'PAYMONGO'",
    "'pr44-inactive-aub'",
    "'pr44-expired-aub'",
    "'pr44-missing-aub'"
)) {
    if (-not $upgradeAfter.Contains($required)) {
        throw "Post-upgrade fixture marker '$required' is missing from $upgradeAfterPath"
    }
}

Write-Host 'Canonical AUB QRPh database source validation passed.'
Write-Host 'Reference identity=AUB_QRPH/AUB/QRPH; legacy upgrade=in-place/conflict-safe/routine-complete; exact lookup=fail-closed.'
