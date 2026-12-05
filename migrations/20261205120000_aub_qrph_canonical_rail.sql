-- Canonicalize the AUB QRPh payment rail without changing its identity.
-- Existing transaction and provider-session references remain attached to the same payment_rail_id.

BEGIN;

DO $$
DECLARE
    v_legacy_id uuid;
    v_canonical_id uuid;
    v_legacy_provider text;
    v_legacy_type text;
    v_legacy_currency text;
    v_canonical_provider text;
    v_canonical_type text;
    v_canonical_currency text;
BEGIN
    SELECT payment_rail_id, provider_code, rail_type, supported_currency_code
    INTO v_legacy_id, v_legacy_provider, v_legacy_type, v_legacy_currency
    FROM payments.payment_rails
    WHERE rail_code = 'AUB_QRPH_DEV';

    SELECT payment_rail_id, provider_code, rail_type, supported_currency_code
    INTO v_canonical_id, v_canonical_provider, v_canonical_type, v_canonical_currency
    FROM payments.payment_rails
    WHERE rail_code = 'AUB_QRPH';

    IF v_legacy_id IS NOT NULL AND v_canonical_id IS NOT NULL THEN
        RAISE EXCEPTION
            'Conflicting AUB QRPh rails exist: AUB_QRPH_DEV payment_rail_id=% and AUB_QRPH payment_rail_id=%',
            v_legacy_id,
            v_canonical_id;
    END IF;

    IF v_legacy_id IS NOT NULL AND (
        v_legacy_provider IS DISTINCT FROM 'AUB' OR
        v_legacy_type IS DISTINCT FROM 'QRPH' OR
        v_legacy_currency IS DISTINCT FROM 'PHP'
    ) THEN
        RAISE EXCEPTION
            'Legacy AUB_QRPH_DEV rail % has unexpected identity provider=% type=% currency=%',
            v_legacy_id,
            v_legacy_provider,
            v_legacy_type,
            v_legacy_currency;
    END IF;

    IF v_canonical_id IS NOT NULL AND (
        v_canonical_provider IS DISTINCT FROM 'AUB' OR
        v_canonical_type IS DISTINCT FROM 'QRPH' OR
        v_canonical_currency IS DISTINCT FROM 'PHP'
    ) THEN
        RAISE EXCEPTION
            'Canonical AUB_QRPH rail % has unexpected identity provider=% type=% currency=%',
            v_canonical_id,
            v_canonical_provider,
            v_canonical_type,
            v_canonical_currency;
    END IF;
END
$$;

UPDATE payments.payment_rails
SET rail_code = 'AUB_QRPH',
    rail_name = 'AUB QRPh',
    configuration_ref = regexp_replace(configuration_ref, '/dev$', ''),
    updated_at = now(),
    row_version = row_version + 1
WHERE rail_code = 'AUB_QRPH_DEV';

UPDATE payments.payment_rails
SET rail_name = 'AUB QRPh',
    configuration_ref = regexp_replace(configuration_ref, '/dev$', ''),
    updated_at = now(),
    row_version = row_version + 1
WHERE rail_code = 'AUB_QRPH'
  AND (
      rail_name IS DISTINCT FROM 'AUB QRPh' OR
      configuration_ref ~ '/dev$'
  );

COMMIT;
