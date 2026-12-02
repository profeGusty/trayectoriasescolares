-- ============================================================================
-- MIGRACIÓN: INTENSIFICACIONES -> MESAS EXAMINADORAS (CICLO 2027)
-- ============================================================================
-- Qué hace:
--   1) Vacia la tabla intensificaciones (los datos 2025 ya no se necesitan).
--   2) La renombra a mesas_examinadoras.
--   3) Agrega columnas: periodo, estado, fecha_examen, nota.
--   4) Recrea las políticas RLS con el nuevo nombre de tabla.
--   5) Reemplaza la RPC consultar_trayectoria para devolver las mesas con
--      materia, periodo, estado, nota y fecha_examen.
--
-- ⚠️ EJECUTAR EN EL SQL EDITOR DE SUPABASE.
-- ⚠️ Esto BORRA todos los registros de intensificaciones. No es reversible.
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 1) VACIAR Y RENOMBRAR LA TABLA
-- ----------------------------------------------------------------------------
TRUNCATE TABLE public.intensificaciones;

ALTER TABLE public.intensificaciones RENAME TO mesas_examinadoras;

-- ----------------------------------------------------------------------------
-- 2) NUEVAS COLUMNAS
--    - periodo: agosto / diciembre / marzo
--    - estado: pendiente (al alta) -> aprobada (luego de rendir)
--    - fecha_examen / nota: se cargan solo al aprobar
-- ----------------------------------------------------------------------------
ALTER TABLE public.mesas_examinadoras
    ADD COLUMN IF NOT EXISTS periodo      text NOT NULL DEFAULT 'agosto',
    ADD COLUMN IF NOT EXISTS estado       text NOT NULL DEFAULT 'pendiente',
    ADD COLUMN IF NOT EXISTS fecha_examen date,
    ADD COLUMN IF NOT EXISTS nota         integer;

-- Restricciones (las creamos solo si no existen, para poder re-ejecutar el script)
DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'mesas_periodo_check') THEN
        ALTER TABLE public.mesas_examinadoras
            ADD CONSTRAINT mesas_periodo_check
            CHECK (periodo IN ('agosto', 'diciembre', 'marzo'));
    END IF;

    IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'mesas_estado_check') THEN
        ALTER TABLE public.mesas_examinadoras
            ADD CONSTRAINT mesas_estado_check
            CHECK (estado IN ('pendiente', 'aprobada'));
    END IF;

    IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'mesas_nota_check') THEN
        ALTER TABLE public.mesas_examinadoras
            ADD CONSTRAINT mesas_nota_check
            CHECK (nota IS NULL OR nota BETWEEN 1 AND 10);
    END IF;

    -- Si está aprobada, fecha y nota son obligatorias; si está pendiente, van vacías.
    IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'mesas_aprobada_completa_check') THEN
        ALTER TABLE public.mesas_examinadoras
            ADD CONSTRAINT mesas_aprobada_completa_check
            CHECK (
                (estado = 'pendiente' AND fecha_examen IS NULL AND nota IS NULL)
                OR
                (estado = 'aprobada' AND fecha_examen IS NOT NULL AND nota IS NOT NULL)
            );
    END IF;
END $$;

-- Las columnas viejas 'dia' y 'horario' ya no se usan. Las dejamos (no rompen
-- nada) pero el sistema deja de cargarlas. Si querés eliminarlas, descomentá:
-- ALTER TABLE public.mesas_examinadoras DROP COLUMN IF EXISTS dia;
-- ALTER TABLE public.mesas_examinadoras DROP COLUMN IF EXISTS horario;

-- ----------------------------------------------------------------------------
-- 3) RLS SOBRE LA TABLA RENOMBRADA
--    Al renombrar, PostgreSQL conserva el nombre viejo en las políticas. Las
--    borramos y creamos una nueva con el nombre correcto.
-- ----------------------------------------------------------------------------
DROP POLICY IF EXISTS "personal_intensificaciones" ON public.mesas_examinadoras;
CREATE POLICY "personal_mesas_examinadoras" ON public.mesas_examinadoras
    FOR ALL TO authenticated
    USING (public.es_personal_autorizado())
    WITH CHECK (public.es_personal_autorizado());

-- ----------------------------------------------------------------------------
-- 4) REEMPLAZAR LA RPC consultar_trayectoria
--    Igual que antes, pero el bloque de intensificaciones se convierte en mesas
--    examinadoras con los campos nuevos.
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.consultar_trayectoria(p_dni text)
RETURNS json
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_alumno_id       public.estudiantes.id%TYPE;
    v_alumno          json;
    v_mesas           json;
    v_recursadas      json;
    v_boletin         json;
BEGIN
    IF p_dni IS NULL OR p_dni !~ '^[0-9]{7,8}$' THEN
        RETURN json_build_object('encontrado', false);
    END IF;

    SELECT e.id,
           json_build_object(
               'id',            e.id,
               'apellido',      e.apellido,
               'nombre',        e.nombre,
               'dni',           e.dni,
               'curso_actual',  e.curso_actual,
               'observaciones', e.observaciones
           )
    INTO v_alumno_id, v_alumno
    FROM public.estudiantes e
    WHERE e.dni = p_dni
    LIMIT 1;

    IF v_alumno_id IS NULL THEN
        RETURN json_build_object('encontrado', false);
    END IF;

    -- Mesas examinadoras (antes intensificaciones)
    SELECT COALESCE(json_agg(json_build_object(
        'materia',      me.materia,
        'periodo',      me.periodo,
        'estado',       me.estado,
        'fecha_examen', me.fecha_examen,
        'nota',         me.nota
    ) ORDER BY me.id), '[]'::json)
    INTO v_mesas
    FROM public.mesas_examinadoras me
    WHERE me.estudiante_id = v_alumno_id;

    -- Recursadas (sin cambios)
    SELECT COALESCE(json_agg(json_build_object(
        'materia',         r.materia,
        'curso_recursada', r.curso_recursada,
        'dia',             r.dia,
        'horario',         r.horario
    ) ORDER BY r.id), '[]'::json)
    INTO v_recursadas
    FROM public.recursadas r
    WHERE r.estudiante_id = v_alumno_id;

    -- Boletín (sin cambios)
    SELECT COALESCE(json_agg(json_build_object(
        'nombre_materia',        m.nombre_materia,
        'primer_informe',        b.primer_informe,
        'primer_cuatrimestre',   b.primer_cuatrimestre,
        'segundo_informe',       b.segundo_informe,
        'segundo_cuatrimestre',  b.segundo_cuatrimestre,
        'nota_anual',            b.nota_anual,
        'nota_final',            b.nota_final
    ) ORDER BY m.nombre_materia), '[]'::json)
    INTO v_boletin
    FROM public.boletines b
    LEFT JOIN public.materias m ON m.id = b.materia_id
    WHERE b.estudiante_id = v_alumno_id;

    RETURN json_build_object(
        'encontrado',   true,
        'alumno',       v_alumno,
        'mesas',        v_mesas,
        'recursadas',   v_recursadas,
        'boletin',      v_boletin
    );
END;
$$;

GRANT EXECUTE ON FUNCTION public.consultar_trayectoria(text) TO anon, authenticated;

-- ----------------------------------------------------------------------------
-- 5) VERIFICACIÓN RÁPIDA (ejecutar después)
--    SELECT public.consultar_trayectoria('UN_DNI_REAL');
--    Debe traer la clave "mesas" en lugar de "intensificaciones".
-- ============================================================================
