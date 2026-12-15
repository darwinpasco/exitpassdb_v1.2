\set ON_ERROR_STOP on

BEGIN;

CREATE TABLE public.pitx_submission_report_permission_expectation (
    system_administrator_permission_count bigint NOT NULL,
    operations_supervisor_permission_count bigint NOT NULL,
    user_count bigint NOT NULL,
    user_digest text NOT NULL,
    user_role_count bigint NOT NULL,
    user_role_digest text NOT NULL,
    scope_grant_count bigint NOT NULL,
    scope_grant_digest text NOT NULL,
    unrelated_permission_count bigint NOT NULL,
    unrelated_permission_digest text NOT NULL,
    unrelated_role_permission_count bigint NOT NULL,
    unrelated_role_permission_digest text NOT NULL,
    permission_id uuid NULL,
    system_administrator_binding_id uuid NULL,
    operations_supervisor_binding_id uuid NULL,
    permission_row_version bigint NULL,
    system_administrator_binding_row_version bigint NULL,
    operations_supervisor_binding_row_version bigint NULL
);

DELETE FROM identity.role_permissions binding
USING identity.permissions permission
WHERE binding.permission_id = permission.permission_id
  AND permission.permission_code = 'pitx-submission-report.view';

DELETE FROM identity.permissions
WHERE permission_code = 'pitx-submission-report.view';

-- Model the accepted application compatibility population without broadening
-- the canonical bundle or the migration under test. These ten bindings are
-- already required by the application reconciliation contract and must be
-- preserved as unrelated data when PITX report read authority is added.
INSERT INTO identity.permissions (
    permission_id, permission_code, permission_name, permission_description,
    permission_domain, permission_action, permission_status, is_sensitive,
    requires_audit, created_by_service_identity_id, updated_by_service_identity_id)
VALUES
    ('21512000-0000-4000-8000-000000000051', 'cash-custody-movements.acknowledge',
     'Acknowledge cash custody movements', 'Existing application compatibility permission fixture.',
     'cash-custody-movements', 'acknowledge', 'ACTIVE', true, true,
     '1f2ffdfb-c4a9-5a00-a656-9f3a132b1978', '1f2ffdfb-c4a9-5a00-a656-9f3a132b1978'),
    ('21512000-0000-4000-8000-000000000052', 'cash-custody-movements.correct',
     'Correct cash custody movements', 'Existing application compatibility permission fixture.',
     'cash-custody-movements', 'correct', 'ACTIVE', true, true,
     '1f2ffdfb-c4a9-5a00-a656-9f3a132b1978', '1f2ffdfb-c4a9-5a00-a656-9f3a132b1978'),
    ('21512000-0000-4000-8000-000000000053', 'cash-custody-movements.read',
     'Read cash custody movements', 'Existing application compatibility permission fixture.',
     'cash-custody-movements', 'read', 'ACTIVE', true, true,
     '1f2ffdfb-c4a9-5a00-a656-9f3a132b1978', '1f2ffdfb-c4a9-5a00-a656-9f3a132b1978');

INSERT INTO identity.role_permissions (
    role_permission_id, role_id, permission_id, binding_status,
    binding_reason_code, assigned_by_service_identity_id, effective_from,
    created_by_service_identity_id, updated_by_service_identity_id)
SELECT fixture.role_permission_id, role.role_id, permission.permission_id, 'ACTIVE',
       'PITX_REPORT_UPGRADE_EXISTING_APPLICATION_POPULATION',
       '1f2ffdfb-c4a9-5a00-a656-9f3a132b1978', '2026-01-01T00:00:00Z',
       '1f2ffdfb-c4a9-5a00-a656-9f3a132b1978', '1f2ffdfb-c4a9-5a00-a656-9f3a132b1978'
FROM (VALUES
    ('21512000-0000-4000-8000-000000000031'::uuid, 'apt.access'),
    ('21512000-0000-4000-8000-000000000032'::uuid, 'cash-custody-movements.acknowledge'),
    ('21512000-0000-4000-8000-000000000033'::uuid, 'cash-custody-movements.correct'),
    ('21512000-0000-4000-8000-000000000034'::uuid, 'cash-custody-movements.read'),
    ('21512000-0000-4000-8000-000000000035'::uuid, 'fiscal-reporting.ej.export'),
    ('21512000-0000-4000-8000-000000000036'::uuid, 'fiscal-reporting.ej.read'),
    ('21512000-0000-4000-8000-000000000037'::uuid, 'fiscal-reporting.x.generate'),
    ('21512000-0000-4000-8000-000000000038'::uuid, 'fiscal-reporting.x.read'),
    ('21512000-0000-4000-8000-000000000039'::uuid, 'fiscal-reporting.z.generate'),
    ('21512000-0000-4000-8000-000000000040'::uuid, 'fiscal-reporting.z.read')
) fixture(role_permission_id, permission_code)
JOIN identity.roles role ON role.role_code = 'OPERATIONS_SUPERVISOR'
JOIN identity.permissions permission ON permission.permission_code = fixture.permission_code;

INSERT INTO identity.users (
    user_id, username, display_name, user_type, user_status, effective_from,
    created_by_service_identity_id, updated_by_service_identity_id)
VALUES
    ('21512000-0000-4000-8000-000000000001', 'pitx-report-upgrade-system-admin',
     'PITX Report Upgrade System Administrator', 'INTERNAL_ADMIN', 'ACTIVE', now() - interval '1 minute',
     '1f2ffdfb-c4a9-5a00-a656-9f3a132b1978', '1f2ffdfb-c4a9-5a00-a656-9f3a132b1978'),
    ('21512000-0000-4000-8000-000000000002', 'pitx-report-upgrade-operations-supervisor',
     'PITX Report Upgrade Operations Supervisor', 'OPERATIONS_USER', 'ACTIVE', now() - interval '1 minute',
     '1f2ffdfb-c4a9-5a00-a656-9f3a132b1978', '1f2ffdfb-c4a9-5a00-a656-9f3a132b1978'),
    ('21512000-0000-4000-8000-000000000003', 'pitx-report-upgrade-unrelated-site-operator',
     'PITX Report Upgrade Unrelated Site Operator', 'SITE_OPERATOR', 'ACTIVE', now() - interval '1 minute',
     '1f2ffdfb-c4a9-5a00-a656-9f3a132b1978', '1f2ffdfb-c4a9-5a00-a656-9f3a132b1978');

INSERT INTO identity.user_roles (
    user_role_id, user_id, role_id, assignment_status, assignment_reason_code,
    assigned_by_service_identity_id, effective_from,
    created_by_service_identity_id, updated_by_service_identity_id)
SELECT fixture.user_role_id, fixture.user_id, role.role_id, 'ACTIVE',
       'PITX_REPORT_PERMISSION_UPGRADE_VALIDATION',
       '1f2ffdfb-c4a9-5a00-a656-9f3a132b1978', now() - interval '1 minute',
       '1f2ffdfb-c4a9-5a00-a656-9f3a132b1978', '1f2ffdfb-c4a9-5a00-a656-9f3a132b1978'
FROM (VALUES
    ('21512000-0000-4000-8000-000000000011'::uuid, '21512000-0000-4000-8000-000000000001'::uuid, 'SYSTEM_ADMINISTRATOR'),
    ('21512000-0000-4000-8000-000000000012'::uuid, '21512000-0000-4000-8000-000000000002'::uuid, 'OPERATIONS_SUPERVISOR'),
    ('21512000-0000-4000-8000-000000000013'::uuid, '21512000-0000-4000-8000-000000000003'::uuid, 'SITE_OPERATOR')
) fixture(user_role_id, user_id, role_code)
JOIN identity.roles role ON role.role_code = fixture.role_code;

INSERT INTO identity.user_role_scope_grants (
    user_role_scope_grant_id, user_role_id, scope_type, site_id, grant_status,
    grant_reason_code, effective_from, granted_by_service_identity_id,
    created_by_service_identity_id, updated_by_service_identity_id)
VALUES (
    '21512000-0000-4000-8000-000000000021',
    '21512000-0000-4000-8000-000000000011', 'GLOBAL', NULL, 'ACTIVE',
    'PITX_REPORT_PERMISSION_UPGRADE_VALIDATION', now() - interval '1 minute',
    '1f2ffdfb-c4a9-5a00-a656-9f3a132b1978',
    '1f2ffdfb-c4a9-5a00-a656-9f3a132b1978', '1f2ffdfb-c4a9-5a00-a656-9f3a132b1978');

INSERT INTO identity.user_role_scope_grants (
    user_role_scope_grant_id, user_role_id, scope_type, site_id, grant_status,
    grant_reason_code, effective_from, granted_by_service_identity_id,
    created_by_service_identity_id, updated_by_service_identity_id)
SELECT fixture.scope_grant_id, fixture.user_role_id, 'SITE', site.site_id, 'ACTIVE',
       'PITX_REPORT_PERMISSION_UPGRADE_VALIDATION', now() - interval '1 minute',
       '1f2ffdfb-c4a9-5a00-a656-9f3a132b1978',
       '1f2ffdfb-c4a9-5a00-a656-9f3a132b1978', '1f2ffdfb-c4a9-5a00-a656-9f3a132b1978'
FROM (VALUES
    ('21512000-0000-4000-8000-000000000022'::uuid, '21512000-0000-4000-8000-000000000012'::uuid),
    ('21512000-0000-4000-8000-000000000023'::uuid, '21512000-0000-4000-8000-000000000013'::uuid)
) fixture(scope_grant_id, user_role_id)
CROSS JOIN LATERAL (
    SELECT site_id
    FROM sites.sites
    WHERE site_status::text = 'ACTIVE'
    ORDER BY site_id
    LIMIT 1
) site;

DO $$
BEGIN
    IF (SELECT count(*) FROM identity.user_roles
        WHERE user_role_id IN (
            '21512000-0000-4000-8000-000000000011',
            '21512000-0000-4000-8000-000000000012',
            '21512000-0000-4000-8000-000000000013')) <> 3
       OR (SELECT count(*) FROM identity.user_role_scope_grants
           WHERE user_role_scope_grant_id IN (
               '21512000-0000-4000-8000-000000000021',
               '21512000-0000-4000-8000-000000000022',
               '21512000-0000-4000-8000-000000000023')) <> 3 THEN
        RAISE EXCEPTION 'PITX report permission upgrade fixture did not establish non-empty role assignments and scopes.';
    END IF;

    IF (SELECT count(*)
        FROM identity.role_permissions binding
        JOIN identity.roles role ON role.role_id = binding.role_id
        WHERE role.role_code = 'SYSTEM_ADMINISTRATOR'
          AND binding.binding_status::text = 'ACTIVE') <> 42
       OR (SELECT count(*)
           FROM identity.role_permissions binding
           JOIN identity.roles role ON role.role_id = binding.role_id
           WHERE role.role_code = 'OPERATIONS_SUPERVISOR'
             AND binding.binding_status::text = 'ACTIVE') <> 30
       OR (SELECT count(*) FROM identity.role_permissions
           WHERE binding_reason_code = 'PITX_REPORT_UPGRADE_EXISTING_APPLICATION_POPULATION'
             AND binding_status::text = 'ACTIVE') <> 10 THEN
        RAISE EXCEPTION 'PITX report permission upgrade fixture did not establish the accepted 42/30 pre-change population.';
    END IF;
END $$;

INSERT INTO public.pitx_submission_report_permission_expectation (
    system_administrator_permission_count,
    operations_supervisor_permission_count,
    user_count,
    user_digest,
    user_role_count,
    user_role_digest,
    scope_grant_count,
    scope_grant_digest,
    unrelated_permission_count,
    unrelated_permission_digest,
    unrelated_role_permission_count,
    unrelated_role_permission_digest)
SELECT
    count(*) FILTER (WHERE role.role_code = 'SYSTEM_ADMINISTRATOR'),
    count(*) FILTER (WHERE role.role_code = 'OPERATIONS_SUPERVISOR'),
    (SELECT count(*) FROM identity.users),
    COALESCE((
        SELECT md5(string_agg(row_to_json(human_user)::text, '|' ORDER BY human_user.user_id))
        FROM identity.users human_user), md5('')),
    (SELECT count(*) FROM identity.user_roles),
    COALESCE((
        SELECT md5(string_agg(row_to_json(assignment)::text, '|' ORDER BY assignment.user_role_id))
        FROM identity.user_roles assignment), md5('')),
    (SELECT count(*) FROM identity.user_role_scope_grants),
    COALESCE((
        SELECT md5(string_agg(
            row_to_json(scope_grant)::text,
            '|' ORDER BY scope_grant.user_role_scope_grant_id))
        FROM identity.user_role_scope_grants scope_grant), md5('')),
    (SELECT count(*)
     FROM identity.permissions permission
     WHERE permission.permission_code <> 'pitx-submission-report.view'),
    COALESCE((
        SELECT md5(string_agg(row_to_json(permission)::text, '|' ORDER BY permission.permission_id))
        FROM identity.permissions permission
        WHERE permission.permission_code <> 'pitx-submission-report.view'), md5('')),
    (SELECT count(*)
     FROM identity.role_permissions binding
     JOIN identity.permissions permission ON permission.permission_id = binding.permission_id
     WHERE permission.permission_code <> 'pitx-submission-report.view'),
    COALESCE((
        SELECT md5(string_agg(row_to_json(binding)::text, '|' ORDER BY binding.role_permission_id))
        FROM identity.role_permissions binding
        JOIN identity.permissions permission ON permission.permission_id = binding.permission_id
        WHERE permission.permission_code <> 'pitx-submission-report.view'), md5(''))
FROM identity.roles role
JOIN identity.role_permissions binding ON binding.role_id = role.role_id
WHERE binding.binding_status::text = 'ACTIVE'
  AND role.role_code IN ('SYSTEM_ADMINISTRATOR','OPERATIONS_SUPERVISOR');

COMMIT;
