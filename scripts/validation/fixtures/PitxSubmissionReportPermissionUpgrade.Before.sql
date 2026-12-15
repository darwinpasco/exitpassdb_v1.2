\set ON_ERROR_STOP on

BEGIN;

CREATE TABLE public.pitx_submission_report_permission_expectation (
    profile_name text NOT NULL,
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

-- Exercise the retained canonical database population produced by the
-- generated object apply order. Application-owned RBAC reconciliation patches
-- are not part of that build contract and are intentionally not synthesized
-- here merely to reach a different documented count.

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
             AND binding.binding_status::text = 'ACTIVE') <> 20 THEN
        RAISE EXCEPTION 'PITX report permission upgrade fixture did not establish the canonical 42/20 pre-change population.';
    END IF;
END $$;

INSERT INTO public.pitx_submission_report_permission_expectation (
    profile_name,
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
    'CANONICAL_DATABASE',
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
