-- B-041: escala ISR de asalariados 2027 (Ley 30-26, vigente desde el 1 de enero de 2027).
-- Sin esta escala, calcular_isr_mensual devuelve 0 desde el 1 de enero de 2027 porque solo
-- existe la escala del año de creación de cada empresa.
-- Escala anual (fuente: DGII, aportada por el usuario el 2026-12-21):
--   hasta 480,000.00                exento
--   480,000.01   – 685,000.00       15 % del excedente de 480,000.00
--   685,000.01   – 910,000.00       30,750.00 + 20 % del excedente de 685,000.00
--   910,000.01   – 4,800,000.00     75,750.00 + 25 % del excedente de 910,000.00
--   más de 4,800,000.00             1,048,250.00 + 27 % del excedente de 4,800,000.00
-- Se sigue la convención existente de la tabla (desde = límite anterior + 0.01).
-- Las tasas para sociedades (27 % y 30 % transitoria) no aplican a la nómina.

-- 1. Escala 2027 para todas las empresas existentes (idempotente).
INSERT INTO public.isr_escalas (tenant_id, anio, tramo, desde, hasta, tasa, cuota_fija)
SELECT t.id, 2027, e.tramo, e.desde, e.hasta, e.tasa, e.cuota_fija
FROM public.tenants t
CROSS JOIN (VALUES
  (1, 0::numeric,     480000.00::numeric,  0.0000::numeric, 0::numeric),
  (2, 480000.01,      685000.00,           0.1500,          0),
  (3, 685000.01,      910000.00,           0.2000,          30750.00),
  (4, 910000.01,      4800000.00,          0.2500,          75750.00),
  (5, 4800000.01,     NULL,                0.2700,          1048250.00)
) AS e(tramo, desde, hasta, tasa, cuota_fija)
ON CONFLICT (tenant_id, anio, tramo) DO NOTHING;

-- 2. Las empresas nuevas reciben las escalas 2026 y 2027 con su año explícito
--    (antes se sembraba solo el año en curso con la escala 2026).
CREATE OR REPLACE FUNCTION public.seed_nomina_defaults(_tenant_id uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
BEGIN
  -- Tasas TSS por defecto
  INSERT INTO public.tss_tasas(tenant_id) VALUES (_tenant_id)
  ON CONFLICT DO NOTHING;

  -- Escala ISR 2026 (anual)
  INSERT INTO public.isr_escalas(tenant_id, anio, tramo, desde, hasta, tasa, cuota_fija) VALUES
    (_tenant_id, 2026, 1, 0,         416220.00, 0.0000,  0),
    (_tenant_id, 2026, 2, 416220.01, 624329.00, 0.1500,  0),
    (_tenant_id, 2026, 3, 624329.01, 867123.00, 0.2000,  31216.00),
    (_tenant_id, 2026, 4, 867123.01, NULL,      0.2500,  79776.00)
  ON CONFLICT DO NOTHING;

  -- Escala ISR 2027 (anual, Ley 30-26)
  INSERT INTO public.isr_escalas(tenant_id, anio, tramo, desde, hasta, tasa, cuota_fija) VALUES
    (_tenant_id, 2027, 1, 0,          480000.00,  0.0000, 0),
    (_tenant_id, 2027, 2, 480000.01,  685000.00,  0.1500, 0),
    (_tenant_id, 2027, 3, 685000.01,  910000.00,  0.2000, 30750.00),
    (_tenant_id, 2027, 4, 910000.01,  4800000.00, 0.2500, 75750.00),
    (_tenant_id, 2027, 5, 4800000.01, NULL,       0.2700, 1048250.00)
  ON CONFLICT DO NOTHING;

  -- Cuentas contables del módulo
  INSERT INTO public.cuentas_contables(tenant_id, codigo, nombre, tipo, nivel, es_movimiento) VALUES
    (_tenant_id, '6.1.02',    'Gastos de Personal',          'gasto',  3, false),
    (_tenant_id, '6.1.02.01', 'Sueldos y Salarios',           'gasto',  4, true),
    (_tenant_id, '6.1.02.02', 'TSS Aporte Patronal',          'gasto',  4, true),
    (_tenant_id, '6.1.02.03', 'INFOTEP',                      'gasto',  4, true),
    (_tenant_id, '2.1.03',    'Nomina por Pagar',             'pasivo', 3, false),
    (_tenant_id, '2.1.03.01', 'Sueldos por Pagar',            'pasivo', 4, true),
    (_tenant_id, '2.1.03.02', 'TSS por Pagar',                'pasivo', 4, true),
    (_tenant_id, '2.1.03.03', 'ISR Asalariados por Pagar',    'pasivo', 4, true)
  ON CONFLICT DO NOTHING;
END $$;

-- CREATE OR REPLACE conserva los permisos; se reafirman los de B-018 (solo service_role).
REVOKE ALL ON FUNCTION public.seed_nomina_defaults(uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.seed_nomina_defaults(uuid) TO service_role;
