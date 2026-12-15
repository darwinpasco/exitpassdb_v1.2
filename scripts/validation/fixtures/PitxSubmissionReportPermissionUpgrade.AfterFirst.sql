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
