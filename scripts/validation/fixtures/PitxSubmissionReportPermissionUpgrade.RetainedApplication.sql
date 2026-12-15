\set ON_ERROR_STOP on

BEGIN;

-- The accepted application reconciliation carries ten approved
-- OPERATIONS_SUPERVISOR bindings that are intentionally not part of the
-- canonical database bundle at edfc1208. Model that retained installation
-- only in this disposable upgrade fixture. The production PITX migration
-- must still add exactly one permission and must not synthesize these ten.
DO $$
DECLARE
    expected public.pitx_submission_report_permission_expectation%ROWTYPE;
BEGIN
    SELECT * INTO STRICT expected
    FROM public.pitx_submission_report_permission_expectation;

    IF expected.profile_name <> 'CANONICAL_DATABASE'
       OR expected.system_administrator_permission_count <> 42
       OR expected.operations_supervisor_permission_count <> 20 THEN
        RAISE EXCEPTION 'Retained application profile requires the canonical 42/20 fixture baseline.';
    END IF;
END $$;

INSERT INTO identity.permissions (
    permission_id, permission_code, permission_name, permission_description,
    permission_domain, permission_action, permission_status, is_sensitive,
    requires_audit, created_by_service_identity_id, updated_by_service_identity_id)
VALUES
    ('21512000-0000-4000-8000-000000000031',
     'cash-custody-movements.acknowledge', 'Acknowledge cash custody movements',
     'Acknowledge a physical cash handover as a distinct authorized APT principal.',
     'cash-custody-movements', 'acknowledge', 'ACTIVE', true, true,
     '1f2ffdfb-c4a9-5a00-a656-9f3a132b1978', '1f2ffdfb-c4a9-5a00-a656-9f3a132b1978'),
    ('21512000-0000-4000-8000-000000000032',
     'cash-custody-movements.correct', 'Annotate cash custody movements',
     'Append nonfinancial correction and dispute evidence to a custody movement.',
     'cash-custody-movements', 'correct', 'ACTIVE', true, true,
     '1f2ffdfb-c4a9-5a00-a656-9f3a132b1978', '1f2ffdfb-c4a9-5a00-a656-9f3a132b1978'),
    ('21512000-0000-4000-8000-000000000033',
     'cash-custody-movements.read', 'Read cash custody movements',
     'Read cash-custody movement evidence within assigned APT scope.',
     'cash-custody-movements', 'read', 'ACTIVE', true, true,
     '1f2ffdfb-c4a9-5a00-a656-9f3a132b1978', '1f2ffdfb-c4a9-5a00-a656-9f3a132b1978');

INSERT INTO identity.role_permissions (
    role_permission_id, role_id, permission_id, binding_status,
    binding_reason_code, assigned_by_service_identity_id, effective_from,
    created_by_service_identity_id, updated_by_service_identity_id)
SELECT retained.role_permission_id, role.role_id, permission.permission_id,
       'ACTIVE', 'PITX_REPORT_UPGRADE_RETAINED_APPLICATION_PROFILE',
       '1f2ffdfb-c4a9-5a00-a656-9f3a132b1978', '2020-01-01T00:00:00Z',
       '1f2ffdfb-c4a9-5a00-a656-9f3a132b1978',
       '1f2ffdfb-c4a9-5a00-a656-9f3a132b1978'
FROM (VALUES
    ('21512000-0000-4000-8000-000000000041'::uuid, 'apt.access'),
    ('21512000-0000-4000-8000-000000000042'::uuid, 'cash-custody-movements.acknowledge'),
    ('21512000-0000-4000-8000-000000000043'::uuid, 'cash-custody-movements.correct'),
    ('21512000-0000-4000-8000-000000000044'::uuid, 'cash-custody-movements.read'),
    ('21512000-0000-4000-8000-000000000045'::uuid, 'fiscal-reporting.ej.export'),
    ('21512000-0000-4000-8000-000000000046'::uuid, 'fiscal-reporting.ej.read'),
    ('21512000-0000-4000-8000-000000000047'::uuid, 'fiscal-reporting.x.generate'),
    ('21512000-0000-4000-8000-000000000048'::uuid, 'fiscal-reporting.x.read'),
    ('21512000-0000-4000-8000-000000000049'::uuid, 'fiscal-reporting.z.generate'),
    ('21512000-0000-4000-8000-000000000050'::uuid, 'fiscal-reporting.z.read')
) retained(role_permission_id, permission_code)
JOIN identity.roles role ON role.role_code = 'OPERATIONS_SUPERVISOR'
JOIN identity.permissions permission ON permission.permission_code = retained.permission_code;

DO $$
DECLARE
    expected_codes constant text[] := ARRAY[
        'apt.access',
        'cash-custody-movements.acknowledge',
        'cash-custody-movements.correct',
        'cash-custody-movements.read',
        'fiscal-reporting.ej.export',
        'fiscal-reporting.ej.read',
        'fiscal-reporting.x.generate',
        'fiscal-reporting.x.read',
        'fiscal-reporting.z.generate',
        'fiscal-reporting.z.read'];
BEGIN
    IF (SELECT count(*)
        FROM identity.role_permissions binding
        JOIN identity.roles role ON role.role_id = binding.role_id
        JOIN identity.permissions permission ON permission.permission_id = binding.permission_id
        WHERE role.role_code = 'OPERATIONS_SUPERVISOR'
          AND binding.binding_status::text = 'ACTIVE'
          AND permission.permission_code = ANY (expected_codes)) <> 10
       OR (SELECT count(*)
           FROM identity.role_permissions binding
           JOIN identity.roles role ON role.role_id = binding.role_id
           WHERE role.role_code = 'OPERATIONS_SUPERVISOR'
             AND binding.binding_status::text = 'ACTIVE') <> 30 THEN
        RAISE EXCEPTION 'Accepted application retained profile did not establish the exact approved 30-permission baseline.';
    END IF;
END $$;

UPDATE public.pitx_submission_report_permission_expectation expectation
SET profile_name = 'ACCEPTED_APPLICATION_RECONCILED',
    operations_supervisor_permission_count = 30,
    unrelated_permission_count = (
        SELECT count(*)
        FROM identity.permissions permission
        WHERE permission.permission_code <> 'pitx-submission-report.view'),
    unrelated_permission_digest = COALESCE((
        SELECT md5(string_agg(row_to_json(permission)::text, '|' ORDER BY permission.permission_id))
        FROM identity.permissions permission
        WHERE permission.permission_code <> 'pitx-submission-report.view'), md5('')),
    unrelated_role_permission_count = (
        SELECT count(*)
        FROM identity.role_permissions binding
        JOIN identity.permissions permission ON permission.permission_id = binding.permission_id
        WHERE permission.permission_code <> 'pitx-submission-report.view'),
    unrelated_role_permission_digest = COALESCE((
        SELECT md5(string_agg(row_to_json(binding)::text, '|' ORDER BY binding.role_permission_id))
        FROM identity.role_permissions binding
        JOIN identity.permissions permission ON permission.permission_id = binding.permission_id
        WHERE permission.permission_code <> 'pitx-submission-report.view'), md5(''));

COMMIT;
