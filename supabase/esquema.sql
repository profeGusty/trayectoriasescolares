-- ============================================================================
-- ESQUEMA COMPLETO DE LA BASE DE DATOS - SISTEMA DE TRAYECTORIAS ESCOLARES
-- Ejecutar en el SQL Editor de Supabase (Dashboard -> SQL Editor -> New query)
--
-- Es seguro ejecutarlo aunque las tablas ya existan: usa IF NOT EXISTS en
-- tablas y constraints. No borra ni modifica datos existentes.
-- ============================================================================

-- ----------------------------------------------------------------------------
-- EXTENSIÓN NECESARIA PARA GENERAR UUIDs
-- ----------------------------------------------------------------------------
CREATE EXTENSION IF NOT EXISTS "pgcrypto";

-- ----------------------------------------------------------------------------
-- 1) PERFILES DEL PERSONAL (roles de quienes pueden loguearse)
--    El id coincide con auth.users.id de Supabase Auth.
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.perfiles_personal (
    id   uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
    rol  text NOT NULL DEFAULT 'preceptora'
);

-- ----------------------------------------------------------------------------
-- 2) ESTUDIANTES
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.estudiantes (
    id             uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    apellido       text NOT NULL,
    nombre         text NOT NULL,
    dni            text NOT NULL,
    curso_actual   text NOT NULL,
    observaciones  text,
    created_at     timestamptz NOT NULL DEFAULT now()
);

-- DNI único (evita duplicados; el código maneja el error 23505)
DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint WHERE conname = 'estudiantes_dni_key'
    ) THEN
        ALTER TABLE public.estudiantes ADD CONSTRAINT estudiantes_dni_key UNIQUE (dni);
    END IF;
END $$;

-- ----------------------------------------------------------------------------
-- 3) MATERIAS (por curso)
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.materias (
    id             uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    nombre_materia text NOT NULL,
    siglas         text,
    curso          text NOT NULL,
    created_at     timestamptz NOT NULL DEFAULT now()
);

-- ----------------------------------------------------------------------------
-- 4) BOLETINES (calificaciones por estudiante y materia)
--    Clave única compuesta para poder hacer upsert por (estudiante, materia).
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.boletines (
    id                    uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    estudiante_id         uuid NOT NULL REFERENCES public.estudiantes(id) ON DELETE CASCADE,
    materia_id            uuid NOT NULL REFERENCES public.materias(id) ON DELETE CASCADE,
    primer_informe        text,
    primer_cuatrimestre   integer CHECK (primer_cuatrimestre IS NULL OR primer_cuatrimestre BETWEEN 1 AND 10),
    segundo_informe       text,
    segundo_cuatrimestre  integer CHECK (segundo_cuatrimestre IS NULL OR segundo_cuatrimestre BETWEEN 1 AND 10),
    nota_anual            integer CHECK (nota_anual IS NULL OR nota_anual BETWEEN 1 AND 10),
    nota_final            integer CHECK (nota_final IS NULL OR nota_final BETWEEN 1 AND 10),
    created_at            timestamptz NOT NULL DEFAULT now()
);

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint WHERE conname = 'boletines_estudiante_materia_key'
    ) THEN
        ALTER TABLE public.boletines
            ADD CONSTRAINT boletines_estudiante_materia_key UNIQUE (estudiante_id, materia_id);
    END IF;
END $$;

-- ----------------------------------------------------------------------------
-- 5) MESAS EXAMINADORAS (reemplaza a intensificaciones desde el ciclo 2027)
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.mesas_examinadoras (
    id             uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    estudiante_id  uuid NOT NULL REFERENCES public.estudiantes(id) ON DELETE CASCADE,
    materia        text NOT NULL,
    curso_materia  text,
    periodo        text NOT NULL DEFAULT 'agosto' CHECK (periodo IN ('agosto', 'diciembre', 'marzo')),
    estado         text NOT NULL DEFAULT 'pendiente' CHECK (estado IN ('pendiente', 'aprobada')),
    fecha_examen   date,
    nota           integer CHECK (nota IS NULL OR nota BETWEEN 1 AND 10),
    created_at     timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT mesas_aprobada_completa_check CHECK (
        (estado = 'pendiente' AND fecha_examen IS NULL AND nota IS NULL)
        OR
        (estado = 'aprobada' AND fecha_examen IS NOT NULL AND nota IS NOT NULL)
    )
);

-- ----------------------------------------------------------------------------
-- 6) RECURSADAS
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.recursadas (
    id               uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    estudiante_id    uuid NOT NULL REFERENCES public.estudiantes(id) ON DELETE CASCADE,
    materia          text NOT NULL,
    curso_recursada  text NOT NULL,
    dia              text,
    horario          text,
    created_at       timestamptz NOT NULL DEFAULT now()
);

-- ----------------------------------------------------------------------------
-- ÍNDICES PARA MEJORAR LAS CONSULTAS MÁS FRECUENTES
-- ----------------------------------------------------------------------------
CREATE INDEX IF NOT EXISTS idx_boletines_estudiante ON public.boletines(estudiante_id);
CREATE INDEX IF NOT EXISTS idx_boletines_materia    ON public.boletines(materia_id);
CREATE INDEX IF NOT EXISTS idx_mesas_est ON public.mesas_examinadoras(estudiante_id);
CREATE INDEX IF NOT EXISTS idx_recursadas_est       ON public.recursadas(estudiante_id);
CREATE INDEX IF NOT EXISTS idx_estudiantes_curso    ON public.estudiantes(curso_actual);
CREATE INDEX IF NOT EXISTS idx_materias_curso       ON public.materias(curso);

-- ----------------------------------------------------------------------------
-- PERMISOS BÁSICOS PARA LOS ROLES DE SUPABASE
-- (El acceso real se controla con RLS en seguridad.sql)
-- ----------------------------------------------------------------------------
GRANT USAGE ON SCHEMA public TO anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA public TO authenticated;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA public TO anon, authenticated;

-- ============================================================================
-- NOTAS
-- - El frontend usa DEFAULT gen_random_uuid() para los ids, así que no hay que
--   enviar el id desde el código al insertar.
-- - Si tu base YA tenía las tablas con columnas distintas, revisá seguridad.sql
--   y los nombres de columnas usados en js/ antes de dar todo por correcto.
-- - Luego de este script, EJECUTÁ TAMBIÉN seguridad.sql.
-- ============================================================================
