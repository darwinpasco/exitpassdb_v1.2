\set ON_ERROR_STOP on

DO $$
DECLARE
    expected public.pitx_submission_report_permission_expectation%ROWTYPE;
    actual_roles text[];
    actual_scope_digest text;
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
        scope_grant.user_role_scope_grant_id::text || ':' ||
        scope_grant.user_role_id::text || ':' ||
        scope_grant.scope_type::text || ':' ||
        COALESCE(scope_grant.site_group_id::text,'') || ':' ||
        COALESCE(scope_grant.site_id::text,'') || ':' ||
        scope_grant.grant_status::text,
        '|' ORDER BY scope_grant.user_role_scope_grant_id)), md5(''))
    INTO actual_scope_digest
    FROM identity.user_role_scope_grants scope_grant;

    IF (SELECT count(*) FROM identity.user_role_scope_grants) <> expected.scope_grant_count
       OR actual_scope_digest IS DISTINCT FROM expected.scope_grant_digest THEN
        RAISE EXCEPTION 'Forward permission upgrade changed role scope grants.';
    END IF;
END $$;

SELECT 'PITX_SUBMISSION_REPORT_PERMISSION_UPGRADE_VALID' AS validation_result;
