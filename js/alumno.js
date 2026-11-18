document.addEventListener("DOMContentLoaded", () => {
    const formConsulta = document.getElementById("form-consulta-alumno");
    const mensajeError = document.getElementById("mensaje-error-alumno");

    if (formConsulta) {
        formConsulta.addEventListener("submit", async (e) => {
            e.preventDefault();
            mensajeError.textContent = ""; // Limpiar errores

            const dniBuscado = document.getElementById("dni-alumno").value.trim();

            try {
                // Usamos la RPC segura: NO consultamos la tabla 'estudiantes'
                // directamente con la anon key (eso exponía todos los datos).
                // La función solo confirma si el DNI existe y devuelve el mínimo.
                const { data, error } = await supabaseCliente.rpc('consultar_trayectoria', {
                    p_dni: dniBuscado
                });

                if (error) throw error;

                if (!data || !data.encontrado) {
                    mensajeError.textContent = "El DNI ingresado no corresponde a ningún estudiante registrado.";
                    return;
                }

                // Si el estudiante existe, lo redirigimos a la pantalla de trayectorias
                // Pasamos el DNI por la URL (?dni=12345678) para leerlo en la siguiente página
                window.location.href = `alumno.html?dni=${encodeURIComponent(dniBuscado)}`;

            } catch (err) {
                console.error("Error al consultar el alumno:", err.message);
                mensajeError.textContent = "Ocurrió un error en el servidor. Intente más tarde.";
            }
        });
    }
});
