// Sala de estudo: o cronômetro de foco e intervalo da sessão ao vivo.
//
// A página é uma LiveView (NexoFocoWeb.SalaLive): participantes, metas, "Estou pronto" e
// a troca do lobby pela sessão ao vivo vêm do servidor. Este script cuida do relógio, do
// quadro "Atividade" e das janelas, até a C4 (#17) levar o relógio para o servidor.
// As partes que ele muda têm phx-update="ignore" no HTML, para a LiveView não desfazer o
// que ele fez. Ao mexer em outra parte da página por aqui, ponha phx-update="ignore" (e
// um id) nela também.
//
// O servidor avisa o script por eventos "phx:..." na janela (push_event na SalaLive).

// Desenho (SVG) do ícone que o JavaScript cria. É o mesmo usado no HTML.
const ICONE_CHECK = '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><path d="m5 12 4 4L19 6"/></svg>';

// Parte 1 - Qual sala abrir

// Os dados da sala vêm do servidor, nos atributos data-* de #dados-sala (veja live/sala_live.html.heex).
// O código de convite é sorteado pelo servidor quando a sala é criada (NexoFoco.Salas.criar_sala/2).
const dadosSala = document.querySelector("#dados-sala").dataset;

const sala = {
    codigo: dadosSala.codigo,
    nome: dadosSala.nome,
    tema: dadosSala.tema,
    foco: Number(dadosSala.foco),
    intervalo: Number(dadosSala.intervalo),
    ciclos: Number(dadosSala.ciclos)
};

document.querySelector("#nome-sala").textContent = sala.nome;
document.querySelector("#tema-sala").textContent = sala.tema;
document.querySelector("#codigo-sala").textContent = sala.codigo;
document.querySelector("#codigo-convite").textContent = sala.codigo;
document.querySelector("#config-foco").textContent = sala.foco + " min";
document.querySelector("#config-intervalo").textContent = sala.intervalo + " min";
document.querySelector("#config-ciclos").textContent = sala.ciclos;

// Parte 2 - Minhas metas
//
// As metas ficam no servidor. Depois que ele aceita uma meta nova, o campo em que a
// pessoa digitou precisa ficar vazio para a próxima, mas a LiveView não muda o campo
// que está com o foco. Por isso o servidor avisa, e o script limpa.
window.addEventListener("phx:meta_adicionada", function () {
    document.querySelectorAll(".goal-form input").forEach(function (campo) {
        campo.value = "";
    });
});

// Parte 3 - Cronômetro da sessão

// Painel do cronômetro: ganha a classe on-break durante o intervalo
const painelRelogio = document.querySelector("#painel-relogio");

const relogio = document.querySelector("#relogio");
const anel = document.querySelector("#anel");
const faseRelogio = document.querySelector("#fase-relogio");
const textoFase = document.querySelector("#texto-fase");
const iconeFoco = document.querySelector("#icone-foco");
const iconeIntervalo = document.querySelector("#icone-intervalo");
const textoCiclo = document.querySelector("#texto-ciclo");
const bolinhasCiclos = document.querySelector("#bolinhas-ciclos");
const controles = document.querySelector("#controles");
const listaAtividades = document.querySelector("#lista-atividades");

// Comprimento da borda do anel (2 × 3,14 × raio 143). É usado para "esvaziar" o anel com o tempo.
const CIRCUNFERENCIA = 898.5;

let fase = "foco"; // "foco" ou "intervalo"
let cicloAtual = 1;
let segundosRestantes = sala.foco * 60;
let pausado = false;
let cronometro = null;

// Números guardados para o resumo da sessão
let segundosDeFoco = 0;
let segundosDeSessao = 0;
let ciclosConcluidos = 0;
let fasesPuladas = 0;

function duracaoDaFase() {
    if (fase === "foco") {
        return sala.foco * 60;
    }
    return sala.intervalo * 60;
}

// 1500 segundos → "25:00"
function formatarRelogio(segundos) {
    const minutos = Math.floor(segundos / 60);
    return doisDigitos(minutos) + ":" + doisDigitos(segundos % 60);
}

function mostrarRelogio() {
    relogio.textContent = formatarRelogio(segundosRestantes);

    const parteQueFalta = segundosRestantes / duracaoDaFase();
    anel.style.strokeDashoffset = CIRCUNFERENCIA * (1 - parteQueFalta);
}

// Atualiza cores, textos e bolinhas de acordo com a fase e o ciclo atuais
function mostrarFase() {
    if (fase === "foco") {
        painelRelogio.classList.remove("on-break");
        iconeFoco.classList.remove("escondido");
        iconeIntervalo.classList.add("escondido");
        faseRelogio.textContent = "FOCO";
        textoFase.textContent = "Foco";
    } else {
        painelRelogio.classList.add("on-break");
        iconeFoco.classList.add("escondido");
        iconeIntervalo.classList.remove("escondido");
        faseRelogio.textContent = "PAUSA";
        textoFase.textContent = "Intervalo";
    }

    if (pausado) {
        textoFase.textContent = "Pausado";
    }

    textoCiclo.textContent = "Ciclo " + cicloAtual + " de " + sala.ciclos;

    // Uma bolinha por ciclo: concluída (com check), atual ou futura
    bolinhasCiclos.innerHTML = "";

    for (let i = 1; i <= sala.ciclos; i++) {
        const bolinha = document.createElement("span");

        if (i < cicloAtual) {
            bolinha.classList.add("complete");
            bolinha.innerHTML = ICONE_CHECK;
        } else {
            bolinha.textContent = i;
        }

        if (i === cicloAtual) {
            bolinha.classList.add("current");
        }

        bolinhasCiclos.append(bolinha);
    }
}

// Coloca um acontecimento no topo do quadro "Atividade"
function registrarAtividade(mensagem) {
    const item = document.createElement("p");

    const ponto = document.createElement("i");
    ponto.classList.add("dot", "green");

    const texto = document.createElement("span");
    texto.textContent = mensagem;

    const momento = document.createElement("small");
    momento.textContent = "aos " + formatarRelogio(segundosDeSessao) + " de sessão";

    texto.append(momento);
    item.append(ponto);
    item.append(texto);
    listaAtividades.prepend(item);
}

// Passa para a próxima fase: foco → intervalo → foco do próximo ciclo...
function avancarFase() {
    if (fase === "foco" && cicloAtual === sala.ciclos) {
        concluirSessao();
        return;
    }

    if (fase === "foco") {
        fase = "intervalo";
        registrarAtividade("Intervalo iniciado.");
    } else {
        fase = "foco";
        cicloAtual++;
        registrarAtividade("Ciclo " + cicloAtual + " iniciado.");
    }

    segundosRestantes = duracaoDaFase();
    mostrarFase();
    mostrarRelogio();
}

// Executada a cada 1 segundo pelo setInterval
function contarSegundo() {
    segundosDeSessao++;

    if (pausado) {
        return;
    }

    segundosRestantes--;

    if (fase === "foco") {
        segundosDeFoco++;
    }

    if (segundosRestantes === 0) {
        if (fase === "foco") {
            ciclosConcluidos++;
        }
        avancarFase();
    } else {
        mostrarRelogio();
    }
}

// A sessão começou: o anfitrião clicou em "Começar a sessão" e o processo da sala avisou
// todas as abas. A troca do lobby pela sessão ao vivo é feita pela LiveView; aqui só se
// liga o cronômetro. Quem abre a sala com a sessão em andamento também recebe o aviso.
window.addEventListener("phx:sessao_comecou", function () {
    if (cronometro !== null) {
        return;
    }

    registrarAtividade("Sessão iniciada.");
    mostrarFase();
    mostrarRelogio();
    cronometro = setInterval(contarSegundo, 1000);
});

// Acontecimentos que vêm do servidor, como "Bia concluiu uma meta."
window.addEventListener("phx:atividade", function (event) {
    registrarAtividade(event.detail.texto);
});

// Parte 4 - Pausar, pular fase e encerrar

const botaoPausar = document.querySelector("#botao-pausar");
const iconePausar = document.querySelector("#icone-pausar");
const iconeRetomar = document.querySelector("#icone-retomar");
const textoPausar = document.querySelector("#texto-pausar");

botaoPausar.addEventListener("click", function () {
    pausado = !pausado;

    iconePausar.classList.toggle("escondido");
    iconeRetomar.classList.toggle("escondido");

    if (pausado) {
        textoPausar.textContent = "Retomar";
        registrarAtividade("Relógio pausado.");
    } else {
        textoPausar.textContent = "Pausar";
        registrarAtividade("Relógio retomado.");
    }

    mostrarFase();
});

const janelaPular = document.querySelector("#modal-pular");

document.querySelector("#botao-pular").addEventListener("click", function () {
    abrirJanela(janelaPular);
});

document.querySelector("#confirmar-pular").addEventListener("click", function () {
    fecharJanelas();
    fasesPuladas++;
    avancarFase();
});

const janelaEncerrar = document.querySelector("#modal-encerrar");
const formResumo = document.querySelector("#form-resumo");

document.querySelector("#botao-encerrar").addEventListener("click", function () {
    abrirJanela(janelaEncerrar);
});

// Quando todos os ciclos terminam, o cronômetro para e a janela de encerrar aparece sozinha
function concluirSessao() {
    clearInterval(cronometro);
    segundosRestantes = 0;
    mostrarRelogio();

    textoFase.textContent = "Concluída";
    controles.classList.add("escondido");
    registrarAtividade("Ciclos concluídos.");

    document.querySelector("#resumo-motivo").value = "concluida";
    document.querySelector("#titulo-encerrar").textContent = "Sessão concluída!";
    document.querySelector("#texto-encerrar").textContent = "Todos os ciclos terminaram. Salve o resultado no histórico do grupo.";
    abrirJanela(janelaEncerrar);
}

// Antes de ir para resumo.html, os campos invisíveis do formulário recebem os resultados
formResumo.addEventListener("submit", function () {
    clearInterval(cronometro);

    document.querySelector("#resumo-nome").value = sala.nome;
    document.querySelector("#resumo-foco").value = segundosDeFoco;
    document.querySelector("#resumo-duracao").value = segundosDeSessao;
    document.querySelector("#resumo-ciclos").value = ciclosConcluidos;
    document.querySelector("#resumo-planejados").value = sala.ciclos;
    document.querySelector("#resumo-puladas").value = fasesPuladas;
});

// Parte 5 - Sair da sala

const janelaSair = document.querySelector("#modal-sair");
const botoesSair = document.querySelectorAll(".botao-sair");

botoesSair.forEach(function (botao) {
    botao.addEventListener("click", function () {
        abrirJanela(janelaSair);
    });
});
