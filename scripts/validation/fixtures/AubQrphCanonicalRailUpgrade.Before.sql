\set ON_ERROR_STOP on

BEGIN;

CREATE TABLE public.aub_qrph_upgrade_expectation (
    payment_rail_id uuid PRIMARY KEY,
    payment_attempt_id uuid NOT NULL,
    pre_upgrade_row_version bigint NOT NULL,
    pre_upgrade_rail_status text NOT NULL,
    pre_upgrade_effective_from timestamptz NOT NULL,
    pre_upgrade_effective_to timestamptz NULL
);

INSERT INTO core.parking_sessions (
    parking_session_id,
    site_group_id,
    site_id,
    vendor_system_id,
    vendor_session_ref,
    session_status,
    created_by_service_identity_id
)
VALUES (
    '10000000-0000-0000-0000-000000000001',
    '10000000-0000-0000-0000-000000000010',
    '10000000-0000-0000-0000-000000000011',
    '10000000-0000-0000-0000-000000000012',
    'PR44-LEGACY-REFERENCE',
    'ACTIVE',
    '1f2ffdfb-c4a9-5a00-a656-9f3a132b1978'
);

INSERT INTO core.tariff_snapshots (
    tariff_snapshot_id,
    parking_session_id,
    vendor_system_id,
    vendor_tariff_ref,
    tariff_version_reference,
    currency_code,
    gross_amount,
    statutory_discount_amount,
    coupon_discount_amount,
    net_amount,
    snapshot_status,
    calculated_at,
    expires_at,
    consumed_at,
    created_by_service_identity_id
)
VALUES (
    '20000000-0000-0000-0000-000000000001',
    '10000000-0000-0000-0000-000000000001',
    '10000000-0000-0000-0000-000000000012',
    'PR44-LEGACY-TARIFF',
    'PR44-V1',
    'PHP',
    50.00,
    0.00,
    0.00,
    50.00,
    'CONSUMED',
    now() - interval '5 minutes',
    now() + interval '10 minutes',
    now() - interval '4 minutes',
    '1f2ffdfb-c4a9-5a00-a656-9f3a132b1978'
);

INSERT INTO core.payment_attempts (
    payment_attempt_id,
    parking_session_id,
    tariff_snapshot_id,
    idempotency_key,
    payment_rail_id,
    currency_code,
    amount,
    attempt_status,
    requested_at,
    expires_at,
    finalized_at,
    failure_reason_code,
    correlation_id,
    created_by_service_identity_id,
    updated_by_service_identity_id
)
SELECT
    '30000000-0000-0000-0000-000000000001',
    '10000000-0000-0000-0000-000000000001',
    '20000000-0000-0000-0000-000000000001',
    'pr44-legacy-reference',
    payment_rail_id,
    'PHP',
    50.00,
    'FAILED',
    now() - interval '4 minutes',
    now() + interval '11 minutes',
    now() - interval '3 minutes',
    'VERIFIED_NO_ORDER',
    '30000000-0000-0000-0000-000000000099',
    '1f2ffdfb-c4a9-5a00-a656-9f3a132b1978',
    '1f2ffdfb-c4a9-5a00-a656-9f3a132b1978'
FROM payments.payment_rails
WHERE rail_code = 'AUB_QRPH_DEV';

INSERT INTO public.aub_qrph_upgrade_expectation (
    payment_rail_id,
    payment_attempt_id,
    pre_upgrade_row_version,
    pre_upgrade_rail_status,
    pre_upgrade_effective_from,
    pre_upgrade_effective_to
)
SELECT
    payment_rail_id,
    '30000000-0000-0000-0000-000000000001',
    row_version,
    rail_status::text,
    effective_from,
    effective_to
FROM payments.payment_rails
WHERE rail_code = 'AUB_QRPH_DEV';

DO $$
BEGIN
    IF (SELECT count(*) FROM public.aub_qrph_upgrade_expectation) <> 1 THEN
        RAISE EXCEPTION 'Accepted pre-change fixture must contain exactly one AUB_QRPH_DEV rail.';
    END IF;
    IF NOT EXISTS (
        SELECT 1
        FROM core.payment_attempts AS pa
        JOIN public.aub_qrph_upgrade_expectation AS expected
          ON expected.payment_attempt_id = pa.payment_attempt_id
         AND expected.payment_rail_id = pa.payment_rail_id
    ) THEN
        RAISE EXCEPTION 'Legacy transaction reference fixture was not created.';
    END IF;
END
$$;

COMMIT;
