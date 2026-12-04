# Dados de exemplo para desenvolver e apresentar o NexoFoco.
#
#     mix run priv/repo/seeds.exs
#
# O `mix setup` e o `mix ecto.reset` já rodam este arquivo. Pode rodar de novo:
# o que já existe não é criado outra vez.
#
# As três contas têm a senha 12345678. A primeira (Lucas) é a do modo demonstração
# (NexoFocoWeb.UsuarioAtual).

alias NexoFoco.Contas.Usuario
alias NexoFoco.Repo
alias NexoFoco.Salas.Sala
alias NexoFoco.Sessoes
alias NexoFoco.Sessoes.Sessao

# ---- Usuários ----
# O cadastro de verdade (com o changeset da A1) ainda não existe, então o struct
# vai direto para o banco, com o hash da senha feito aqui.

usuario = fn nome, email, cor ->
  Repo.get_by(Usuario, email: email) ||
    Repo.insert!(%Usuario{
      nome: nome,
      email: email,
      cor: cor,
      senha_hash: Pbkdf2.hash_pwd_salt("12345678")
    })
end

lucas = usuario.("Lucas Góes", "lucas@nexofoco.test", "green")
otavio = usuario.("Otávio Bitencourt", "otavio@nexofoco.test", "peach")
mateus = usuario.("Mateus Dias", "mateus@nexofoco.test", "purple")
grupo = [lucas.id, otavio.id, mateus.id]

# ---- Salas ----
# Os mesmos códigos que o front-end já usava. O código é fixo aqui; no app ele é
# sorteado por NexoFoco.Salas.criar_sala/2.

sala = fn anfitriao, codigo, attrs ->
  Repo.get_by(Sala, codigo: codigo) ||
    %Sala{anfitriao_id: anfitriao.id, codigo: codigo}
    |> Sala.changeset(attrs)
    |> Repo.insert!()
end

calculo =
  sala.(lucas, "NX4K7Q", %{
    nome: "Revisão de Cálculo II",
    tema: "Matemática",
    foco_min: 25,
    intervalo_min: 5,
    ciclos: 4
  })

estruturas =
  sala.(otavio, "ED5B9T", %{
    nome: "Estruturas de Dados",
    tema: "Computação",
    foco_min: 50,
    intervalo_min: 10,
    ciclos: 3
  })

leitura =
  sala.(mateus, "LC2W8M", %{
    nome: "Leitura & café",
    tema: "Leitura",
    foco_min: 45,
    intervalo_min: 10,
    ciclos: 2
  })

# ---- Sessões passadas ----
# Só entram se ainda não houver nenhuma sessão, para não duplicar o histórico.

metas_por_sala = %{
  calculo.id => ["Resolver a lista de integrais", "Revisar o conteúdo"],
  estruturas.id => ["Revisar árvores e grafos", "Resolver exercícios"],
  leitura.id => ["Ler 20 páginas", "Fazer um resumo"]
}

# Uma sessão que começou há `dias` dias, às `hora` (UTC), e fez `ciclos` ciclos.
# Quem completa todos os ciclos termina "concluida"; quem para antes, "encerrada".
registrar = fn sala, dias, hora, ciclos, fases_puladas ->
  inicio = DateTime.new!(Date.add(Date.utc_today(), -dias), hora, "Etc/UTC")
  minutos = ciclos * sala.foco_min + (ciclos - 1) * sala.intervalo_min
  concluida? = ciclos == sala.ciclos
  [primeira, segunda] = metas_por_sala[sala.id]

  metas =
    for usuario_id <- grupo, {titulo, feita?} <- [{primeira, true}, {segunda, concluida?}] do
      %{usuario_id: usuario_id, titulo: titulo, concluida: feita?}
    end

  {:ok, _sessao} =
    Sessoes.registrar_sessao(sala, %{
      iniciada_em: inicio,
      encerrada_em: DateTime.add(inicio, minutos, :minute),
      motivo: if(concluida?, do: "concluida", else: "encerrada"),
      ciclos_concluidos: ciclos,
      fases_puladas: fases_puladas,
      foco_segundos: ciclos * sala.foco_min * 60,
      participantes: grupo,
      metas: metas
    })
end

if Repo.exists?(Sessao) do
  IO.puts("Seeds: já existem sessões, o histórico de exemplo não foi criado de novo.")
else
  registrar.(calculo, 1, ~T[18:30:00], 4, 0)
  registrar.(estruturas, 2, ~T[22:00:00], 3, 1)
  registrar.(leitura, 3, ~T[11:00:00], 1, 0)
  registrar.(calculo, 5, ~T[17:00:00], 2, 1)
  registrar.(estruturas, 7, ~T[19:30:00], 3, 0)
  registrar.(leitura, 9, ~T[12:00:00], 2, 0)
end

IO.puts("""
Seeds prontos: #{Repo.aggregate(Usuario, :count)} usuários, \
#{Repo.aggregate(Sala, :count)} salas, #{Repo.aggregate(Sessao, :count)} sessões.
Entre como Lucas, Otávio ou Mateus (@nexofoco.test), senha 12345678.\
""")
