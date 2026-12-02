// ============================================================================
// MÓDULO: Exportación de boletín individual por alumno (PDF)
// Genera un PDF institucional de UN estudiante con:
//   - Encabezado con logo de la escuela
//   - Datos del alumno (apellido, nombre, DNI, curso)
//   - Tabla de materias con informes valorativos y notas
//   - Observaciones
//   - Fecha de emisión y firma
//
// Requiere: jsPDF + jsPDF-AutoTable (ya cargados en panel.html),
//           window.supabaseCliente (conexion.js) y el logo de reporte-notas.js.
// Se invoca desde el botón "Descargar boletín (PDF)" del panel.
// ============================================================================

// Reutiliza el logo embebido de reporte-notas.js si está disponible;
// si no, genera el PDF sin logo (no es crítico).
function obtenerLogoBoletin() {
    try {
        return (typeof LOGO_ESCUELA_BASE64 !== 'undefined') ? LOGO_ESCUELA_BASE64 : null;
    } catch (e) {
        return null;
    }
}

window.abrirTrayectoriaEstudiante = function () {
    const dni = document.getElementById("dni-alumno-sel").textContent.trim();
    if (!dni || dni === "--") {
        alert("Primero seleccioná un estudiante.");
        return;
    }
    // Guardamos el estudiante seleccionado para que, al volver desde la
    // trayectoria, el panel lo recupere sin cerrar la sesión del administrador.
    try {
        sessionStorage.setItem("panel_estudiante_seleccionado", JSON.stringify({
            id: estudianteSeleccionadoId,
            nombre: document.getElementById("nombre-alumno-sel").textContent.trim(),
            dni,
            curso: document.getElementById("curso-alumno-sel").textContent.trim(),
            obs: document.getElementById("textarea-obs").value
        }));
    } catch (e) { /* sessionStorage no disponible: se abre igual */ }
    window.open(`alumno.html?dni=${encodeURIComponent(dni)}&origen=panel`, "_blank");
};

window.exportarBoletinEstudiante = async function () {
    // estudianteSeleccionadoId es un `let` global declarado en panel.js.
    // `typeof` es seguro incluso si la variable aún no se inicializó.
    if (typeof estudianteSeleccionadoId === 'undefined' || !estudianteSeleccionadoId) {
        alert("Primero seleccioná un estudiante.");
        return;
    }

    const idEstudiante = estudianteSeleccionadoId;
    const btn = document.getElementById("btn-exportar-boletin");
    const textoOriginal = btn ? btn.innerHTML : null;
    if (btn) {
        btn.innerHTML = "Generando PDF... ⏳";
        btn.disabled = true;
    }

    try {
        // 1) Datos del alumno desde la base (fuente de verdad)
        const { data: alumno, error: errAlumno } = await window.supabaseCliente
            .from('estudiantes')
            .select('apellido, nombre, dni, curso_actual, observaciones')
            .eq('id', idEstudiante)
            .single();

        if (errAlumno) throw errAlumno;

        // 2) Materias del curso, boletín con notas y mesas examinadoras aprobadas
        const [resMaterias, resBoletin, resMesas] = await Promise.all([
            window.supabaseCliente.from('materias').select('*').eq('curso', alumno.curso_actual).order('nombre_materia'),
            window.supabaseCliente.from('boletines').select('*').eq('estudiante_id', idEstudiante),
            window.supabaseCliente.from('mesas_examinadoras').select('*').eq('estudiante_id', idEstudiante).eq('estado', 'aprobada')
        ]);

        const materias = resMaterias.data || [];
        const notas = resBoletin.data || [];
        const mesasAprobadas = resMesas.data || [];

        // 3) Armar filas de la tabla (solo materias del curso actual)
        const filas = materias.map(m => {
            const n = notas.find(nota => nota.materia_id === m.id) || {};
            return [
                m.nombre_materia.toUpperCase(),
                n.primer_informe || '',
                n.primer_cuatrimestre ?? '',
                n.segundo_informe || '',
                n.segundo_cuatrimestre ?? '',
                n.nota_anual ?? '',
                n.nota_final ?? ''
            ];
        });

        // Las mesas aprobadas también se reflejan en el boletín con nota y fecha.
        mesasAprobadas.forEach(m => {
            const nombre = m.curso_materia
                ? `${m.materia.toUpperCase()} (${m.curso_materia})`
                : m.materia.toUpperCase();
            filas.push([
                `${nombre} (Mesa ${m.periodo})`,
                '', '', '', '',
                m.nota ?? '',
                m.nota ?? ''
            ]);
        });

        // 4) Generar el PDF
        const { jsPDF } = window.jspdf;
        const doc = new jsPDF({ orientation: "portrait", unit: "mm", format: "legal" });
        const anchoPagina = doc.internal.pageSize.getWidth();
        const anioLectivo = new Date().getFullYear();
        const logo = obtenerLogoBoletin();

        // --- Encabezado institucional ---
        if (logo) {
            try {
                doc.addImage(logo, "PNG", 10, 8, 18, 18);
            } catch (e) {
                console.warn("No se pudo insertar el logo en el boletín:", e);
            }
        }

        doc.setFont("helvetica", "bold");
        doc.setFontSize(12);
        doc.text("ESCUELA DE EDUCACIÓN SECUNDARIA TÉCNICA Nº 5 - BERAZATEGUI", anchoPagina / 2, 14, { align: "center" });
        doc.setFontSize(11);
        doc.text(`BOLETÍN DE CALIFICACIONES ${anioLectivo}`, anchoPagina / 2, 20, { align: "center" });

        // --- Datos del alumno ---
        doc.setFont("helvetica", "normal");
        doc.setFontSize(10);
        doc.text(`APELLIDO Y NOMBRE: ${alumno.apellido.toUpperCase()}, ${alumno.nombre}`, 10, 32);
        doc.text(`DNI: ${alumno.dni}`, 10, 38);
        doc.text(`CURSO: ${alumno.curso_actual}`, anchoPagina - 10, 38, { align: "right" });

        // --- Tabla de calificaciones ---
        doc.autoTable({
            startY: 44,
            head: [[
                "Materia",
                "1º Informe\n(TEA-TEP-TED)",
                "1º Cuat.\n(1-10)",
                "2º Informe\n(TEA-TEP-TED)",
                "2º Cuat.\n(1-10)",
                "Anual\n(1-10)",
                "Final\n(1-10)"
            ]],
            body: filas.length > 0 ? filas : [["No hay materias cargadas para este curso", "", "", "", "", "", ""]],
            styles: { fontSize: 8, halign: "center", valign: "middle", lineColor: [15, 23, 42], lineWidth: 0.1 },
            headStyles: { fillColor: [15, 23, 42], textColor: 255, fontSize: 7.5, halign: "center", valign: "middle" },
            columnStyles: {
                0: { cellWidth: 60, halign: "left" },
                1: { cellWidth: 26 },
                2: { cellWidth: 20 },
                3: { cellWidth: 26 },
                4: { cellWidth: 20 },
                5: { cellWidth: 20 },
                6: { cellWidth: 20 }
            },
            margin: { left: 10, right: 10 }
        });

        let posY = doc.lastAutoTable.finalY + 10;
        const alturaPagina = doc.internal.pageSize.getHeight();

        // --- Detalle de mesas examinadoras aprobadas (nota + fecha de examen) ---
        if (mesasAprobadas.length > 0) {
            if (posY > alturaPagina - 45) {
                doc.addPage();
                posY = 20;
            }
            doc.setFont("helvetica", "bold");
            doc.setFontSize(10);
            doc.text("DETALLE DE MESAS EXAMINADORAS APROBADAS:", 10, posY);
            doc.setFont("helvetica", "normal");
            doc.setFontSize(9);
            mesasAprobadas.forEach((m, idx) => {
                const nombre = m.curso_materia
                    ? `${m.materia.toUpperCase()} (${m.curso_materia})`
                    : m.materia.toUpperCase();
                doc.text(
                    `${idx + 1}. ${nombre} — Periodo: ${m.periodo} — Nota: ${m.nota} — Rindió el: ${m.fecha_examen}`,
                    14,
                    posY + 6 + idx * 5
                );
            });
            posY += 6 + mesasAprobadas.length * 5;
        }

        // --- Observaciones ---
        if (alumno.observaciones && alumno.observaciones.trim()) {
            if (posY > alturaPagina - 40) {
                doc.addPage();
                posY = 20;
            }
            doc.setFont("helvetica", "bold");
            doc.setFontSize(10);
            doc.text("OBSERVACIONES:", 10, posY);
            doc.setFont("helvetica", "normal");
            doc.setFontSize(9);
            const lineas = doc.splitTextToSize(alumno.observaciones, anchoPagina - 20);
            doc.text(lineas, 10, posY + 6);
            posY += 6 + lineas.length * 5;
        }

        // --- Pie: fecha de emisión y firma ---
        if (posY > alturaPagina - 30) {
            doc.addPage();
            posY = 20;
        }
        const ahora = new Date();
        const fecha = ahora.toLocaleDateString("es-AR");
        doc.setFontSize(9);
        doc.text(`Emitido el ${fecha} — Sistema de Trayectorias Escolares, EEST N°5`, 10, posY + 4);

        doc.text("______________________________________", anchoPagina / 2, posY + 20, { align: "center" });
        doc.text("FIRMA DEL/A PRECEPTOR/A", anchoPagina / 2, posY + 25, { align: "center" });

        // 5) Nombre de archivo limpio y descarga / vista previa
        const nombreArchivo = `Boletin_${alumno.apellido}_${alumno.nombre}_${alumno.dni}.pdf`
            .replace(/\s+/g, "_")
            .normalize("NFD").replace(/[\u0300-\u036f]/g, "")
            .replace(/[^a-zA-Z0-9_.-]/g, "");

        const pdfBlob = doc.output("blob");
        const archivoPDF = new File([pdfBlob], nombreArchivo, { type: "application/pdf" });
        const blobUrl = URL.createObjectURL(archivoPDF);
        const ventana = window.open(blobUrl, "_blank");
        if (!ventana) {
            doc.save(nombreArchivo);
            toast("El navegador bloqueó la vista previa. El PDF se descargó directamente.");
        } else {
            toast("Boletín generado correctamente.");
        }

    } catch (err) {
        console.error("Error al generar el boletín PDF:", err.message);
        alert("Ocurrió un error al generar el boletín. Verificá la conexión con Supabase.");
    } finally {
        if (btn) {
            btn.innerHTML = textoOriginal;
            btn.disabled = false;
        }
    }
};
