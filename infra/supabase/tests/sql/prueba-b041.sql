-- Prueba B-041: escala ISR 2027 (datos sintéticos, base local, todo en ROLLBACK salvo lectura).
\pset footer off
\echo == 1. Filas por año y empresa (se esperan 4 de 2026 y 5 de 2027 en cada empresa)
select t.razon_social, e.anio, count(*) from public.isr_escalas e join public.tenants t on t.id = e.tenant_id
group by 1,2 order by 1,2;

\echo == 2. Continuidad de los tramos 2027 (cuota fija = acumulado del tramo anterior)
select tramo, desde, hasta, tasa, cuota_fija,
  lag(cuota_fija + (hasta - desde + 0.01) * tasa) over (order by tramo) as cuota_esperada
from public.isr_escalas where anio = 2027 and tenant_id = (select id from public.tenants order by razon_social limit 1)
order by tramo;

\echo == 3. Cálculo con la escala 2027 (se simula el año 2027 moviendo 2027->2026 dentro de ROLLBACK)
begin;
delete from public.isr_escalas where anio = 2026;
update public.isr_escalas set anio = 2026 where anio = 2027;
select x.mensual, public.calcular_isr_mensual(t.id, x.mensual) as isr, x.esperado,
       public.calcular_isr_mensual(t.id, x.mensual) = x.esperado as ok
from (select id from public.tenants order by razon_social limit 1) t
cross join (values (40000::numeric, 0.00::numeric), (45000, 750.00), (70000, 5145.83),
                   (112908, 15581.17), (120000, 17354.17), (500000, 114354.17)) x(mensual, esperado);
rollback;

\echo == 4. Cálculo 2026 sin cambios (112,908 -> 16,809.94)
select public.calcular_isr_mensual((select id from public.tenants order by razon_social limit 1), 112908) as isr_2026;

\echo == 5. Empresa nueva: seed_nomina_defaults siembra 2026 y 2027
begin;
insert into public.tenants (id, razon_social) values ('d0000000-0000-0000-0000-000000000001', 'Empresa Sintetica Nueva');
select public.seed_nomina_defaults('d0000000-0000-0000-0000-000000000001');
select anio, count(*) from public.isr_escalas where tenant_id = 'd0000000-0000-0000-0000-000000000001' group by 1 order by 1;
rollback;

\echo == 6. Permisos de seed_nomina_defaults (anon y authenticated: false)
select has_function_privilege('anon', 'public.seed_nomina_defaults(uuid)', 'EXECUTE') as anon,
       has_function_privilege('authenticated', 'public.seed_nomina_defaults(uuid)', 'EXECUTE') as authenticated;

\echo == 7. Idempotencia: segunda aplicación no duplica (ver total abajo igual al de antes)
select count(*) as total_filas_2027 from public.isr_escalas where anio = 2027;
