// Avisos do fim de cada fase da sala: um som curto e, se a pessoa estiver em outra aba
// ou em outro programa, uma notificação do sistema.
//
// Quem avisa é o servidor (push_event da SalaLive), e não a contagem do navegador: o
// navegador atrasa os timers de abas em segundo plano (em até 1 minuto, depois de
// 5 minutos escondida), mas as mensagens do WebSocket chegam na hora.
//
// O navegador só deixa tocar som e pedir permissão de notificação depois que a pessoa
// interage com a página (clique ou tecla). Por isso a primeira interação com a sala
// prepara os dois. O som do fim da sessão também toca na sala, antes de a aba ir para
// o resumo: na página nova a pessoa ainda não interagiu, e o navegador bloquearia.

// As notas de cada som, em Hz: descendo para o intervalo, subindo de volta ao foco e
// um acorde no fim da sessão
const SONS = {
  intervalo: [784, 659],
  foco: [659, 784],
  fim: [523, 659, 784],
}

let audio = null
let permissaoPedida = false

function contextoDeAudio() {
  const Contexto = window.AudioContext || window.webkitAudioContext

  if (audio === null && Contexto !== undefined) {
    audio = new Contexto()
  }

  return audio
}

// Chamada a cada interação com a sala: libera o som e pede, uma vez, permissão para notificar
export function prepararAvisos() {
  const contexto = contextoDeAudio()

  if (contexto !== null && contexto.state === "suspended") {
    contexto.resume().catch(() => {})
  }

  if (!permissaoPedida && "Notification" in window && Notification.permission === "default") {
    permissaoPedida = true
    Notification.requestPermission().catch(() => {})
  }
}

export function tocar(som) {
  const contexto = contextoDeAudio()

  if (contexto === null) {
    return
  }

  if (contexto.state === "running") {
    tocarNotas(contexto, som)
    return
  }

  // Um contexto novo começa parado e liga logo em seguida, se o navegador deixar. Se
  // ele só deixar no próximo clique da pessoa, o aviso já perdeu a hora: não toca.
  const pedido = performance.now()

  contexto
    .resume()
    .then(() => {
      if (performance.now() - pedido < 1000) {
        tocarNotas(contexto, som)
      }
    })
    .catch(() => {})
}

// Cada nota é um tom puro que sobe rápido e some aos poucos, para soar como um sino
function tocarNotas(contexto, som) {
  const notas = SONS[som] || SONS.fim
  const inicio = contexto.currentTime + 0.05

  notas.forEach((frequencia, posicao) => {
    const tom = contexto.createOscillator()
    const volume = contexto.createGain()
    const comeco = inicio + posicao * 0.22

    tom.type = "sine"
    tom.frequency.value = frequencia
    volume.gain.setValueAtTime(0, comeco)
    volume.gain.linearRampToValueAtTime(0.3, comeco + 0.02)
    volume.gain.exponentialRampToValueAtTime(0.001, comeco + 0.9)

    tom.connect(volume).connect(contexto.destination)
    tom.start(comeco)
    tom.stop(comeco + 0.9)
  })
}

// Só notifica quem não está olhando para a página: outra aba ou outro programa
export function notificar(titulo, corpo) {
  const olhando = document.visibilityState === "visible" && document.hasFocus()

  if (olhando || !("Notification" in window) || Notification.permission !== "granted") {
    return
  }

  try {
    // A mesma tag faz o aviso novo substituir o anterior, em vez de empilhar
    const notificacao = new Notification(titulo, {body: corpo, tag: "nexofoco-fase"})

    notificacao.onclick = () => {
      window.focus()
      notificacao.close()
    }
  } catch (_erro) {
    // Alguns navegadores (o Chrome do Android) só notificam por service worker
  }
}

export function avisar({som, titulo, corpo}) {
  tocar(som)
  notificar(titulo, corpo)
}
