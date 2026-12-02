# 🎓 Sistema de Trayectorias Escolares — EEST N°5

Aplicación web estática (HTML + CSS + JavaScript puro) para que los estudiantes consulten su trayectoria escolar (boletín, mesa examinadora, recursadas y observaciones) ingresando su DNI, y para que el personal escolar (preceptoras/admin) gestione los datos desde un panel privado.

> **Ciclo 2027:** la antigua "Intensificación" fue reemplazada por **Mesa Examinadora**
> (periodos: agosto, diciembre y marzo). Cada mesa se registra como *pendiente* y luego
> se edita con estado *aprobada*, nota y fecha de examen. Las notas aprobadas se
> reflejan en el boletín del estudiante. Máximo 5 materias en total por estudiante.

Usa **Supabase** como base de datos (Postgres) y proveedor de autenticación. No requiere servidor propio: se puede publicar en cualquier hosting estático (Netlify, Vercel, GitHub Pages, etc.).

---

## 📁 Estructura del proyecto

```
APPTRAYECTORIA/
├── index.html              # Portal de acceso (consulta por DNI + login del personal)
├── alumno.html             # Vista de trayectoria del estudiante
├── panel.html              # Panel de gestión del personal
├── css/
│   ├── estilos.css         # Estilos generales
│   ├── trayectoria.css     # Estilos de la vista del estudiante (+ reglas de impresión/PDF)
│   └── panel.css           # Estilos del panel de gestión
├── js/
│   ├── conexion.js         # Configuración del cliente Supabase (URL + anon key)
│   ├── toast.js            # Notificaciones de éxito (sin bloquear la pantalla)
│   ├── auth.js             # Login del personal
│   ├── alumno.js           # Verificación del DNI en el portal
│   ├── alumno-vista.js     # Carga y renderizado de la trayectoria del estudiante
│   ├── panel.js            # Toda la lógica del panel de gestión
│   ├── reporte-notas.js    # Generación de PDF de planilla por materia
│   └── boletin-pdf.js      # Exportación de boletín individual por estudiante
├── img/
│   └── LOGO2.webp          # Logo institucional
└── supabase/
    ├── esquema.sql         # Esquema completo de tablas (crear desde cero)
    ├── seguridad.sql       # RLS + función RPC de consulta segura  ⚠️ EJECUTAR
    ├── verificacion.sql    # Consultas de prueba para validar la instalación
    ├── optimizaciones.sql  # Índices opcionales para bases grandes
    ├── migracion_mesas_examinadoras.sql  ← EJECUTAR si vienes del esquema viejo
    ├── reparar_mesas.sql                  ← reparación si la migración se cortó
    └── agregar_curso_materia_mesas.sql    ← EJECUTAR para el autocompletar con curso
```

---

## 🚀 Instalación (paso a paso)

### 1. Crear el proyecto en Supabase
1. Entrá a [supabase.com](https://supabase.com) y creá un proyecto nuevo.
2. Guardá la **URL del proyecto** y la **anon key** (`Project Settings → API`).

### 2. Crear las tablas
1. En el dashboard, abrí **SQL Editor → New query**.
2. Pegá todo el contenido de `supabase/esquema.sql` y hacé clic en **Run**.
   - Esto crea las 6 tablas, sus claves primarias/foráneas y datos de ejemplo de cursos (si aplica).
   - Si ya tenés las tablas creadas, **saltate este paso** (el script usa `CREATE TABLE IF NOT EXISTS`, así que es seguro ejecutarlo igual).
   - **Si vienes del esquema anterior (con `intensificaciones`):** ejecutá en su lugar `supabase/migracion_mesas_examinadoras.sql`. ⚠️ Borra los datos viejos de intensificaciones, renombra la tabla a `mesas_examinadoras`, agrega las columnas nuevas y actualiza la RPC `consultar_trayectoria`. Después ejecutá `seguridad.sql` (ya actualizado para el nuevo esquema).

### 3. Activar la seguridad (⚠️ OBLIGATORIO)
1. Nuevamente en **SQL Editor → New query**.
2. Pegá todo el contenido de `supabase/seguridad.sql` y hacé clic en **Run**.
   - Esto activa RLS, crea las políticas para el personal y la función `consultar_trayectoria`.
3. Probalo con:
   ```sql
   SELECT public.consultar_trayectoria('45678912');
   ```
   Debe devolver `{"encontrado": false}` si el DNI no existe, o un JSON con los datos si existe.

> **Sin este paso, la consulta del estudiante no funciona** (la app llama a la RPC).

### 4. Crear usuarios del personal
1. En **Authentication → Users → Add user**, cargá el email y contraseña de cada preceptora/admin.
2. En la tabla `perfiles_personal`, insertá una fila con el mismo `id` del usuario:
   ```sql
   INSERT INTO public.perfiles_personal (id, rol)
   VALUES ('UUID_DEL_USUARIO', 'admin');
   ```
   El `id` debe ser exactamente el `uuid` que muestra Supabase en Authentication. Roles sugeridos: `admin` / `preceptora`.
   > Si no hacés esto, el login dirá: *"Usuario autenticado, pero no se encontró un rol asignado"*.

### 5. Configurar la conexión en el frontend
Editá `js/conexion.js` y reemplazá los valores por los de tu proyecto:
```js
const SUPABASE_URL = "https://TU-PROYECTO.supabase.co";
const SUPABASE_ANON_KEY = "TU_ANON_KEY";
```

> La anon key es pública y está bien que esté en el código. La seguridad real la dan las políticas RLS del paso 3. **Nunca pongas la `service_role` key en el frontend.**

### 6. Publicar
Subí toda la carpeta a cualquier hosting estático.ej.:
- **Netlify / Vercel**: arrastrá la carpeta.
- **GitHub Pages**: subí el repo y activá Pages desde `Settings`.
- Probá localmente con `npx serve` o la extensión *Live Server* de VS Code (no abras el HTML con doble clic, porque Supabase puede requerir `http://`).

---

## 🗄️ Esquema de la base de datos

| Tabla | Columnas principales | Descripción |
|---|---|---|
| `perfiles_personal` | `id` (uuid, FK → auth.users), `rol` (text) | Roles del personal que puede loguearse |
| `estudiantes` | `id`, `apellido`, `nombre`, `dni` (único), `curso_actual`, `observaciones` | Ficha de cada estudiante |
| `materias` | `id`, `nombre_materia`, `siglas`, `curso` | Materias por curso/año |
| `boletines` | `id`, `estudiante_id` (FK), `materia_id` (FK), `primer_informe`, `primer_cuatrimestre`, `segundo_informe`, `segundo_cuatrimestre`, `nota_anual`, `nota_final` | Calificaciones. Clave única `(estudiante_id, materia_id)` |
| `mesas_examinadoras` | `id`, `estudiante_id` (FK), `materia`, `curso_materia`, `periodo` (agosto/diciembre/marzo), `estado` (pendiente/aprobada), `fecha_examen`, `nota` | Materias en condición de mesa examinadora (máx. 5 por estudiante) |
| `recursadas` | `id`, `estudiante_id` (FK), `materia`, `curso_recursada`, `dia`, `horario` | Materias que recursa en otro curso |

**Tipos de notas:**
- `primer_informe` / `segundo_informe`: valores cualitativos `TEA`, `TEP`, `TED` (o vacío).
- El resto: números enteros del `1` al `10` (o `NULL` si sin calificar).

**Cursos válidos:** `1ro 1ra` … `7mo 3ra` (21 combinaciones) y `EGRESADO` (solo para gestión).

---

## 🔐 Modelo de seguridad

- **Visitantes (anon):** solo pueden ejecutar la RPC `consultar_trayectoria(p_dni)`. No pueden leer tablas directamente (RLS bloquea todo acceso).
- **Personal (authenticated con perfil):** tiene acceso total a las tablas para gestionar estudiantes, materias y notas.
- **Cierre automático de sesión:** 20 minutos de inactividad.
- **Protección de historial:** usar "atrás/adelante" del navegador exige volver a loguearse (pensado para computadoras compartidas).
- **XSS:** todos los datos se escapean con `escapeHTML()` antes de insertarse en el DOM.
- **Notificaciones:** los mensajes de éxito usan *toasts* (`toast.js`) que no bloquean la pantalla; los errores y confirmaciones siguen con `alert()`/`confirm()`.

---

## 🧩 Funcionalidades del panel

- Registrar / modificar / eliminar estudiantes.
- Buscador por DNI, apellido o nombre, con filtro por curso.
- Alta y baja de materias por curso.
- Carga de boletín por estudiante (informes cualitativos + notas numéricas).
- **Carga masiva de notas** por curso + materia + periodo (con `upsert`).
- **Ver/Modificar estudiantes por curso** (cambio de curso masivo; regenera el boletín automáticamente).
- **Mesa Examinadora** (reemplaza a intensificaciones): alta de materia + periodo (máx. 5 en total), y edición posterior con estado (pendiente/aprobada), nota y fecha de examen. Una vez aprobada, esa materia no puede rendirse en otro periodo.
  - El campo materia es un **combobox con desplegable y búsqueda**: al hacer clic se abre con **todas** las materias existentes y mientras escribís filtra por nombre o curso (sin diferenciar tildes). Se navega con ↑/↓, Enter y Esc. La materia a rendir es de un ciclo anterior al curso actual del estudiante, por eso se listan todas. Se guarda también el `curso_materia` de origen, que se muestra en la trayectoria del estudiante y en el PDF.
  - Cada mesa tiene sus campos **deshabilitados** hasta que se presiona **✏️ Editar**. Los botones **Eliminar / Editar / Guardar** están juntos en una fila horizontal (también en móvil). El periodo queda bloqueado una vez aprobada.
- Desde la ficha del estudiante, **"Ver trayectoria del estudiante"** abre su trayectoria con `origen=panel`; el botón **Volver** regresa al panel con la sesión del administrador activa y el estudiante aún seleccionado. Si la trayectoria se abrió desde el inicio, Volver va al `index.html`.
- Alta de recursadas (máx. 5, con horarios de uno o dos bloques).
- Observaciones por estudiante.
- **Reporte PDF** de planilla de calificaciones por materia (jsPDF + AutoTable, formato institucional, 35 filas).
- **Exportar boletín individual por estudiante** (`boletin-pdf.js`): desde la ficha del estudiante se descarga un PDF con logo, datos, tabla de notas, observaciones, fecha y firma. Incluye además un acceso directo "Ver trayectoria del estudiante".
- Vista del estudiante con opción de **Guardar como PDF** desde el navegador.

---

## ✅ Verificación y optimización

Una vez ejecutado `seguridad.sql`, corré **`supabase/verificacion.sql`** en el SQL Editor:
comprueba en un solo lugar que RLS esté activo, que la RPC exista, que los perfiles
estén completos y que no haya datos huérfanos. Es el chequeo recomendado después
de cualquier cambio en la base.

Si la base tiene muchos estudiantes y la búsqueda o los reportes van lentos, ejecutá
**`supabase/optimizaciones.sql`**. Solo agrega índices (no modifica datos ni
cambia el comportamiento de la app).

## 🛠️ Solución de problemas

| Síntoma | Causa probable | Solución |
|---|---|---|
| "Error al consultar el estudiante" al buscar un DNI | Falta la RPC | Ejecutá `supabase/seguridad.sql` |
| Login dice "no se encontró un rol" | Falta fila en `perfiles_personal` | Insertá el perfil con el mismo `id` del usuario |
| Elante no muestra materias | No hay materias cargadas para ese curso | Cargá materias desde el panel |
| Cambios no se ven en el navegador | Caché | Los scripts usan `?v=3`; subí el número si volvés a modificar |
| "Acceso denegado" al entrar al panel | Sesión expirada o inactividad | Volvé a loguearse desde `index.html` |

---

## 📄 Notas finales

- Los logos y el PDF usan recursos embebidos para no depender de rutas relativas al generar reportes.
- El proyecto fue optimizado para **computadoras compartidas de la escuela** (cierre por inactividad y control de historial).
- Para dudas o cambios, modificá los archivos de `js/` y aumentá el parámetro `?v=` en los HTML para forzar la recarga en los navegadores de los usuarios.
