\set ON_ERROR_STOP on

DO $$
DECLARE
    expected public.pitx_submission_report_permission_expectation%ROWTYPE;
    actual_roles text[];
    actual_user_digest text;
    actual_user_role_digest text;
    actual_scope_digest text;
    actual_unrelated_permission_digest text;
    actual_unrelated_role_permission_digest text;
BEGIN
    SELECT * INTO STRICT expected
    FROM public.pitx_submission_report_permission_expectation;

    IF expected.permission_id IS DISTINCT FROM (
        substr(md5('wave3:permission:pitx-submission-report.view'),1,8) || '-' ||
        substr(md5('wave3:permission:pitx-submission-report.view'),9,4) || '-' ||
        substr(md5('wave3:permission:pitx-submission-report.view'),13,4) || '-' ||
        substr(md5('wave3:permission:pitx-submission-report.view'),17,4) || '-' ||
        substr(md5('wave3:permission:pitx-submission-report.view'),21,12))::uuid
       OR expected.system_administrator_binding_id IS DISTINCT FROM (
        substr(md5('wave3:role-permission:SYSTEM_ADMINISTRATOR:pitx-submission-report.view'),1,8) || '-' ||
        substr(md5('wave3:role-permission:SYSTEM_ADMINISTRATOR:pitx-submission-report.view'),9,4) || '-' ||
        substr(md5('wave3:role-permission:SYSTEM_ADMINISTRATOR:pitx-submission-report.view'),13,4) || '-' ||
        substr(md5('wave3:role-permission:SYSTEM_ADMINISTRATOR:pitx-submission-report.view'),17,4) || '-' ||
        substr(md5('wave3:role-permission:SYSTEM_ADMINISTRATOR:pitx-submission-report.view'),21,12))::uuid
       OR expected.operations_supervisor_binding_id IS DISTINCT FROM (
        substr(md5('wave3:role-permission:OPERATIONS_SUPERVISOR:pitx-submission-report.view'),1,8) || '-' ||
        substr(md5('wave3:role-permission:OPERATIONS_SUPERVISOR:pitx-submission-report.view'),9,4) || '-' ||
        substr(md5('wave3:role-permission:OPERATIONS_SUPERVISOR:pitx-submission-report.view'),13,4) || '-' ||
        substr(md5('wave3:role-permission:OPERATIONS_SUPERVISOR:pitx-submission-report.view'),17,4) || '-' ||
        substr(md5('wave3:role-permission:OPERATIONS_SUPERVISOR:pitx-submission-report.view'),21,12))::uuid THEN
        RAISE EXCEPTION 'Forward upgrade did not use the canonical clean-build permission/binding identities.';
    END IF;

    IF (SELECT count(*)
        FROM identity.role_permissions binding
        JOIN identity.roles role ON role.role_id = binding.role_id
        WHERE role.role_code = 'SYSTEM_ADMINISTRATOR'
          AND binding.binding_status::text = 'ACTIVE')
       <> expected.system_administrator_permission_count + 1 THEN
        RAISE EXCEPTION 'SYSTEM_ADMINISTRATOR did not receive exactly one new permission.';
    END IF;

    IF (SELECT count(*)
        FROM identity.role_permissions binding
        JOIN identity.roles role ON role.role_id = binding.role_id
        WHERE role.role_code = 'OPERATIONS_SUPERVISOR'
          AND binding.binding_status::text = 'ACTIVE')
       <> expected.operations_supervisor_permission_count + 1 THEN
        RAISE EXCEPTION 'OPERATIONS_SUPERVISOR did not receive exactly one new permission.';
    END IF;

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
        RAISE EXCEPTION 'Final PITX report permission totals do not reflect exactly one new binding for profile %.',
            expected.profile_name;
    END IF;

    -- CANONICAL_DATABASE: SYSTEM_ADMINISTRATOR=43, OPERATIONS_SUPERVISOR=21.
    -- ACCEPTED_APPLICATION_RECONCILED: SYSTEM_ADMINISTRATOR=43, OPERATIONS_SUPERVISOR=31.

    SELECT array_agg(role.role_code::text ORDER BY role.role_code)
    INTO actual_roles
    FROM identity.permissions permission
    JOIN identity.role_permissions binding ON binding.permission_id = permission.permission_id
    JOIN identity.roles role ON role.role_id = binding.role_id
    WHERE permission.permission_code = 'pitx-submission-report.view'
      AND binding.binding_status::text = 'ACTIVE';

    IF actual_roles IS DISTINCT FROM ARRAY['OPERATIONS_SUPERVISOR','SYSTEM_ADMINISTRATOR']::text[] THEN
        RAISE EXCEPTION 'PITX submission report active role allowlist changed: %.', actual_roles;
    END IF;

    IF NOT EXISTS (
        SELECT 1
        FROM identity.permissions permission
        JOIN identity.roles system_role ON system_role.role_code = 'SYSTEM_ADMINISTRATOR'
        JOIN identity.role_permissions system_binding
          ON system_binding.role_id = system_role.role_id
         AND system_binding.permission_id = permission.permission_id
        JOIN identity.roles operations_role ON operations_role.role_code = 'OPERATIONS_SUPERVISOR'
        JOIN identity.role_permissions operations_binding
          ON operations_binding.role_id = operations_role.role_id
         AND operations_binding.permission_id = permission.permission_id
        WHERE permission.permission_code = 'pitx-submission-report.view'
          AND permission.permission_id = expected.permission_id
          AND permission.row_version = expected.permission_row_version
          AND system_binding.role_permission_id = expected.system_administrator_binding_id
          AND system_binding.row_version = expected.system_administrator_binding_row_version
          AND operations_binding.role_permission_id = expected.operations_supervisor_binding_id
          AND operations_binding.row_version = expected.operations_supervisor_binding_row_version
    ) THEN
        RAISE EXCEPTION 'Repeated upgrade changed a permission or binding identity/version.';
    END IF;

    SELECT COALESCE(md5(string_agg(
        row_to_json(human_user)::text,
        '|' ORDER BY human_user.user_id)), md5(''))
    INTO actual_user_digest
    FROM identity.users human_user;

    IF (SELECT count(*) FROM identity.users) <> expected.user_count
       OR actual_user_digest IS DISTINCT FROM expected.user_digest THEN
        RAISE EXCEPTION 'Forward permission upgrade changed users.';
    END IF;

    SELECT COALESCE(md5(string_agg(
        row_to_json(assignment)::text,
        '|' ORDER BY assignment.user_role_id)), md5(''))
    INTO actual_user_role_digest
    FROM identity.user_roles assignment;

    IF (SELECT count(*) FROM identity.user_roles) <> expected.user_role_count
       OR actual_user_role_digest IS DISTINCT FROM expected.user_role_digest THEN
        RAISE EXCEPTION 'Forward permission upgrade changed user-role assignments.';
    END IF;

    SELECT COALESCE(md5(string_agg(
        row_to_json(scope_grant)::text,
        '|' ORDER BY scope_grant.user_role_scope_grant_id)), md5(''))
    INTO actual_scope_digest
    FROM identity.user_role_scope_grants scope_grant;

    IF (SELECT count(*) FROM identity.user_role_scope_grants) <> expected.scope_grant_count
       OR actual_scope_digest IS DISTINCT FROM expected.scope_grant_digest THEN
        RAISE EXCEPTION 'Forward permission upgrade changed role scope grants.';
    END IF;

    IF NOT EXISTS (
        SELECT 1
        FROM identity.user_role_scope_grants scope_grant
        JOIN identity.user_roles assignment ON assignment.user_role_id = scope_grant.user_role_id
        JOIN identity.roles role ON role.role_id = assignment.role_id
        WHERE scope_grant.user_role_scope_grant_id = '21512000-0000-4000-8000-000000000021'
          AND assignment.user_role_id = '21512000-0000-4000-8000-000000000011'
          AND role.role_code = 'SYSTEM_ADMINISTRATOR'
          AND scope_grant.scope_type::text = 'GLOBAL'
          AND scope_grant.site_id IS NULL
          AND scope_grant.site_group_id IS NULL
          AND scope_grant.grant_status::text = 'ACTIVE'
    ) OR NOT EXISTS (
        SELECT 1
        FROM identity.user_role_scope_grants scope_grant
        JOIN identity.user_roles assignment ON assignment.user_role_id = scope_grant.user_role_id
        JOIN identity.roles role ON role.role_id = assignment.role_id
        WHERE scope_grant.user_role_scope_grant_id = '21512000-0000-4000-8000-000000000022'
          AND assignment.user_role_id = '21512000-0000-4000-8000-000000000012'
          AND role.role_code = 'OPERATIONS_SUPERVISOR'
          AND scope_grant.scope_type::text = 'SITE'
          AND scope_grant.site_id IS NOT NULL
          AND scope_grant.site_group_id IS NULL
          AND scope_grant.grant_status::text = 'ACTIVE'
    ) OR NOT EXISTS (
        SELECT 1
        FROM identity.user_role_scope_grants scope_grant
        JOIN identity.user_roles assignment ON assignment.user_role_id = scope_grant.user_role_id
        JOIN identity.roles role ON role.role_id = assignment.role_id
        WHERE scope_grant.user_role_scope_grant_id = '21512000-0000-4000-8000-000000000023'
          AND assignment.user_role_id = '21512000-0000-4000-8000-000000000013'
          AND role.role_code = 'SITE_OPERATOR'
          AND scope_grant.scope_type::text = 'SITE'
          AND scope_grant.site_id IS NOT NULL
          AND scope_grant.site_group_id IS NULL
          AND scope_grant.grant_status::text = 'ACTIVE'
    ) THEN
        RAISE EXCEPTION 'Forward permission upgrade did not preserve the non-vacuous approved and unrelated role scopes.';
    END IF;

    SELECT COALESCE(md5(string_agg(
        row_to_json(permission)::text,
        '|' ORDER BY permission.permission_id)), md5(''))
    INTO actual_unrelated_permission_digest
    FROM identity.permissions permission
    WHERE permission.permission_code <> 'pitx-submission-report.view';

    IF (SELECT count(*) FROM identity.permissions permission
        WHERE permission.permission_code <> 'pitx-submission-report.view')
       <> expected.unrelated_permission_count
       OR actual_unrelated_permission_digest IS DISTINCT FROM expected.unrelated_permission_digest THEN
        RAISE EXCEPTION 'Forward permission upgrade changed unrelated permissions.';
    END IF;

    SELECT COALESCE(md5(string_agg(
        row_to_json(binding)::text,
        '|' ORDER BY binding.role_permission_id)), md5(''))
    INTO actual_unrelated_role_permission_digest
    FROM identity.role_permissions binding
    JOIN identity.permissions permission ON permission.permission_id = binding.permission_id
    WHERE permission.permission_code <> 'pitx-submission-report.view';

    IF (SELECT count(*)
        FROM identity.role_permissions binding
        JOIN identity.permissions permission ON permission.permission_id = binding.permission_id
        WHERE permission.permission_code <> 'pitx-submission-report.view')
       <> expected.unrelated_role_permission_count
       OR actual_unrelated_role_permission_digest IS DISTINCT FROM expected.unrelated_role_permission_digest THEN
        RAISE EXCEPTION 'Forward permission upgrade changed unrelated role permissions.';
    END IF;
END $$;

SELECT profile_name,
       system_administrator_permission_count AS system_administrator_before,
       system_administrator_permission_count + 1 AS system_administrator_after,
       operations_supervisor_permission_count AS operations_supervisor_before,
       operations_supervisor_permission_count + 1 AS operations_supervisor_after,
       'PITX_SUBMISSION_REPORT_PERMISSION_UPGRADE_VALID' AS validation_result
FROM public.pitx_submission_report_permission_expectation;
