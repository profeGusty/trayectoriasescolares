-- ============================================================================
-- OPTIMIZACIONES OPCIONALES ( Rendimiento )
-- Ejecutar SOLO si la base tiene muchos registros y notás lentitud.
-- No cambia el comportamiento de la app: solo agrega índices.
-- Es seguro ejecutarlo (usa IF NOT EXISTS y no borra nada).
-- ============================================================================

-- 1) Búsqueda por DNI / apellido / nombre usa ILIKE '%termino%'.
--    Un índice B-tree normal NO ayuda con el '%' delantero; para eso hace falta
--    un índice trigram. Solo tiene sentido si hay cientos de alumnos.
CREATE EXTENSION IF NOT EXISTS pg_trgm;

CREATE INDEX IF NOT EXISTS idx_estudiantes_dni_trgm
    ON public.estudiantes USING gin (dni gin_trgm_ops);
CREATE INDEX IF NOT EXISTS idx_estudiantes_nombre_trgm
    ON public.estudiantes USING gin (nombre gin_trgm_ops);
CREATE INDEX IF NOT EXISTS idx_estudiantes_apellido_trgm
    ON public.estudiantes USING gin (apellido gin_trgm_ops);

-- 2) Para el listado combinado del PDF: recursadas se filtra por
--    curso_recursada + materia (ILIKE). Índice compuesto + trigram en materia.
CREATE INDEX IF NOT EXISTS idx_recursadas_curso_materia
    ON public.recursadas (curso_recursada, materia);
CREATE INDEX IF NOT EXISTS idx_recursadas_materia_trgm
    ON public.recursadas USING gin (materia gin_trgm_ops);

-- 3) Ordenar boletines por materia (se usa en el RPC y en reportes).
CREATE INDEX IF NOT EXISTS idx_boletines_materia_estudiante
    ON public.boletines (materia_id, estudiante_id);

-- 4) Intensificaciones / recursadas ordenadas por id dentro de cada alumno.
CREATE INDEX IF NOT EXISTS idx_intensificaciones_est_id
    ON public.intensificaciones (estudiante_id, id);
CREATE INDEX IF NOT EXISTS idx_recursadas_est_id
    ON public.recursadas (estudiante_id, id);

-- 5) Actualizar estadísticas para que el planificador de Postgres use los índices.
ANALYZE public.estudiantes;
ANALYZE public.materias;
ANALYZE public.boletines;
ANALYZE public.intensificaciones;
ANALYZE public.recursadas;

-- ============================================================================
-- VERIFICAR QUE LOS ÍNDICES SE CREARON
--   SELECT indexname FROM pg_indexes
--   WHERE schemaname = 'public' AND tablename = 'estudiantes';
-- ============================================================================
