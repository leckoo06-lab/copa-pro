# Mapa das 12 camadas — aplicação da referência

## Regra global

O jogador deve reconhecer o mesmo produto ao trocar de tela. Preserve uma moldura comum: cabeçalho compacto do clube, moedas/energia explicáveis, navegação principal e linguagem de cartões. Mude a composição de acordo com a tarefa; não transforme tudo no mesmo grid.

## Camada 1 — Fundação visual

Arquivo principal: `design-system.html`.

Entregar tokens, tipografia, botões, inputs, abas, modais, toast, progressos, tabelas, estados, cartões de jogador, fitas, sombras, texturas e acessibilidade. Essa camada deve virar a biblioteca visual usada pelas demais.

## Camada 2 — Clube, brasão e uniforme

Arquivos: `bloco-2-clube.html` e `bloco-2-estudio.html`.

Transformar o editor em uma oficina criativa de futebol. Exibir escudo grande, camisa e estádio em papel limpo. Organizar escolhas por formato, símbolo, padrão e cor. A área de pintura precisa parecer ferramenta criativa real, com desfazer, limpar, grade, espelhamento e prévia pequena/grande. Manter variedade sem esmagar a criança.

## Camada 3 — Central do campeonato

Arquivo: `bloco-3-central.html`.

Esta é a tela mais próxima da referência. Cabeçalho com identidade, nível e energia; próxima partida como herói central; quatro ações principais grandes: Jogar, Meu Time, Campeonato e Clube; faixa de resultados/atividade abaixo. Todas as áreas clicáveis devem manter datas, horários, cronômetros e explicações.

## Camada 4 — Álbum dos Craques

Arquivo: `bloco-4-album.html`.

Usar estética de coleção impressa: páginas, figurinhas, raridades, espaços não encontrados e marcos. Jogador desconhecido deve causar curiosidade sem simular compra aleatória. Detalhe da carta precisa preservar atributos, evolução, contrato e história visual.

## Camada 5 — Ranking

Arquivo: `bloco-5-ranking.html`.

Tratar como jornal esportivo da temporada: pódio marcante, posição do clube destacada, tabela clara, divisão e variação. Não sacrificar leitura por textura. Filtros e busca precisam continuar rápidos e evidentes.

## Camada 6 — Elenco

Arquivo: `bloco-6-elenco.html`.

Cartas e lista devem se conectar ao campo. Mostrar titular/reserva, posição, condição, moral, contrato e proteção com hierarquia forte. A criança precisa reconhecer melhor jogador, atleta cansado e risco contratual sem abrir cinco modais.

## Camada 7 — Partida

Arquivo: `bloco-7-partida.html`.

Usar campo 2D e eventos como transmissão de revista esportiva. Placar dominante, cronômetro, eventos legíveis, escolhas do treinador e intervalo. Gol e decisão devem ter impacto visual curto. Nunca sugerir controle 3D ou ação que o motor não possui.

## Camada 8 — Táticas e escalação

Arquivo: `bloco-8-taticas.html`.

Campo limpo, peças arrastáveis com retrato/posição, banco claro, formação e três decisões principais. Comparação com rival deve parecer prancheta tática. Explicação infantil precisa continuar ao lado do risco, sem jargão isolado.

## Camada 9 — Tutorial e onboarding

Implementação atual: início do jogo em `index.html`.

Professor/guia deve aparecer em balões ou cartões de papel, um conceito por vez. Destacar o alvo real da interface. Manter Pular, Voltar e Refazer tutorial. Não bloquear navegação sem necessidade.

## Camada 10 — Evolução e coleção

Arquivo: `bloco-10-evolucao.html`.

Combinar quadro de progresso, álbum e oficina de treino. Desbloqueios devem parecer uma estrada de clube; missões como cartões destacáveis; mercado e peneira como escolha comparável. Preço sempre visível. Proteção contra azar deve ser explicada em linguagem simples.

## Camada 11 — Estádio e instalações

Arquivo: `bloco-11-estadio.html`.

Ilustrar Centro de Treino, Olheiros, Departamento Médico e Estádio em cinco níveis. Cada evolução precisa mudar visualmente o lugar. Antes de construir, mostrar custo, tempo e benefício no mesmo cartão. Obra em andamento deve ter aparência de placa/cronograma. Reforçar que estádio não dá força competitiva.

## Camada 12 — Social seguro

Arquivo: `bloco-12-social.html`.

Dar sensação de clube de amigos sem imitar mensageiro. Código de amigo como ingresso destacável; presença apenas por faixa; comparação como pôster de duelo; frases seguras como cartões de torcida. Bloquear e denunciar devem ser claros, discretos e acessíveis. Não adicionar chat, upload ou horário exato.

## Navegação final

A versão de subida precisa ter uma navegação principal consistente:

- Início
- Elenco
- Jogar
- Clube
- Ranking

Álbum, Mercado, Treino, Instalações e Amigos vivem dentro das áreas adequadas. Não colocar 12 botões permanentes na barra principal.

## Assets recomendados

Organizar dentro de `assets\design\`:

- `backgrounds/`
- `players/`
- `clubs/`
- `stadiums/`
- `facilities/`
- `trophies/`
- `icons/`
- `textures/`
- `motion/`
- `fonts/`

Use nomes sem espaço, versões controladas e arquivos otimizados. Não sobrescreva uma referência até a substituição ter sido aprovada.

