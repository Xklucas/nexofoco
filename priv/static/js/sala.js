// Sala de estudo: o quadro "Atividade" e as janelas da sessão ao vivo.
//
// A página é uma LiveView (NexoFocoWeb.SalaLive): participantes, metas, "Estou pronto",
// a troca do lobby pela sessão ao vivo e o relógio vêm do servidor. A contagem do relógio
// é desenhada pelo hook .Contagem, que fica no próprio HTML (live/sala_live.html.heex).
// Este script cuida do quadro "Atividade", das janelas de confirmação e do campo da meta.
// As partes que ele muda têm phx-update="ignore" no HTML, para a LiveView não desfazer o
// que ele fez. Ao mexer em outra parte da página por aqui, ponha phx-update="ignore" (e
// um id) nela também.
//
// O servidor avisa o script por eventos "phx:..." na janela (push_event na SalaLive).

// Parte 1 - Minhas metas
//
// As metas ficam no servidor. Depois que ele aceita uma meta nova, o campo em que a
// pessoa digitou precisa ficar vazio para a próxima, mas a LiveView não muda o campo
// que está com o foco. Por isso o servidor avisa, e o script limpa.
window.addEventListener("phx:meta_adicionada", function () {
    document.querySelectorAll(".goal-form input").forEach(function (campo) {
        campo.value = "";
    });
});

// Parte 2 - Quadro "Atividade"

const listaAtividades = document.querySelector("#lista-atividades");

// Coloca um acontecimento no topo do quadro. "momento" é há quanto tempo a sessão
// começou ("12:34"), calculado pelo servidor.
function registrarAtividade(mensagem, momento) {
    const item = document.createElement("p");

    const ponto = document.createElement("i");
    ponto.classList.add("dot", "green");

    const texto = document.createElement("span");
    texto.textContent = mensagem;

    if (momento) {
        const quando = document.createElement("small");
        quando.textContent = "aos " + momento + " de sessão";
        texto.append(quando);
    }

    item.append(ponto);
    item.append(texto);
    listaAtividades.prepend(item);
}

// Acontecimentos que vêm do servidor, como "Relógio pausado." ou "Bia concluiu uma meta."
window.addEventListener("phx:atividade", function (event) {
    registrarAtividade(event.detail.texto, event.detail.momento);
});

// Parte 3 - Pular fase e encerrar
//
// "Pular fase" e "Encerrar sessão" só abrem a janela. O botão de confirmar de lá
// manda o comando para o servidor (phx-click="pular" ou "encerrar") e fecha a janela
// (classe fechar-modal, do comum.js). No fim da sessão, quem leva todos ao resumo é
// o servidor.

const janelaPular = document.querySelector("#modal-pular");

document.querySelector("#botao-pular").addEventListener("click", function () {
    abrirJanela(janelaPular);
});

// Só o anfitrião encerra: para os outros, o botão e a janela não vêm na página
const botaoEncerrar = document.querySelector("#botao-encerrar");

if (botaoEncerrar) {
    botaoEncerrar.addEventListener("click", function () {
        abrirJanela(document.querySelector("#modal-encerrar"));
    });
}

// Parte 4 - Sair da sala

const janelaSair = document.querySelector("#modal-sair");
const botoesSair = document.querySelectorAll(".botao-sair");

botoesSair.forEach(function (botao) {
    botao.addEventListener("click", function () {
        abrirJanela(janelaSair);
    });
});
