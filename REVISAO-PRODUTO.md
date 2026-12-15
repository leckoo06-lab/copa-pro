# Copa Pró — Revisão Crítica de Produto

> Diagnóstico e direção de evolução após a versão 2.1.

## 1. O que estava fraco

1. **A tela de elenco funcionava, mas não ensinava.** Posição, força e reservas apareciam sem explicar por que uma troca era boa.
2. **Os atletas pareciam peças iguais.** Emojis comunicavam posição, mas não identidade, nível, XP ou potencial.
3. **A evolução não era visível.** O jogador ganhava números, mas não via claramente o caminho até um desbloqueio.
4. **Formação e tática pareciam enfeites.** Botões sem explicação de vantagem e risco não geram decisão real.
5. **A criação do clube era curta demais.** Nome e duas cores não criavam sentimento de “meu clube”.
6. **Não havia guia de primeiros passos.** Uma criança precisava descobrir sozinha onde tocar e o que importava.
7. **A Sede mostrava sistemas, não uma intenção.** Jogos consolidados sempre indicam uma próxima ação recomendada.
8. **Alguns sistemas futuros apareciam cedo.** Muitos cadeados e menus podem passar sensação de jogo vazio.

## 2. Princípios adotados

- Uma ação principal por tela.
- Toda moeda, barra e número precisa dizer para que serve.
- Mostrar o próximo objetivo antes de mostrar todos os sistemas.
- Tutorial curto, contextual, repetível e sempre pulável.
- Automação ajuda, mas o jogador continua tomando decisões.
- Derrota ensina e recompensa um pouco; nunca bloqueia a criança.
- Progressão abre possibilidades, não apenas números maiores.
- Personalização visual não concede vantagem competitiva.

## 3. Progressão recomendada

### Primeiros 15 minutos

1. Criar clube, brasão e uniforme.
2. Conhecer a principal promessa.
3. Entender GER, posição e XP.
4. Fazer uma sessão de treino.
5. Escolher uma tática.
6. Jogar a estreia.
7. Receber XP, moedas e rating.

### Primeira semana

| Nível | Desbloqueio | Aprendizado |
|---|---|---|
| 1 | Elenco, treino e amistoso | Identidade, posição e força |
| 2 | Objetivos diários | Repetir o loop com direção |
| 3 | Mercado e peneira | Escolher entre atletas |
| 4 | Segunda formação | Adaptar o time |
| 5 | Copa da Cidade | Competição eliminatória |
| 6 | Estádio nível 1 | Evolução do clube |
| 7 | Amigos e amistosos | Comparação social segura |
| 8 | Liga sazonal | Rating, promoção e divisão |

### Curva de dificuldade

- Jogos 1–3: adversários ligeiramente inferiores; punição mínima por derrota.
- Jogos 4–10: força semelhante; tática começa a importar.
- Depois: pareamento por divisão, rating e faixa de força.
- Nunca usar adversário muito mais forte sem mostrar que é um “desafio especial”.

## 4. Sistemas implementados na v2.1

- Professor Bola com tutorial em seis passos.
- Opção de pular e de refazer pelo menu Clube.
- Jornada visual: Montar → Estrear → Evoluir → Competir.
- Próxima ação recomendada na Sede.
- XP e nível do clube com desbloqueio explicado.
- Centro de Treino com sessões, XP do atleta e level-up.
- Ficha do jogador com seis atributos e orientação por posição.
- Titulares com iniciais, nível e GER; toque abre detalhes.
- Táticas Defensiva, Equilibrada e Ofensiva com vantagens/riscos.
- Bônus leve quando a decisão da partida combina com o plano.
- Estúdio do Clube com:
  - nome e sigla;
  - quatro formatos de brasão;
  - oito desenhos;
  - três cores editáveis;
  - dez símbolos;
  - quatro padrões de uniforme;
  - prévia em tempo real;
  - gerador de ideia inicial.
- Recompensa clara de partida: moedas, XP e alteração de rating.

## 5. Melhorias prioritárias seguintes

### Campeonato online compartilhado — v2.2

- Existe uma única temporada ativa de 28 dias.
- Todo clube novo entra automaticamente.
- Ao entrar, o servidor cria um jogo contra cada clube já inscrito.
- Um índice único impede confronto duplicado entre o mesmo par.
- Cada jogador prepara tática e mensagem no próprio horário.
- Quando os dois ficam prontos, o servidor resolve a partida uma única vez.
- Classificação: vitória 3 pontos, empate 1, derrota 0; saldo de gols desempata.
- Interação usa apenas frases esportivas seguras, sem chat livre.
- Tabela e partidas são atualizadas em tempo real.
- Se houver apenas um clube, o jogo explica que o primeiro confronto nascerá quando outro entrar.

### P0 — Integridade e fluxo completo

- Resolver partidas e recompensas no servidor.
- Salvar XP, nível, treino, moedas e rating no Supabase.
- Tornar coleta, treino e resultado idempotentes.
- Criar migração segura para contas que já possuem clube local.

### P1 — Mercado sem frustração

- Peneira apresenta três atletas e permite escolher um.
- Mostrar comparação “melhora/piora” antes de contratar.
- Garantir jogador útil após determinada quantidade de peneiras.
- Dispensa protegida para favoritos, titulares e atletas raros.

### P1 — Partidas melhores

- Três decisões em momentos diferentes, não apenas uma no início.
- Eventos ligados a atletas reais do elenco.
- Substituição simples no intervalo.
- Explicar por que a tática ajudou ou atrapalhou.
- Replay textual curto com os melhores momentos.

### P1 — Conteúdo infantil

- Campanha em mapa com adversários fictícios carismáticos.
- Objetivos curtos e variados, sem exigir entrar muitas vezes ao dia.
- Troféus, uniformes e molduras como recompensa visual.
- Professor Bola reaparece apenas quando existe uma novidade importante.

### P2 — Arte

- Retratos modulares e diversos para os atletas.
- Fundos da Sede, treino, mercado, túnel e estádio.
- Cartas por raridade sem poluição visual.
- Animações curtas para gol, evolução, contratação e título.

## 6. Regras que não devem ser quebradas

- Sem chat livre entre crianças.
- Sem nomes ou imagens reais sem licença.
- Sem loot box paga.
- Sem apagar progresso por inatividade.
- Sem esconder probabilidade/custo importante.
- Sem oferecer dez moedas diferentes.
- Sem colocar um sistema novo antes de ensinar por que ele existe.

## 7. Critério de qualidade

Uma criança que nunca viu o jogo deve conseguir, sem ajuda de adulto:

1. criar um clube em até três minutos;
2. entender qual é seu melhor jogador;
3. treinar um atleta;
4. jogar uma partida;
5. dizer o que precisa fazer para subir de nível;
6. encontrar o ranking;
7. mudar o brasão novamente;
8. pular ou reabrir o tutorial.

Se qualquer uma dessas tarefas exigir explicação externa, o fluxo ainda precisa ser simplificado.
