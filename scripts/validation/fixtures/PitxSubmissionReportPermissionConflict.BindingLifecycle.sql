\set ON_ERROR_STOP on

UPDATE identity.role_permissions binding
SET binding_status = 'REVOKED',
    revoked_at = now(),
    effective_to = now(),
    revocation_reason_code = 'DISPOSABLE_CONFLICT_FIXTURE'
FROM identity.permissions permission,
     identity.roles role
WHERE binding.permission_id = permission.permission_id
  AND binding.role_id = role.role_id
  AND permission.permission_code = 'pitx-submission-report.view'
  AND role.role_code = 'SYSTEM_ADMINISTRATOR';
