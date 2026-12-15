\set ON_ERROR_STOP on

BEGIN;

CREATE TABLE public.pitx_submission_report_permission_expectation (
    system_administrator_permission_count bigint NOT NULL,
    operations_supervisor_permission_count bigint NOT NULL,
    scope_grant_count bigint NOT NULL,
    scope_grant_digest text NOT NULL,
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

INSERT INTO public.pitx_submission_report_permission_expectation (
    system_administrator_permission_count,
    operations_supervisor_permission_count,
    scope_grant_count,
    scope_grant_digest)
SELECT
    count(*) FILTER (WHERE role.role_code = 'SYSTEM_ADMINISTRATOR'),
    count(*) FILTER (WHERE role.role_code = 'OPERATIONS_SUPERVISOR'),
    (SELECT count(*) FROM identity.user_role_scope_grants),
    COALESCE((
        SELECT md5(string_agg(
            scope_grant.user_role_scope_grant_id::text || ':' ||
            scope_grant.user_role_id::text || ':' ||
            scope_grant.scope_type::text || ':' ||
            COALESCE(scope_grant.site_group_id::text,'') || ':' ||
            COALESCE(scope_grant.site_id::text,'') || ':' ||
            scope_grant.grant_status::text,
            '|' ORDER BY scope_grant.user_role_scope_grant_id))
        FROM identity.user_role_scope_grants scope_grant), md5(''))
FROM identity.roles role
JOIN identity.role_permissions binding ON binding.role_id = role.role_id
WHERE binding.binding_status::text = 'ACTIVE'
  AND role.role_code IN ('SYSTEM_ADMINISTRATOR','OPERATIONS_SUPERVISOR');

COMMIT;
