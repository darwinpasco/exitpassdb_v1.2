[CmdletBinding()]
param([string]$RepoRoot)

$ErrorActionPreference = 'Stop'
if ([string]::IsNullOrWhiteSpace($RepoRoot)) {
    $RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
}

$sourcePath = Join-Path $RepoRoot 'objects\reference-data\identity.v13-management-platform-role-permission-bundles.sql'
$migrationPath = Join-Path $RepoRoot 'migrations\20261215120000_pitx_submission_report_permission.sql'
$validatorPath = Join-Path $RepoRoot 'scripts\validation\Validate-PitxSubmissionReportPermission.sql'
$atlasSumPath = Join-Path $RepoRoot 'migrations\atlas.sum'
$beforeFixturePath = Join-Path $RepoRoot 'scripts\validation\fixtures\PitxSubmissionReportPermissionUpgrade.Before.sql'
$retainedApplicationFixturePath = Join-Path $RepoRoot 'scripts\validation\fixtures\PitxSubmissionReportPermissionUpgrade.RetainedApplication.sql'
$afterFirstFixturePath = Join-Path $RepoRoot 'scripts\validation\fixtures\PitxSubmissionReportPermissionUpgrade.AfterFirst.sql'
$afterReplayFixturePath = Join-Path $RepoRoot 'scripts\validation\fixtures\PitxSubmissionReportPermissionUpgrade.AfterReplay.sql'
$permissionIdentityConflictPath = Join-Path $RepoRoot 'scripts\validation\fixtures\PitxSubmissionReportPermissionConflict.PermissionIdentity.sql'
$bindingIdentityConflictPath = Join-Path $RepoRoot 'scripts\validation\fixtures\PitxSubmissionReportPermissionConflict.BindingIdentity.sql'
$bindingLifecycleConflictPath = Join-Path $RepoRoot 'scripts\validation\fixtures\PitxSubmissionReportPermissionConflict.BindingLifecycle.sql'
$unauthorizedRoleConflictPath = Join-Path $RepoRoot 'scripts\validation\fixtures\PitxSubmissionReportPermissionConflict.UnauthorizedActiveRole.sql'
$fixturePaths = @(
    $beforeFixturePath,
    $retainedApplicationFixturePath,
    $afterFirstFixturePath,
    $afterReplayFixturePath,
    $permissionIdentityConflictPath,
    $bindingIdentityConflictPath,
    $bindingLifecycleConflictPath,
    $unauthorizedRoleConflictPath)
$generatedPaths = @(
    (Join-Path $RepoRoot 'build\generated\exitpass-full-object.generated.sql'),
    (Join-Path $RepoRoot 'build\generated\v13-central-pms-alignment.generated.sql'))

foreach ($path in @($sourcePath,$migrationPath,$validatorPath,$atlasSumPath) + $generatedPaths + $fixturePaths) {
    if (-not (Test-Path -LiteralPath $path)) {
        throw "Missing PITX submission report database artifact: $path"
    }
}

$permissionRow = "('pitx-submission-report.view','View PITX submission report','Read the governed PITX submission report within the caller''s authorized Site scope.','reporting','view',true,true)"
$approvedBindings = @(
    "('SYSTEM_ADMINISTRATOR','pitx-submission-report.view')",
    "('OPERATIONS_SUPERVISOR','pitx-submission-report.view')")
$forbiddenRoles = @(
    'SITE_OPERATOR','PARKING_ATTENDANT','APT_CASHIER_OPERATOR',
    'FINANCE_RECONCILIATION_ANALYST','COMPLIANCE_POLICY_ADMINISTRATOR','EXECUTIVE_MANAGEMENT')

foreach ($path in @($sourcePath) + $generatedPaths) {
    $content = Get-Content -LiteralPath $path -Raw
    if (-not $content.Contains($permissionRow)) {
        throw "Canonical PITX submission report permission metadata is missing from $path"
    }
    foreach ($binding in $approvedBindings) {
        if (-not $content.Contains($binding)) {
            throw "Approved PITX submission report binding $binding is missing from $path"
        }
    }
    foreach ($roleCode in $forbiddenRoles) {
        if ($content.Contains("('$roleCode','pitx-submission-report.view')")) {
            throw "Forbidden PITX submission report binding for $roleCode exists in $path"
        }
    }
}

$migration = Get-Content -LiteralPath $migrationPath -Raw
foreach ($required in @(
    "('SYSTEM_ADMINISTRATOR')",
    "('OPERATIONS_SUPERVISOR')",
    "'pitx-submission-report.view'",
    "'PITX_SUBMISSION_REPORT_VIEW'",
    'PITX submission report permission has an unauthorized active role binding.',
    'Duplicate ACTIVE role-permission bindings exist.')) {
    if (-not $migration.Contains($required)) {
        throw "Forward PITX submission report migration is missing '$required'."
    }
}
if ($migration -match '(?i)INSERT\s+INTO\s+identity\.user_role_scope_grants|UPDATE\s+identity\.user_role_scope_grants|DELETE\s+FROM\s+identity\.user_role_scope_grants') {
    throw 'PITX submission report migration must not alter role scope grants.'
}

$atlasSum = Get-Content -LiteralPath $atlasSumPath -Raw
if (-not $atlasSum.Contains('20261215120000_pitx_submission_report_permission.sql')) {
    throw 'Atlas checksum manifest does not include the PITX submission report permission migration.'
}

$beforeFixture = Get-Content -LiteralPath $beforeFixturePath -Raw
$retainedApplicationFixture = Get-Content -LiteralPath $retainedApplicationFixturePath -Raw
$afterFirstFixture = Get-Content -LiteralPath $afterFirstFixturePath -Raw
$afterReplayFixture = Get-Content -LiteralPath $afterReplayFixturePath -Raw
foreach ($required in @(
    'system_administrator_permission_count',
    'operations_supervisor_permission_count',
    'user_role_count',
    'user_role_digest',
    'unrelated_permission_digest',
    'unrelated_role_permission_digest',
    'PITX_REPORT_PERMISSION_UPGRADE_VALIDATION',
    'scope_grant_digest')) {
    if (-not $beforeFixture.Contains($required)) {
        throw "Pre-upgrade fixture is missing '$required'."
    }
}

$conflictMarkers = @(
    @{ Path = $permissionIdentityConflictPath; Marker = 'SET permission_id = gen_random_uuid()' },
    @{ Path = $bindingIdentityConflictPath; Marker = 'SET role_permission_id = gen_random_uuid()' },
    @{ Path = $bindingLifecycleConflictPath; Marker = "SET binding_status = 'REVOKED'" },
    @{ Path = $unauthorizedRoleConflictPath; Marker = "'SITE_OPERATOR'" })
foreach ($fixture in $conflictMarkers) {
    if (-not (Get-Content -LiteralPath $fixture.Path -Raw).Contains($fixture.Marker)) {
        throw "Conflict fixture is missing '$($fixture.Marker)'."
    }
}
foreach ($required in @(
    'ACCEPTED_APPLICATION_RECONCILED',
    'PITX_REPORT_UPGRADE_RETAINED_APPLICATION_PROFILE',
    'cash-custody-movements.acknowledge',
    'cash-custody-movements.correct',
    'cash-custody-movements.read',
    'fiscal-reporting.z.generate',
    'exact approved 30-permission baseline')) {
    if (-not $retainedApplicationFixture.Contains($required)) {
        throw "Retained application profile fixture is missing '$required'."
    }
}

foreach ($required in @(
    'permission_row_version',
    'system_administrator_binding_row_version',
    'operations_supervisor_binding_row_version')) {
    if (-not $afterFirstFixture.Contains($required) -or -not $afterReplayFixture.Contains($required)) {
        throw "Idempotency fixtures are missing '$required'."
    }
}
foreach ($required in @(
    'system_administrator_permission_count + 1',
    'operations_supervisor_permission_count + 1',
    'CANONICAL_DATABASE: SYSTEM_ADMINISTRATOR=43, OPERATIONS_SUPERVISOR=21',
    'ACCEPTED_APPLICATION_RECONCILED: SYSTEM_ADMINISTRATOR=43, OPERATIONS_SUPERVISOR=31',
    'Forward permission upgrade changed users.',
    'Forward permission upgrade changed user-role assignments.',
    'Forward permission upgrade changed role scope grants.',
    'Forward permission upgrade changed unrelated permissions.',
    'Forward permission upgrade changed unrelated role permissions.',
    'PITX_SUBMISSION_REPORT_PERMISSION_UPGRADE_VALID')) {
    if (-not $afterReplayFixture.Contains($required)) {
        throw "Replay fixture is missing '$required'."
    }
}

foreach ($required in @(
    'CANONICAL_DATABASE=42/20->43/21',
    'ACCEPTED_APPLICATION_RECONCILED=42/30->43/31',
    'First upgrade changed a retained user, assignment, scope, or unrelated permission binding.',
    'First upgrade did not preserve all three populated fixture scopes.')) {
    if (-not $afterFirstFixture.Contains($required)) {
        throw "First-apply fixture is missing '$required'."
    }
}

Write-Host 'Canonical PITX submission report permission source validation passed.'
Write-Host 'Permission=pitx-submission-report.view; roles=SYSTEM_ADMINISTRATOR,OPERATIONS_SUPERVISOR; scopes unchanged.'
