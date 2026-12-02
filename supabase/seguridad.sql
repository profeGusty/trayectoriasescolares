-- ============================================================================
-- SCRIPT DE SEGURIDAD PARA EL SISTEMA DE TRAYECTORIAS ESCOLARES
-- Ejecutar en el SQL Editor de Supabase (Dashboard -> SQL Editor -> New query)
--
-- Qué hace:
--   1) Activa Row Level Security (RLS) en TODAS las tablas.
--   2) Crea políticas: SOLO usuarios autenticados del personal (perfiles_personal)
--      pueden leer/escribir las tablas de gestión.
--   3) Crea una función RPC `consultar_trayectoria(p_dni)` con SECURITY DEFINER
--      que permite a cualquier visitante (anon) consultar la trayectoria de un
--      DNI, pero DEVUELVE ÚNICAMENTE LOS DATOS DE ESE ALUMNO. Es el único acceso
--      público permitido, y está acotado a lo que la función devuelve.
--
-- IMPORTANTE: revisá los nombres de tablas/columnas y ajustalos si difieren.
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 1) ACTIVAR RLS EN TODAS LAS TABLAS
-- ----------------------------------------------------------------------------
ALTER TABLE public.estudiantes      ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.materias         ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.boletines        ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.mesas_examinadoras ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.recursadas       ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.perfiles_personal ENABLE ROW LEVEL SECURITY;

-- ----------------------------------------------------------------------------
-- 2) POLÍTICAS PARA EL PERSONAL (usuario autenticado con perfil)
--    El panel usa el token del usuario logueado, así que estas políticas se
--    evalúan con auth.uid(). Creamos una función auxiliar para no repetir la
--    comprobación en cada política.
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.es_personal_autorizado()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
    SELECT EXISTS (
        SELECT 1 FROM public.perfiles_personal
        WHERE id = auth.uid()
    );
$$;

-- perfiles_personal: cada usuario ve SOLO su propio perfil
DROP POLICY IF EXISTS "perfil_propio" ON public.perfiles_personal;
CREATE POLICY "perfil_propio" ON public.perfiles_personal
    FOR SELECT TO authenticated
    USING (id = auth.uid());

-- estudios / materias / boletines / mesas_examinadoras / recursadas:
-- acceso total solo para personal autorizado.
DROP POLICY IF EXISTS "personal_estudiantes" ON public.estudiantes;
CREATE POLICY "personal_estudiantes" ON public.estudiantes
    FOR ALL TO authenticated
    USING (public.es_personal_autorizado())
    WITH CHECK (public.es_personal_autorizado());

DROP POLICY IF EXISTS "personal_materias" ON public.materias;
CREATE POLICY "personal_materias" ON public.materias
    FOR ALL TO authenticated
    USING (public.es_personal_autorizado())
    WITH CHECK (public.es_personal_autorizado());

DROP POLICY IF EXISTS "personal_boletines" ON public.boletines;
CREATE POLICY "personal_boletines" ON public.boletines
    FOR ALL TO authenticated
    USING (public.es_personal_autorizado())
    WITH CHECK (public.es_personal_autorizado());

DROP POLICY IF EXISTS "personal_mesas_examinadoras" ON public.mesas_examinadoras;
CREATE POLICY "personal_mesas_examinadoras" ON public.mesas_examinadoras
    FOR ALL TO authenticated
    USING (public.es_personal_autorizado())
    WITH CHECK (public.es_personal_autorizado());

DROP POLICY IF EXISTS "personal_recursadas" ON public.recursadas;
CREATE POLICY "personal_recursadas" ON public.recursadas
    FOR ALL TO authenticated
    USING (public.es_personal_autorizado())
    WITH CHECK (public.es_personal_autorizado());

-- ----------------------------------------------------------------------------
-- 3) RPC PÚBLICA PARA LA CONSULTA DEL ALUMNO
--    Devuelve un JSON con: datos del alumno, mesas examinadoras, recursadas y
--    boletín (con el nombre de materia). Se invoca con:
--        supabaseCliente.rpc('consultar_trayectoria', { p_dni: '45678912' })
--    Como es SECURITY DEFINER, se ejecuta con los permisos del dueño de la
--    función (postgres) y no depende de políticas RLS para la lectura. Aun así,
--    está acotada: SOLO devuelve lo correspondiente al DNI recibido.
--
--    El parámetro se compara como TEXTO para evitar problemas con DNIs que
--    empiezan con 0 (aunque el patrón del formulario exige 7-8 dígitos).
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.consultar_trayectoria(p_dni text)
RETURNS json
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_alumno_id       public.estudiantes.id%TYPE;  -- mismo tipo que la columna (uuid o integer)
    v_alumno          json;
    v_mesas           json;
    v_recursadas       json;
    v_boletin          json;
BEGIN
    -- Validación básica del DNI (7 u 8 dígitos)
    IF p_dni IS NULL OR p_dni !~ '^[0-9]{7,8}$' THEN
        RETURN json_build_object('encontrado', false);
    END IF;

    -- 1) Datos del alumno. Guardamos el id en su tipo nativo para usarlo en los
    --    joins (evita problemas si la columna es integer en vez de uuid).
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

    -- 2) Mesas examinadoras de ese alumno
    SELECT COALESCE(json_agg(json_build_object(
        'materia',      me.materia,
        'curso_materia', me.curso_materia,
        'periodo',      me.periodo,
        'estado',       me.estado,
        'fecha_examen', me.fecha_examen,
        'nota',         me.nota
    ) ORDER BY me.id), '[]'::json)
    INTO v_mesas
    FROM public.mesas_examinadoras me
    WHERE me.estudiante_id = v_alumno_id;

    -- 3) Recursadas de ese alumno
    SELECT COALESCE(json_agg(json_build_object(
        'materia',         r.materia,
        'curso_recursada', r.curso_recursada,
        'dia',             r.dia,
        'horario',         r.horario
    ) ORDER BY r.id), '[]'::json)
    INTO v_recursadas
    FROM public.recursadas r
    WHERE r.estudiante_id = v_alumno_id;

    -- 4) Boletín con el nombre de la materia (join)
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
        'encontrado',        true,
        'alumno',            v_alumno,
        'mesas',             v_mesas,
        'recursadas',        v_recursadas,
        'boletin',           v_boletin
    );
END;
$$;

-- La función debe poder ser ejecutada por el rol anon (visitantes) y por
-- authenticated (el panel también podría usarla si se quisiera).
GRANT EXECUTE ON FUNCTION public.consultar_trayectoria(text) TO anon, authenticated;

-- Permisos mínimos de lectura para la función (SECURITY DEFINER ya usa al dueño,
-- pero esto documenta la intención y evita sorpresas si se cambia a INVOKER).
GRANT SELECT ON public.estudiantes, public.materias, public.boletines,
               public.mesas_examinadoras, public.recursadas
    TO postgres;

-- ----------------------------------------------------------------------------
-- 5) (OPCIONAL) Verificación rápida
--    Ejecutá esto en el SQL Editor para probar:
--      SELECT public.consultar_trayectoria('45678912');
-- ----------------------------------------------------------------------------
