// Escapa caracteres especiales de HTML para insertar datos de la base dentro de
// innerHTML sin riesgo de romper el marcado ni exponer a XSS. (Misma función que
// usa panel.js; se replica acá porque esta página no carga ese archivo.)
function escapeHTML(texto) {
    return String(texto ?? '')
        .replace(/&/g, '&amp;')
        .replace(/</g, '&lt;')
        .replace(/>/g, '&gt;')
        .replace(/"/g, '&quot;')
        .replace(/'/g, '&#39;');
}

// "Volver": si la trayectoria se abrió desde el panel del administrador,
// regresamos a panel.html (navegación directa, no history.back(), para no
// disparar la protección de historial que cierra la sesión). Si la abrió un
// estudiante desde el inicio, volvemos a index.html como siempre.
window.volverDesdeTrayectoria = function () {
    const origen = new URLSearchParams(window.location.search).get("origen");
    window.location.href = (origen === "panel") ? "panel.html" : "index.html";
};

document.addEventListener("DOMContentLoaded", async () => {
    // 1. Obtener el DNI desde los parámetros de la URL
    const parametros = new URLSearchParams(window.location.search);
    const dniEstudiante = parametros.get("dni");

    if (!dniEstudiante) {
        alert("Acceso denegado. No se especificó el DNI.");
        window.location.href = "index.html";
        return;
    }

    try {
        // 2. Traemos TODA la trayectoria a través de la RPC segura.
        const { data: respuesta, error } = await supabaseCliente.rpc('consultar_trayectoria', {
            p_dni: dniEstudiante
        });

        if (error) throw error;

        if (!respuesta || !respuesta.encontrado) {
            alert("Estudiante no encontrado.");
            window.location.href = "index.html";
            return;
        }

        const alumno = respuesta.alumno;
        const mesas = respuesta.mesas || [];
        const recursadas = respuesta.recursadas || [];
        const boletin = respuesta.boletin || [];

        // Renderizar datos del encabezado (textContent: sin riesgo de HTML)
        document.getElementById("nombre-alumno").textContent = `${alumno.apellido}, ${alumno.nombre}`;
        document.getElementById("curso-alumno").textContent = `Curso Actual: ${alumno.curso_actual}`;
        document.getElementById("dni-visual").textContent = `DNI: ${alumno.dni}`;
        if (alumno.observaciones) {
            document.getElementById("texto-observaciones").textContent = alumno.observaciones;
        }

        // Título del documento para sugerir un nombre al guardar como PDF
        document.title = `Trayectoria - ${alumno.apellido}, ${alumno.nombre} (DNI ${alumno.dni})`;

        // Botón "Descargar PDF"
        const btnDescargarPdf = document.getElementById("btn-descargar-pdf");
        if (btnDescargarPdf) {
            btnDescargarPdf.addEventListener("click", () => {
                const pieReporte = document.getElementById("pie-reporte");
                if (pieReporte) {
                    const ahora = new Date();
                    const fecha = ahora.toLocaleDateString("es-AR");
                    const hora = ahora.toLocaleTimeString("es-AR", { hour: "2-digit", minute: "2-digit" });
                    pieReporte.textContent = `Reporte generado el ${fecha} a las ${hora} hs — Sistema de Trayectorias Escolares, EEST N°5`;
                }
                window.print();
            });
        }

        // --- Renderizar MESAS EXAMINADORAS (antes intensificaciones) ---
        const contenedorMesas = document.getElementById("lista-mesas");
        if (mesas.length > 0) {
            contenedorMesas.innerHTML = mesas.map(m => {
                if (m.estado === 'aprobada') {
                    // Fecha en formato legible es-AR
                    let fechaMostrar = m.fecha_examen || '';
                    if (fechaMostrar) {
                        const partes = String(fechaMostrar).split('-');
                        if (partes.length === 3) {
                            fechaMostrar = `${partes[2]}/${partes[1]}/${partes[0]}`;
                        }
                    }
                    const etiquetaMateria = m.curso_materia
                        ? `${escapeHTML(m.materia).toUpperCase()} <small>(${escapeHTML(m.curso_materia)})</small>`
                        : escapeHTML(m.materia).toUpperCase();
                    return `
                        <div class="elemento-lista">
                            <strong>${etiquetaMateria}</strong> — ${escapeHTML(m.periodo)}:
                            <b>Aprobada</b> con nota ${escapeHTML(m.nota)}${fechaMostrar ? ` (rindió el ${escapeHTML(fechaMostrar)})` : ''}
                        </div>
                    `;
                }
                const etiquetaMateria = m.curso_materia
                    ? `${escapeHTML(m.materia).toUpperCase()} <small>(${escapeHTML(m.curso_materia)})</small>`
                    : escapeHTML(m.materia).toUpperCase();
                return `
                    <div class="elemento-lista">
                        <strong>${etiquetaMateria}</strong> — ${escapeHTML(m.periodo)}:
                        <em>Pendiente de acreditación</em>
                    </div>
                `;
            }).join('');
        } else {
            contenedorMesas.textContent = "No registra materias en Mesa Examinadora.";
        }

        // --- Renderizar Recursadas (sin cambios) ---
        const contenedorRecur = document.getElementById("lista-recursadas");
        if (recursadas.length > 0) {
            contenedorRecur.innerHTML = recursadas.map(r => {
                let horarioLimpio = r.horario || '';
                horarioLimpio = horarioLimpio.replace("(Asignado - ", "(").replace("Asignado - ", "");

                return `
                    <div class="elemento-lista">
                        <strong>${escapeHTML(r.materia).toUpperCase()}</strong> en <b>${escapeHTML(r.curso_recursada)}</b> (${escapeHTML(horarioLimpio)})
                    </div>
                `;
            }).join('');
        } else {
            contenedorRecur.textContent = "No registra materias cursadas en otros años.";
        }

        // --- Renderizar Boletín (con mesas aprobadas al final) ---
        const cuerpoBoletin = document.getElementById("cuerpo-boletin");

        const anioActual = new Date().getFullYear();
        const tituloBoletin = document.querySelector(".tarjeta-boletin h2");
        if (tituloBoletin) {
            tituloBoletin.textContent = `📊 Boletín de Calificaciones — ${alumno.curso_actual} (${anioActual})`;
        }

        if (boletin.length > 0) {
            let filas = boletin.map(b => {
                const claseInf1 = b.primer_informe === 'TEA' ? 'valorativo-tea' : b.primer_informe === 'TEP' ? 'valorativo-tep' : b.primer_informe === 'TED' ? 'valorativo-ted' : '';
                const claseInf2 = b.segundo_informe === 'TEA' ? 'valorativo-tea' : b.segundo_informe === 'TEP' ? 'valorativo-tep' : b.segundo_informe === 'TED' ? 'valorativo-ted' : '';

                const nombreMateriaMayuscula = escapeHTML(b.nombre_materia || 'Materia sin nombre').toUpperCase();

                return `
                    <tr>
                        <td style="text-align: left; font-weight: 600;">${nombreMateriaMayuscula}</td>
                        <td class="${claseInf1}">${escapeHTML(b.primer_informe) || '-'}</td>
                        <td><b>${escapeHTML(b.primer_cuatrimestre ?? '-')}</b></td>
                        <td class="${claseInf2}">${escapeHTML(b.segundo_informe) || '-'}</td>
                        <td><b>${escapeHTML(b.segundo_cuatrimestre ?? '-')}</b></td>
                        <td><strong>${escapeHTML(b.nota_anual ?? '-')}</strong></td>
                        <td><span class="nota-final-destacada">${escapeHTML(b.nota_final ?? '-')}</span></td>
                    </tr>
                `;
            });

            // Agregamos las mesas aprobadas como filas del boletín (nota + fecha)
            mesas.filter(m => m.estado === 'aprobada').forEach(m => {
                let fechaMostrar = m.fecha_examen || '';
                if (fechaMostrar) {
                    const partes = String(fechaMostrar).split('-');
                    if (partes.length === 3) fechaMostrar = `${partes[2]}/${partes[1]}/${partes[0]}`;
                }
                const nombreConCurso = m.curso_materia
                    ? `${escapeHTML(m.materia).toUpperCase()} (${escapeHTML(m.curso_materia)})`
                    : escapeHTML(m.materia).toUpperCase();
                filas.push(`
                    <tr style="background-color: #fffde6;">
                        <td style="text-align: left; font-weight: 600;">
                            ${nombreConCurso} <small>(Mesa: ${escapeHTML(m.periodo)})</small>
                        </td>
                        <td colspan="4" class="text-center">Rindió el ${escapeHTML(fechaMostrar)}</td>
                        <td><strong>${escapeHTML(m.nota)}</strong></td>
                        <td><span class="nota-final-destacada">${escapeHTML(m.nota)}</span></td>
                    </tr>
                `);
            });

            cuerpoBoletin.innerHTML = filas.join('');
        } else {
            cuerpoBoletin.innerHTML = `<tr><td colspan="7" class="text-center">No hay materias cargadas para este curso en el ciclo actual.</td></tr>`;
        }

    } catch (error) {
        console.error("Error cargando la trayectoria:", error);
        alert("Ocurrió un inconveniente al conectar con los servidores.");
    }
});
