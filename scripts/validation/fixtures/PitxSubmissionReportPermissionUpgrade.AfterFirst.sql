\set ON_ERROR_STOP on

UPDATE public.pitx_submission_report_permission_expectation expectation
SET permission_id = permission.permission_id,
    permission_row_version = permission.row_version,
    system_administrator_binding_id = system_binding.role_permission_id,
    system_administrator_binding_row_version = system_binding.row_version,
    operations_supervisor_binding_id = operations_binding.role_permission_id,
    operations_supervisor_binding_row_version = operations_binding.row_version
FROM identity.permissions permission,
     identity.roles system_role,
     identity.role_permissions system_binding,
     identity.roles operations_role,
     identity.role_permissions operations_binding
WHERE permission.permission_code = 'pitx-submission-report.view'
  AND system_role.role_code = 'SYSTEM_ADMINISTRATOR'
  AND system_binding.role_id = system_role.role_id
  AND system_binding.permission_id = permission.permission_id
  AND system_binding.binding_status::text = 'ACTIVE'
  AND operations_role.role_code = 'OPERATIONS_SUPERVISOR'
  AND operations_binding.role_id = operations_role.role_id
  AND operations_binding.permission_id = permission.permission_id
  AND operations_binding.binding_status::text = 'ACTIVE';

DO $$
BEGIN
    IF EXISTS (
        SELECT 1 FROM public.pitx_submission_report_permission_expectation
        WHERE permission_id IS NULL
           OR system_administrator_binding_id IS NULL
           OR operations_supervisor_binding_id IS NULL
    ) THEN
        RAISE EXCEPTION 'First PITX submission report permission upgrade did not establish the expected identities.';
    END IF;
END $$;

DO $$
DECLARE
    expected public.pitx_submission_report_permission_expectation%ROWTYPE;
    actual_user_digest text;
    actual_user_role_digest text;
    actual_scope_digest text;
    actual_unrelated_permission_digest text;
    actual_unrelated_role_permission_digest text;
BEGIN
    SELECT * INTO STRICT expected
    FROM public.pitx_submission_report_permission_expectation;

    IF expected.system_administrator_permission_count <> 42
       OR NOT (
           (expected.profile_name = 'CANONICAL_DATABASE'
            AND expected.operations_supervisor_permission_count = 20)
           OR
           (expected.profile_name = 'ACCEPTED_APPLICATION_RECONCILED'
            AND expected.operations_supervisor_permission_count = 30))
       OR (SELECT count(*)
           FROM identity.role_permissions binding
           JOIN identity.roles role ON role.role_id = binding.role_id
           WHERE role.role_code = 'SYSTEM_ADMINISTRATOR'
              AND binding.binding_status::text = 'ACTIVE')
          <> expected.system_administrator_permission_count + 1
       OR (SELECT count(*)
           FROM identity.role_permissions binding
           JOIN identity.roles role ON role.role_id = binding.role_id
           WHERE role.role_code = 'OPERATIONS_SUPERVISOR'
              AND binding.binding_status::text = 'ACTIVE')
          <> expected.operations_supervisor_permission_count + 1 THEN
        RAISE EXCEPTION 'First upgrade did not produce the expected +1 transition for profile % (SYSTEM_ADMINISTRATOR %, OPERATIONS_SUPERVISOR %).',
            expected.profile_name,
            expected.system_administrator_permission_count,
            expected.operations_supervisor_permission_count;
    END IF;

    -- Expected transitions:
    -- CANONICAL_DATABASE=42/20->43/21
    -- ACCEPTED_APPLICATION_RECONCILED=42/30->43/31

    SELECT COALESCE(md5(string_agg(row_to_json(human_user)::text,
        '|' ORDER BY human_user.user_id)), md5(''))
    INTO actual_user_digest
    FROM identity.users human_user;

    SELECT COALESCE(md5(string_agg(row_to_json(assignment)::text,
        '|' ORDER BY assignment.user_role_id)), md5(''))
    INTO actual_user_role_digest
    FROM identity.user_roles assignment;

    SELECT COALESCE(md5(string_agg(row_to_json(scope_grant)::text,
        '|' ORDER BY scope_grant.user_role_scope_grant_id)), md5(''))
    INTO actual_scope_digest
    FROM identity.user_role_scope_grants scope_grant;

    SELECT COALESCE(md5(string_agg(row_to_json(binding)::text,
        '|' ORDER BY binding.role_permission_id)), md5(''))
    INTO actual_unrelated_role_permission_digest
    FROM identity.role_permissions binding
    JOIN identity.permissions permission ON permission.permission_id = binding.permission_id
    WHERE permission.permission_code <> 'pitx-submission-report.view';

    SELECT COALESCE(md5(string_agg(row_to_json(permission)::text,
        '|' ORDER BY permission.permission_id)), md5(''))
    INTO actual_unrelated_permission_digest
    FROM identity.permissions permission
    WHERE permission.permission_code <> 'pitx-submission-report.view';

    IF (SELECT count(*) FROM identity.users) <> expected.user_count
       OR actual_user_digest IS DISTINCT FROM expected.user_digest
       OR (SELECT count(*) FROM identity.user_roles) <> expected.user_role_count
       OR actual_user_role_digest IS DISTINCT FROM expected.user_role_digest
       OR (SELECT count(*) FROM identity.user_role_scope_grants) <> expected.scope_grant_count
       OR actual_scope_digest IS DISTINCT FROM expected.scope_grant_digest
       OR (SELECT count(*) FROM identity.permissions permission
           WHERE permission.permission_code <> 'pitx-submission-report.view')
          <> expected.unrelated_permission_count
       OR actual_unrelated_permission_digest IS DISTINCT FROM expected.unrelated_permission_digest
       OR (SELECT count(*)
           FROM identity.role_permissions binding
           JOIN identity.permissions permission ON permission.permission_id = binding.permission_id
           WHERE permission.permission_code <> 'pitx-submission-report.view')
          <> expected.unrelated_role_permission_count
       OR actual_unrelated_role_permission_digest IS DISTINCT FROM expected.unrelated_role_permission_digest THEN
        RAISE EXCEPTION 'First upgrade changed a retained user, assignment, scope, or unrelated permission binding.';
    END IF;

    IF (SELECT count(*)
        FROM identity.user_role_scope_grants scope_grant
        JOIN identity.user_roles assignment ON assignment.user_role_id = scope_grant.user_role_id
        JOIN identity.roles role ON role.role_id = assignment.role_id
        WHERE (scope_grant.user_role_scope_grant_id = '21512000-0000-4000-8000-000000000021'
               AND role.role_code = 'SYSTEM_ADMINISTRATOR'
               AND scope_grant.scope_type::text = 'GLOBAL'
               AND scope_grant.site_id IS NULL
               AND scope_grant.site_group_id IS NULL)
           OR (scope_grant.user_role_scope_grant_id = '21512000-0000-4000-8000-000000000022'
               AND role.role_code = 'OPERATIONS_SUPERVISOR'
               AND scope_grant.scope_type::text = 'SITE'
               AND scope_grant.site_id IS NOT NULL
               AND scope_grant.site_group_id IS NULL)
           OR (scope_grant.user_role_scope_grant_id = '21512000-0000-4000-8000-000000000023'
               AND role.role_code = 'SITE_OPERATOR'
               AND scope_grant.scope_type::text = 'SITE'
               AND scope_grant.site_id IS NOT NULL
               AND scope_grant.site_group_id IS NULL)) <> 3 THEN
        RAISE EXCEPTION 'First upgrade did not preserve all three populated fixture scopes.';
    END IF;
END $$;
