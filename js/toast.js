// ============================================================================
// NOTIFICACIONES TOAST
// Muestra mensajes breves de éxito que no bloquean la pantalla.
// Uso: toast("Mensaje");  o  toast("Mensaje", 4000);
// Los errores críticos y las confirmaciones siguen usando alert()/confirm().
// ============================================================================

(function () {
    // Crea el contenedor una sola vez, apenas carga el script.
    function obtenerContenedor() {
        let contenedor = document.getElementById("contenedor-toasts");
        if (!contenedor) {
            contenedor = document.createElement("div");
            contenedor.id = "contenedor-toasts";
            (document.body || document.documentElement).appendChild(contenedor);
        }
        return contenedor;
    }

    window.toast = function toast(mensaje, duracion = 3500) {
        const contenedor = obtenerContenedor();

        const elemento = document.createElement("div");
        elemento.className = "toast";
        elemento.setAttribute("role", "status");
        elemento.setAttribute("aria-live", "polite");
        elemento.innerHTML = `<span class="icono">✅</span><span></span>`;
        // El texto se asigna con textContent: nunca se interpreta como HTML.
        elemento.lastElementChild.textContent = mensaje;

        contenedor.appendChild(elemento);

        // Forzamos un frame para que la transición de entrada se animé.
        requestAnimationFrame(() => elemento.classList.add("visible"));

        // Salida y eliminación automática.
        window.setTimeout(() => {
            elemento.classList.remove("visible");
            window.setTimeout(() => elemento.remove(), 300);
        }, duracion);
    };
})();
