\set ON_ERROR_STOP on

INSERT INTO identity.role_permissions (
    role_permission_id,
    role_id,
    permission_id,
    binding_status,
    binding_reason_code,
    assigned_by_service_identity_id,
    effective_from,
    created_by_service_identity_id,
    updated_by_service_identity_id
)
SELECT
    gen_random_uuid(),
    role.role_id,
    permission.permission_id,
    'ACTIVE',
    'PITX_SUBMISSION_REPORT_UNAUTHORIZED_ROLE_FIXTURE',
    service.service_identity_id,
    '2020-01-01T00:00:00Z',
    service.service_identity_id,
    service.service_identity_id
FROM identity.roles role
JOIN identity.permissions permission
  ON permission.permission_code = 'pitx-submission-report.view'
JOIN identity.service_identities service
  ON service.service_identity_code = 'seed.reference-data'
WHERE role.role_code = 'SITE_OPERATOR';
