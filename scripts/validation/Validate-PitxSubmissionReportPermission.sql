\set ON_ERROR_STOP on

BEGIN TRANSACTION READ ONLY;

DO $$
DECLARE
    active_roles text[];
BEGIN
    IF (SELECT count(*)
        FROM identity.permissions
        WHERE permission_code = 'pitx-submission-report.view'
          AND permission_name = 'View PITX submission report'
          AND permission_domain = 'reporting'
          AND permission_action = 'view'
          AND permission_status::text = 'ACTIVE'
          AND is_sensitive
          AND requires_audit) <> 1 THEN
        RAISE EXCEPTION 'Canonical PITX submission report permission is missing or has incorrect metadata.';
    END IF;

    SELECT array_agg(role.role_code::text ORDER BY role.role_code)
    INTO active_roles
    FROM identity.permissions permission
    JOIN identity.role_permissions binding
      ON binding.permission_id = permission.permission_id
    JOIN identity.roles role ON role.role_id = binding.role_id
    WHERE permission.permission_code = 'pitx-submission-report.view'
      AND binding.binding_status::text = 'ACTIVE'
      AND binding.revoked_at IS NULL
      AND binding.effective_from <= now()
      AND (binding.effective_to IS NULL OR binding.effective_to > now());

    IF active_roles IS DISTINCT FROM ARRAY['OPERATIONS_SUPERVISOR','SYSTEM_ADMINISTRATOR']::text[] THEN
        RAISE EXCEPTION 'PITX submission report permission active roles are %, expected the approved pair.', active_roles;
    END IF;

    IF EXISTS (
        SELECT role_id, permission_id
        FROM identity.role_permissions
        WHERE binding_status::text = 'ACTIVE'
        GROUP BY role_id, permission_id
        HAVING count(*) > 1
    ) THEN
        RAISE EXCEPTION 'Duplicate ACTIVE role-permission bindings exist.';
    END IF;

    IF EXISTS (
        SELECT 1
        FROM identity.user_role_scope_grants scope_grant
        JOIN identity.user_roles assignment
          ON assignment.user_role_id = scope_grant.user_role_id
        JOIN identity.roles role ON role.role_id = assignment.role_id
        WHERE scope_grant.grant_status::text IN ('PENDING','ACTIVE','SUSPENDED')
          AND ((role.role_code = 'SYSTEM_ADMINISTRATOR' AND scope_grant.scope_type::text <> 'GLOBAL')
            OR (role.role_code = 'OPERATIONS_SUPERVISOR' AND scope_grant.scope_type::text <> 'SITE'))
    ) THEN
        RAISE EXCEPTION 'PITX submission report roles have an invalid current scope assignment.';
    END IF;
END $$;

SELECT 'PITX_SUBMISSION_REPORT_PERMISSION_VALID' AS validation_result;

ROLLBACK;
