\set ON_ERROR_STOP on

DO $$
DECLARE
    v_expected public.aub_qrph_upgrade_expectation%ROWTYPE;
    v_function text;
BEGIN
    SELECT * INTO STRICT v_expected
    FROM public.aub_qrph_upgrade_expectation;

    IF NOT EXISTS (
        SELECT 1
        FROM payments.payment_rails AS pr
        WHERE pr.payment_rail_id = v_expected.payment_rail_id
          AND pr.rail_code = 'AUB_QRPH'
          AND pr.provider_code = 'AUB'
          AND pr.rail_type = 'QRPH'
          AND pr.supported_currency_code = 'PHP'
          AND pr.row_version = v_expected.pre_upgrade_row_version + 1
    ) THEN
        RAISE EXCEPTION 'Canonical rail identity, preserved ID, or idempotent row version is incorrect after repeated upgrade.';
    END IF;

    IF EXISTS (SELECT 1 FROM payments.payment_rails WHERE rail_code = 'AUB_QRPH_DEV') THEN
        RAISE EXCEPTION 'Legacy AUB_QRPH_DEV rail remains after upgrade.';
    END IF;

    IF NOT EXISTS (
        SELECT 1
        FROM core.payment_attempts AS pa
        WHERE pa.payment_attempt_id = v_expected.payment_attempt_id
          AND pa.payment_rail_id = v_expected.payment_rail_id
          AND pa.idempotency_key = 'pr44-legacy-reference'
    ) THEN
        RAISE EXCEPTION 'Existing transaction reference was not preserved by the in-place rail rename.';
    END IF;

    SELECT pg_get_functiondef(
        'core.create_or_reuse_payment_attempt(uuid,uuid,text,text,text,uuid,timestamptz)'::regprocedure
    ) INTO v_function;

    IF position('upper(btrim(p_payment_provider_code)) = ''AUB_QRPH''' IN v_function) = 0
       OR position('pr.rail_code = ''AUB_QRPH''' IN v_function) = 0
       OR position('pr.provider_code = ''AUB''' IN v_function) = 0
       OR position('pr.rail_type = ''QRPH''' IN v_function) = 0 THEN
        RAISE EXCEPTION 'Forward upgrade did not install the corrected canonical create-or-reuse routine.';
    END IF;
END
$$;

INSERT INTO core.parking_sessions (
    parking_session_id,
    site_group_id,
    site_id,
    vendor_system_id,
    vendor_session_ref,
    session_status,
    created_by_service_identity_id
)
SELECT
    ('10000000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid,
    '10000000-0000-0000-0000-000000000020',
    '10000000-0000-0000-0000-000000000021',
    '10000000-0000-0000-0000-000000000022',
    'PR44-NEGATIVE-' || n,
    'ACTIVE',
    '1f2ffdfb-c4a9-5a00-a656-9f3a132b1978'
FROM generate_series(101, 103) AS n;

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
    created_by_service_identity_id
)
SELECT
    ('20000000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid,
    ('10000000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid,
    '10000000-0000-0000-0000-000000000022',
    'PR44-NEGATIVE-TARIFF-' || n,
    'PR44-V1',
    'PHP',
    50.00,
    0.00,
    0.00,
    50.00,
    'ACTIVE',
    now() - interval '1 minute',
    now() + interval '10 minutes',
    '1f2ffdfb-c4a9-5a00-a656-9f3a132b1978'
FROM generate_series(101, 103) AS n;

DO $$
DECLARE
    v_before bigint;
    v_result record;
BEGIN
    IF NOT EXISTS (
        SELECT 1
        FROM payments.payment_rails
        WHERE provider_code = 'PAYMONGO'
          AND rail_status = 'ACTIVE'
          AND supported_currency_code = 'PHP'
          AND effective_from <= now()
          AND (effective_to IS NULL OR effective_to > now())
    ) THEN
        RAISE EXCEPTION 'PayMongo must remain active while AUB negative cases are exercised.';
    END IF;

    UPDATE payments.payment_rails
    SET rail_status = 'DRAFT', effective_to = NULL
    WHERE rail_code = 'AUB_QRPH';

    SELECT count(*) INTO v_before FROM core.payment_attempts;
    SELECT * INTO v_result
    FROM core.create_or_reuse_payment_attempt(
        '10000000-0000-0000-0000-000000000101',
        '20000000-0000-0000-0000-000000000101',
        'AUB_QRPH',
        'pr44-inactive-aub',
        'payment-orchestrator',
        '40000000-0000-0000-0000-000000000101',
        now()
    );
    IF v_result.outcome_code IS DISTINCT FROM 'PAYMENT_RAIL_NOT_FOUND'
       OR v_result.payment_attempt_id IS NOT NULL
       OR (SELECT count(*) FROM core.payment_attempts) <> v_before THEN
        RAISE EXCEPTION 'Inactive canonical AUB must return PAYMENT_RAIL_NOT_FOUND and create no attempt.';
    END IF;

    UPDATE payments.payment_rails
    SET rail_status = 'ACTIVE',
        effective_from = now() - interval '2 days',
        effective_to = now() - interval '1 day'
    WHERE rail_code = 'AUB_QRPH';

    SELECT count(*) INTO v_before FROM core.payment_attempts;
    SELECT * INTO v_result
    FROM core.create_or_reuse_payment_attempt(
        '10000000-0000-0000-0000-000000000102',
        '20000000-0000-0000-0000-000000000102',
        'AUB_QRPH',
        'pr44-expired-aub',
        'payment-orchestrator',
        '40000000-0000-0000-0000-000000000102',
        now()
    );
    IF v_result.outcome_code IS DISTINCT FROM 'PAYMENT_RAIL_NOT_FOUND'
       OR v_result.payment_attempt_id IS NOT NULL
       OR (SELECT count(*) FROM core.payment_attempts) <> v_before THEN
        RAISE EXCEPTION 'Expired canonical AUB must return PAYMENT_RAIL_NOT_FOUND and create no attempt.';
    END IF;

    UPDATE payments.payment_rails
    SET rail_code = 'AUB_QRPH_ABSENT_FOR_TEST'
    WHERE rail_code = 'AUB_QRPH';

    SELECT count(*) INTO v_before FROM core.payment_attempts;
    SELECT * INTO v_result
    FROM core.create_or_reuse_payment_attempt(
        '10000000-0000-0000-0000-000000000103',
        '20000000-0000-0000-0000-000000000103',
        'AUB_QRPH',
        'pr44-missing-aub',
        'payment-orchestrator',
        '40000000-0000-0000-0000-000000000103',
        now()
    );
    IF v_result.outcome_code IS DISTINCT FROM 'PAYMENT_RAIL_NOT_FOUND'
       OR v_result.payment_attempt_id IS NOT NULL
       OR (SELECT count(*) FROM core.payment_attempts) <> v_before THEN
        RAISE EXCEPTION 'Missing canonical AUB must return PAYMENT_RAIL_NOT_FOUND and create no attempt.';
    END IF;
END
$$;

UPDATE payments.payment_rails AS pr
SET rail_code = 'AUB_QRPH',
    rail_status = expected.pre_upgrade_rail_status::payments.payment_rail_status_enum,
    effective_from = expected.pre_upgrade_effective_from,
    effective_to = expected.pre_upgrade_effective_to
FROM public.aub_qrph_upgrade_expectation AS expected
WHERE pr.payment_rail_id = expected.payment_rail_id
  AND pr.rail_code = 'AUB_QRPH_ABSENT_FOR_TEST';

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1
        FROM payments.payment_rails AS pr
        JOIN public.aub_qrph_upgrade_expectation AS expected USING (payment_rail_id)
        WHERE pr.rail_code = 'AUB_QRPH'
          AND pr.rail_status::text = expected.pre_upgrade_rail_status
          AND pr.effective_from = expected.pre_upgrade_effective_from
          AND pr.effective_to IS NOT DISTINCT FROM expected.pre_upgrade_effective_to
    ) THEN
        RAISE EXCEPTION 'Disposable negative cases did not restore the canonical rail state.';
    END IF;
END
$$;

SELECT 'AUB_QRPH_CANONICAL_FORWARD_UPGRADE_VALIDATED' AS result;
