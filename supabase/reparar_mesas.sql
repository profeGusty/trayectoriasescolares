-- ============================================================================
-- REPARACIÓN: tabla mesas_examinadoras ya renombrada, pero con columnas viejas
-- (dia / horario NOT NULL) y sin las columnas nuevas.
-- Ejecutar en el SQL Editor. Seguro: no borra datos (la tabla está vacía).
-- ============================================================================

-- 1) Hacer opcionales las columnas viejas que ya no se usan
ALTER TABLE public.mesas_examinadoras ALTER COLUMN dia DROP NOT NULL;
ALTER TABLE public.mesas_examinadoras ALTER COLUMN horario DROP NOT NULL;

-- 2) Agregar las columnas nuevas (si faltan)
ALTER TABLE public.mesas_examinadoras
    ADD COLUMN IF NOT EXISTS periodo      text NOT NULL DEFAULT 'agosto',
    ADD COLUMN IF NOT EXISTS estado       text NOT NULL DEFAULT 'pendiente',
    ADD COLUMN IF NOT EXISTS fecha_examen date,
    ADD COLUMN IF NOT EXISTS nota         integer;

-- 3) Constraints (si no existen)
DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'mesas_periodo_check') THEN
        ALTER TABLE public.mesas_examinadoras
            ADD CONSTRAINT mesas_periodo_check CHECK (periodo IN ('agosto', 'diciembre', 'marzo'));
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'mesas_estado_check') THEN
        ALTER TABLE public.mesas_examinadoras
            ADD CONSTRAINT mesas_estado_check CHECK (estado IN ('pendiente', 'aprobada'));
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'mesas_nota_check') THEN
        ALTER TABLE public.mesas_examinadoras
            ADD CONSTRAINT mesas_nota_check CHECK (nota IS NULL OR nota BETWEEN 1 AND 10);
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'mesas_aprobada_completa_check') THEN
        ALTER TABLE public.mesas_examinadoras
            ADD CONSTRAINT mesas_aprobada_completa_check CHECK (
                (estado = 'pendiente' AND fecha_examen IS NULL AND nota IS NULL)
                OR
                (estado = 'aprobada' AND fecha_examen IS NOT NULL AND nota IS NOT NULL)
            );
    END IF;
END $$;

-- 4) Asegurar que la RPC devuelva los campos nuevos (la re-creamos igual que en migración)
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
               'id', e.id, 'apellido', e.apellido, 'nombre', e.nombre,
               'dni', e.dni, 'curso_actual', e.curso_actual,
               'observaciones', e.observaciones
           )
    INTO v_alumno_id, v_alumno
    FROM public.estudiantes e
    WHERE e.dni = p_dni
    LIMIT 1;

    IF v_alumno_id IS NULL THEN
        RETURN json_build_object('encontrado', false);
    END IF;

    SELECT COALESCE(json_agg(json_build_object(
        'materia', me.materia, 'periodo', me.periodo, 'estado', me.estado,
        'fecha_examen', me.fecha_examen, 'nota', me.nota
    ) ORDER BY me.id), '[]'::json)
    INTO v_mesas
    FROM public.mesas_examinadoras me
    WHERE me.estudiante_id = v_alumno_id;

    SELECT COALESCE(json_agg(json_build_object(
        'materia', r.materia, 'curso_recursada', r.curso_recursada,
        'dia', r.dia, 'horario', r.horario
    ) ORDER BY r.id), '[]'::json)
    INTO v_recursadas
    FROM public.recursadas r
    WHERE r.estudiante_id = v_alumno_id;

    SELECT COALESCE(json_agg(json_build_object(
        'nombre_materia', m.nombre_materia,
        'primer_informe', b.primer_informe, 'primer_cuatrimestre', b.primer_cuatrimestre,
        'segundo_informe', b.segundo_informe, 'segundo_cuatrimestre', b.segundo_cuatrimestre,
        'nota_anual', b.nota_anual, 'nota_final', b.nota_final
    ) ORDER BY m.nombre_materia), '[]'::json)
    INTO v_boletin
    FROM public.boletines b
    LEFT JOIN public.materias m ON m.id = b.materia_id
    WHERE b.estudiante_id = v_alumno_id;

    RETURN json_build_object(
        'encontrado', true, 'alumno', v_alumno, 'mesas', v_mesas,
        'recursadas', v_recursadas, 'boletin', v_boletin
    );
END;
$$;

GRANT EXECUTE ON FUNCTION public.consultar_trayectoria(text) TO anon, authenticated;

-- 5) Verificación rápida
SELECT column_name, data_type, is_nullable
FROM information_schema.columns
WHERE table_schema='public' AND table_name='mesas_examinadoras'
ORDER BY ordinal_position;
