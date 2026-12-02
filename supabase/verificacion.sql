-- ============================================================================
-- VERIFICACIÓN RÁPIDA DEL SISTEMA DE TRAYECTORIAS
-- Ejecutar todo junto en el SQL Editor de Supabase después de seguridad.sql.
-- Cada bloque es independiente: si uno muestra un problema, los demás siguen.
-- ============================================================================

-- 1) ¿Está activo RLS en todas las tablas?
--    Debe devolver "si" en las 6 filas. Si alguna dice "no", ejecutá seguridad.sql.
SELECT tablename,
       CASE WHEN rowsecurity THEN '✅ RLS activo' ELSE '❌ RLS desactivado' END AS estado
FROM pg_tables
WHERE schemaname = 'public'
  AND tablename IN ('estudiantes','materias','boletines',
                    'mesas_examinadoras','recursadas','perfiles_personal')
ORDER BY tablename;

-- 2) ¿Existe la función RPC y la pueden ejecutar anon/authenticated?
--    Debe devolver el nombre, los argumentos y el detalle de permisos (proacl).
--    Nota: los permisos de funciones viven en la columna "proacl" de pg_proc
--    (no existe una vista "pg_proc_acl").
SELECT p.proname AS funcion,
       pg_get_function_identity_arguments(p.oid) AS argumentos,
       pg_get_userbyid(p.proowner) AS propietario,
       p.proacl AS permisos_crudos,
       (SELECT string_agg(role.rolname, ', ' ORDER BY role.rolname)
          FROM aclexplode(p.proacl) AS acl
          JOIN pg_roles AS role ON role.oid = acl.grantee
         WHERE acl.privilege_type = 'EXECUTE') AS roles_con_execute
FROM pg_proc p
JOIN pg_namespace n ON n.oid = p.pronamespace
WHERE n.nspname = 'public' AND p.proname = 'consultar_trayectoria';

-- 3) Probar la RPC con un DNI real (reemplazá el valor)
--    Debe devolver {"encontrado": true, ...} con los datos del alumno
--    (la clave "mesas" reemplazó a "intensificaciones").
SELECT public.consultar_trayectoria('45678912');

-- 4) ¿Qué perfiles del personal existen?
--    Cada usuario de Auth que use el panel debe aparecer acá con un rol.
SELECT id, rol FROM public.perfiles_personal ORDER BY rol;

-- 5) Usuarios de Auth SIN perfil (si aparece alguno, el login dará error de rol)
SELECT u.id, u.email, '❌ falta perfil' AS problema
FROM auth.users u
LEFT JOIN public.perfiles_personal p ON p.id = u.id
WHERE p.id IS NULL;

-- 6) Conteo general de registros (para saber que hay datos cargados)
SELECT 'estudiantes' AS tabla, count(*) FROM public.estudiantes
UNION ALL SELECT 'materias',       count(*) FROM public.materias
UNION ALL SELECT 'boletines',      count(*) FROM public.boletines
UNION ALL SELECT 'mesas_examinadoras', count(*) FROM public.mesas_examinadoras
UNION ALL SELECT 'recursadas',     count(*) FROM public.recursadas;

-- 7) DNIs duplicados (debe devolver 0 filas; si no, hay datos sucios)
SELECT dni, count(*) AS cantidad
FROM public.estudiantes
GROUP BY dni
HAVING count(*) > 1;

-- 8) Boletines huérfanos (estudiante o materia eliminados): debe devolver 0
SELECT count(*) AS boletines_huerfanos
FROM public.boletines b
LEFT JOIN public.estudiantes e ON e.id = b.estudiante_id
LEFT JOIN public.materias m ON m.id = b.materia_id
WHERE e.id IS NULL OR m.id IS NULL;

-- ============================================================================
-- CÓMO INTERPRETARLO
--   - Todo en verde → el sistema está listo.
--   - Bloque 3 con "encontrado: false" → el DNI no existe o tiene otro formato.
--   - Bloque 5 con filas → insertá el perfil faltante (ver README).
--   - Bloque 7 u 8 con datos → limpiá duplicados/huérfanos antes de seguir.
-- ============================================================================
