\set ON_ERROR_STOP on

DELETE FROM identity.role_permissions binding
USING identity.permissions permission
WHERE binding.permission_id = permission.permission_id
  AND permission.permission_code = 'pitx-submission-report.view';

UPDATE identity.permissions
SET permission_id = gen_random_uuid()
WHERE permission_code = 'pitx-submission-report.view';
