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
        //    La función valida el DNI en la base y devuelve únicamente los datos
        //    de ese alumno (nunca un listado completo de la tabla).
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
        const intensificaciones = respuesta.intensificaciones || [];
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

        // --- Renderizar Intensificaciones ---
        const contenedorInten = document.getElementById("lista-intensificaciones");
        if (intensificaciones.length > 0) {
            contenedorInten.innerHTML = intensificaciones.map(i => {
                // i.dia contiene "Intensifica en: MATERIA (CURSO)"
                // i.horario contiene "Lunes de 7:30 a 9:30 y Martes de 9:50 a 11:50"
                return `
                    <div class="elemento-lista">
                        <strong>${escapeHTML(i.materia).toUpperCase()}</strong> — ${escapeHTML(i.dia)} de ${escapeHTML(i.horario)}
                    </div>
                `;
            }).join('');
        } else {
            contenedorInten.textContent = "No registra materias a intensificar de 2025.";
        }

        // --- Renderizar Recursadas ---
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

        // --- Renderizar Boletín ---
        const cuerpoBoletin = document.getElementById("cuerpo-boletin");

        const anioActual = new Date().getFullYear();
        const tituloBoletin = document.querySelector(".tarjeta-boletin h2");
        if (tituloBoletin) {
            tituloBoletin.textContent = `📊 Boletín de Calificaciones — ${alumno.curso_actual} (${anioActual})`;
        }

        if (boletin.length > 0) {
            cuerpoBoletin.innerHTML = boletin.map(b => {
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
            }).join('');
        } else {
            cuerpoBoletin.innerHTML = `<tr><td colspan="7" class="text-center">No hay materias cargadas para este curso en el ciclo actual.</td></tr>`;
        }

    } catch (error) {
        console.error("Error cargando la trayectoria:", error);
        alert("Ocurrió un inconveniente al conectar con los servidores.");
    }
});
