\set ON_ERROR_STOP on

-- Add the dedicated read permission for the PITX submission report.
-- Role/scope assignments remain unchanged: SYSTEM_ADMINISTRATOR keeps its
-- existing GLOBAL scope and OPERATIONS_SUPERVISOR keeps its existing SITE scope.
BEGIN;

CREATE OR REPLACE FUNCTION pg_temp.exitpass_pitx_report_rbac_uuid(input text)
RETURNS uuid
LANGUAGE sql
IMMUTABLE
STRICT
AS $$
    SELECT (
        substr(md5(input), 1, 8) || '-' ||
        substr(md5(input), 9, 4) || '-' ||
        substr(md5(input), 13, 4) || '-' ||
        substr(md5(input), 17, 4) || '-' ||
        substr(md5(input), 21, 12)
    )::uuid
$$;

CREATE TEMP TABLE intended_pitx_report_roles (
    role_code varchar(64) PRIMARY KEY
) ON COMMIT DROP;

INSERT INTO intended_pitx_report_roles VALUES
('SYSTEM_ADMINISTRATOR'),
('OPERATIONS_SUPERVISOR');

DO $$
BEGIN
    IF (SELECT count(*)
        FROM identity.roles role
        JOIN intended_pitx_report_roles intended USING (role_code)
        WHERE role.role_status::text = 'ACTIVE'
          AND role.role_provenance::text = 'CANONICAL_ROLE'
          AND role.human_assignable
          AND role.direct_add_user_eligible) <> 2 THEN
        RAISE EXCEPTION 'PITX submission reporting requires both approved canonical roles.';
    END IF;

    IF (SELECT count(*) FROM identity.service_identities
        WHERE service_identity_code = 'seed.reference-data'
          AND identity_status::text = 'ACTIVE') <> 1 THEN
        RAISE EXCEPTION 'Canonical reference-data service identity is unavailable or ambiguous.';
    END IF;

    IF EXISTS (
        SELECT 1 FROM identity.permissions permission
        WHERE permission.permission_code = 'pitx-submission-report.view'
          AND (permission.permission_id <> pg_temp.exitpass_pitx_report_rbac_uuid(
                 'wave3:permission:pitx-submission-report.view')
            OR permission.permission_status::text <> 'ACTIVE')
    ) OR EXISTS (
        SELECT 1 FROM identity.permissions permission
        WHERE permission.permission_id = pg_temp.exitpass_pitx_report_rbac_uuid(
                'wave3:permission:pitx-submission-report.view')
          AND permission.permission_code <> 'pitx-submission-report.view'
    ) THEN
        RAISE EXCEPTION 'Canonical PITX submission report permission identity or lifecycle conflicts with existing data.';
    END IF;
END $$;

INSERT INTO identity.permissions (
    permission_id,
    permission_code,
    permission_name,
    permission_description,
    permission_domain,
    permission_action,
    permission_status,
    is_sensitive,
    requires_audit,
    created_by_service_identity_id,
    updated_by_service_identity_id
)
VALUES (
    pg_temp.exitpass_pitx_report_rbac_uuid('wave3:permission:pitx-submission-report.view'),
    'pitx-submission-report.view',
    'View PITX submission report',
    'Read the governed PITX submission report within the caller''s authorized Site scope.',
    'reporting',
    'view',
    'ACTIVE',
    true,
    true,
    '1f2ffdfb-c4a9-5a00-a656-9f3a132b1978',
    '1f2ffdfb-c4a9-5a00-a656-9f3a132b1978'
)
ON CONFLICT ON CONSTRAINT uq_permissions__permission_code DO UPDATE
SET permission_name = EXCLUDED.permission_name,
    permission_description = EXCLUDED.permission_description,
    permission_domain = EXCLUDED.permission_domain,
    permission_action = EXCLUDED.permission_action,
    permission_status = 'ACTIVE',
    is_sensitive = EXCLUDED.is_sensitive,
    requires_audit = EXCLUDED.requires_audit,
    updated_at = now(),
    updated_by_user_id = NULL,
    updated_by_service_identity_id = EXCLUDED.updated_by_service_identity_id,
    row_version = identity.permissions.row_version + 1
WHERE (identity.permissions.permission_name,
       identity.permissions.permission_description,
       identity.permissions.permission_domain,
       identity.permissions.permission_action,
       identity.permissions.permission_status,
       identity.permissions.is_sensitive,
       identity.permissions.requires_audit)
  IS DISTINCT FROM
      (EXCLUDED.permission_name,
       EXCLUDED.permission_description,
       EXCLUDED.permission_domain,
       EXCLUDED.permission_action,
       'ACTIVE'::identity.permission_status_enum,
       EXCLUDED.is_sensitive,
       EXCLUDED.requires_audit);

DO $$
BEGIN
    IF EXISTS (
        SELECT 1
        FROM identity.permissions permission
        JOIN identity.role_permissions binding
          ON binding.permission_id = permission.permission_id
        JOIN identity.roles role ON role.role_id = binding.role_id
        WHERE permission.permission_code = 'pitx-submission-report.view'
          AND binding.binding_status::text = 'ACTIVE'
          AND NOT EXISTS (
              SELECT 1 FROM intended_pitx_report_roles intended
              WHERE intended.role_code = role.role_code)
    ) THEN
        RAISE EXCEPTION 'PITX submission report permission has an unauthorized active role binding.';
    END IF;

    IF EXISTS (
        SELECT 1
        FROM intended_pitx_report_roles intended
        JOIN identity.roles role ON role.role_code = intended.role_code
        JOIN identity.permissions permission
          ON permission.permission_code = 'pitx-submission-report.view'
        JOIN identity.role_permissions existing
          ON existing.role_permission_id = pg_temp.exitpass_pitx_report_rbac_uuid(
              'wave3:role-permission:' || intended.role_code || ':pitx-submission-report.view')
        WHERE existing.role_id <> role.role_id
           OR existing.permission_id <> permission.permission_id
    ) THEN
        RAISE EXCEPTION 'A deterministic PITX submission report binding identity conflicts with existing data.';
    END IF;

    IF EXISTS (
        SELECT 1
        FROM intended_pitx_report_roles intended
        JOIN identity.roles role ON role.role_code = intended.role_code
        JOIN identity.permissions permission
          ON permission.permission_code = 'pitx-submission-report.view'
        JOIN identity.role_permissions existing
          ON existing.role_id = role.role_id
         AND existing.permission_id = permission.permission_id
        WHERE existing.role_permission_id <> pg_temp.exitpass_pitx_report_rbac_uuid(
                'wave3:role-permission:' || intended.role_code || ':pitx-submission-report.view')
           OR existing.binding_status::text <> 'ACTIVE'
           OR existing.revoked_at IS NOT NULL
           OR existing.effective_to IS NOT NULL
    ) THEN
        RAISE EXCEPTION 'An existing PITX submission report binding has a noncanonical identity or lifecycle.';
    END IF;
END $$;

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
    pg_temp.exitpass_pitx_report_rbac_uuid(
        'wave3:role-permission:' || intended.role_code || ':pitx-submission-report.view'),
    role.role_id,
    permission.permission_id,
    'ACTIVE',
    'PITX_SUBMISSION_REPORT_VIEW',
    service.service_identity_id,
    '2026-12-15T00:00:00Z',
    service.service_identity_id,
    service.service_identity_id
FROM intended_pitx_report_roles intended
JOIN identity.roles role ON role.role_code = intended.role_code
JOIN identity.permissions permission
  ON permission.permission_code = 'pitx-submission-report.view'
JOIN identity.service_identities service
  ON service.service_identity_code = 'seed.reference-data'
WHERE NOT EXISTS (
    SELECT 1
    FROM identity.role_permissions active
    WHERE active.role_id = role.role_id
      AND active.permission_id = permission.permission_id
      AND active.binding_status::text = 'ACTIVE'
)
ON CONFLICT (role_permission_id) DO NOTHING;

DO $$
DECLARE
    actual_roles text[];
BEGIN
    SELECT array_agg(role.role_code::text ORDER BY role.role_code)
    INTO actual_roles
    FROM identity.permissions permission
    JOIN identity.role_permissions binding
      ON binding.permission_id = permission.permission_id
    JOIN identity.roles role ON role.role_id = binding.role_id
    WHERE permission.permission_code = 'pitx-submission-report.view'
      AND permission.permission_status::text = 'ACTIVE'
      AND binding.binding_status::text = 'ACTIVE'
      AND binding.revoked_at IS NULL
      AND binding.effective_from <= now()
      AND (binding.effective_to IS NULL OR binding.effective_to > now());

    IF actual_roles IS DISTINCT FROM ARRAY['OPERATIONS_SUPERVISOR','SYSTEM_ADMINISTRATOR']::text[] THEN
        RAISE EXCEPTION 'PITX submission report permission active roles are %, expected the approved pair.', actual_roles;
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
END $$;

COMMIT;
