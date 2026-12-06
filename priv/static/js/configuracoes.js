const opcaoCompacta = document.querySelector("#modo-compacto");
const estruturaDaPagina = document.querySelector(".app-shell");

opcaoCompacta.addEventListener("change", function () {
    estruturaDaPagina.classList.toggle("compact", opcaoCompacta.checked);
});
