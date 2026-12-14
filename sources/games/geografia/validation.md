# Verificación del traslado

- Migración ensayada en PostgreSQL 18 local descartable `geography_test` con
  contrato mínimo de Auth/Player/Group. Sin datos de producción ni migraciones remotas.
- `supabase/tests/geography.sql`: aislamiento entre grupos y jugadores, claves
  privadas, 24/24, incompletos, práctica inmutable, repaso, versiones e idempotencia.
- Smoke Chromium 390×844 con RPC real de esa base y transporte Supabase interceptado
  localmente: estudio, práctica, pausa/reanudación, revisión con pendientes, edición,
  foco inicial/restaurado y Escape. No acredita login remoto ni PostgREST productivo.
- El recorrido productivo comprobará integración Auth/PostgREST después de aplicar
  la migración autorizada. Usar jugadores ficticios solo si se autoriza y limpiarlos
  al terminar; no modificar sesiones ni perfiles reales para crear fixtures.
- WebKit y teléfono físico dispensados para este traslado según el alcance aprobado.

Ejecutar SQL solo en un destino local descartable preparado con el contrato de
plataforma; el archivo contiene transacción y rollback. Las pruebas fallan con
`ON_ERROR_STOP=1` si cualquier invariante no se cumple.
