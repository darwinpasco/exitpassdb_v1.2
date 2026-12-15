\set ON_ERROR_STOP on

UPDATE identity.role_permissions binding
SET role_permission_id = gen_random_uuid()
FROM identity.permissions permission,
     identity.roles role
WHERE binding.permission_id = permission.permission_id
  AND binding.role_id = role.role_id
  AND permission.permission_code = 'pitx-submission-report.view'
  AND role.role_code = 'SYSTEM_ADMINISTRATOR';
