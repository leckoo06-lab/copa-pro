# Copa Pró — Escopo Mestre do Jogo

> Documento vivo de produto, design, regras e implementação. Ele define **o jogo que será construído**; o código atual é a base técnica, não o limite do projeto.
>
> Atualizado em 2026-08-29 · Escopo-alvo v2.0 · Estado atual do app: v1.5

---

## 1. Visão do produto

**Copa Pró** será um RPG online de futebol, simples para uma criança aprender e profundo o bastante para manter amigos competindo por semanas. Cada pessoa cria seu clube, monta o elenco, treina jogadores, realiza missões, disputa partidas e torneios, coleciona títulos e sobe em rankings por temporada.

O jogo usa como referência estrutural o ciclo de RPG de navegador do Ninja Saga — criar identidade, evoluir, cumprir missões, competir e socializar — mas com universo, regras, interface, arte e conteúdo próprios de futebol.

### Promessa ao jogador

> “Crie seu clube, descubra craques, monte sua estratégia e prove que é o melhor entre seus amigos.”

### Pilares

1. **Meu clube, minha identidade:** nome, escudo, uniforme, estádio e coleção.
2. **Evolução sempre visível:** cada sessão melhora clube, jogadores ou posição no ranking.
3. **Decisões simples com consequência:** escalação, formação, treino e tática importam.
4. **Competição segura entre amigos:** ranking, duelos, temporadas e títulos.
5. **Fácil no celular/tablet:** botões grandes, pouco texto, feedback visual e partidas rápidas.

### Público e plataforma

- Público inicial: jogador, primo e amigos; recomendado para 7+ anos.
- Plataforma principal: navegador móvel/tablet, instalável como PWA.
- Partidas curtas; progresso de missões continua com o jogo fechado.
- Idioma inicial: português do Brasil.
- Arquitetura atual: `index.html` + Supabase; deve ser modularizada conforme o jogo crescer.

### Fora do escopo inicial

- Jogadores, clubes, brasões ou campeonatos reais licenciados no modo online.
- Mercado com dinheiro real, loot boxes pagas ou troca de itens entre jogadores.
- Chat livre entre crianças.
- Simulação 3D em tempo real.
- Onze jogadores controlados individualmente em campo.

---

## 2. Estado atual e direção

### Já existe na v1.5

- Chave local de 8/16/32 times, placar, pênaltis e campeão.
- Cerca de 181 times para uso local, busca e categorias.
- Oficina de escudos e times próprios salvos no aparelho.
- Histórico local de campeões.
- PWA com ícone e tela cheia.
- Conta online por nick e senha, perfil, XP, nível, moedas, energia e pontos.
- Missões cronometradas, ranking básico e presença online via Supabase.
- Funções de servidor e RLS básicas contra alteração direta dos atributos.

### Mudança obrigatória

O modo online não começa em “fazer treino”. A jornada correta é:

```text
CADASTRO → CRIAR CLUBE → RECEBER ELENCO → MONTAR TIME → JOGAR
     → GANHAR RECURSOS → TREINAR/CONTRATAR → COMPETIR → SUBIR NO RANKING
```

Missões são um sistema de apoio à evolução, não o centro do jogo.

---

## 3. Experiência principal

### Loop curto — 2 a 5 minutos

1. Coletar recompensa pronta.
2. Ajustar escalação ou treino.
3. Jogar uma partida rápida ou iniciar uma atividade.
4. Receber moedas, XP, pontos de temporada e progresso de objetivos.

### Loop diário — 10 a 20 minutos

1. Abrir bônus diário.
2. Completar 3 objetivos do dia.
3. Fazer 1–3 partidas.
4. Melhorar um jogador ou instalação.
5. Conferir amigos, temporada e ranking.

### Loop semanal/sazonal

1. Classificar-se em uma divisão.
2. Disputar liga, copa e desafios especiais.
3. Subir ou cair de divisão ao encerrar a temporada.
4. Ganhar troféu, moldura, uniforme ou moeda conforme a colocação.

---

## 4. Jornada do novo jogador

### Passo 1 — Conta

- Nick único de 3–16 caracteres, confirmação de senha e botão de mostrar senha.
- Checagem de disponibilidade do nick enquanto digita.
- Aviso simples para guardar a senha; recuperação por código de responsável fica para fase futura.
- Termos e privacidade em linguagem simples quando o jogo for aberto ao público.

### Passo 2 — Criar o clube

- Nome do clube com validação e filtro de palavras inadequadas.
- Sigla de 2–4 letras.
- Cidade/região apenas cosmética e opcional.
- Escudo criado na Oficina: formato, símbolo e até 3 cores.
- Uniforme inicial: camisa, calção, meião e cores.
- Prévia do cartão do clube antes de confirmar.

### Passo 3 — Elenco inicial

- Receber **11 jogadores fictícios + 3 reservas**; não usar nomes de atletas reais.
- Qualidade inicial equilibrada para ninguém obter vantagem aleatória enorme.
- Tutorial destaca posições, estrelas e química sem despejar muitas regras.
- Um jogador “promessa” é escolhido pelo usuário entre três opções.

### Passo 4 — Primeira escalação

- Formação inicial 4-3-3; outras formações são desbloqueadas por nível.
- Arrastar/tocar jogador e posição; botão “Melhor time” para montagem automática.
- Alertas: posição errada, jogador cansado, vaga vazia e goleiro ausente.

### Passo 5 — Primeira partida guiada

- Adversário controlado pelo jogo e mais fraco.
- Tutorial apresenta ataque, defesa e uma decisão tática.
- Vitória garantida sem mostrar que é garantida.
- Recompensa suficiente para a primeira evolução.

### Passo 6 — Liberação da sede

- Abrem Início, Elenco, Jogar, Treino e Ranking.
- Mercado, Estádio, Amigos e Competições abrem gradualmente.
- O onboarding só termina após o jogador melhorar uma carta e coletar a recompensa.

---

## 5. Sistemas do jogo

### 5.1 Conta e perfil

- Um perfil e um clube por conta no lançamento.
- Campos visíveis: nick, avatar, nível, divisão, clube, títulos e última atividade.
- Configurações: som, música, vibração, notificações, acessibilidade e sair.
- Sem exposição de e-mail, data de nascimento ou dados pessoais no ranking.

### 5.2 Clube

- Nível do clube: 1–50 no lançamento.
- XP do clube vem de partidas, missões e objetivos; não é gasto.
- Força do time é calculada a partir dos titulares, formação, entrosamento, energia e tática.
- Personalizações: escudo, uniforme, apelido, estádio e molduras de temporada.

### 5.3 Jogadores

Cada jogador fictício possui nome, retrato, raridade, posição principal e alternativas, nível, XP, potencial, perna dominante, energia, moral, entrosamento e habilidade especial opcional. Seus seis atributos são **Ritmo, Chute, Passe, Drible, Defesa e Físico**.

- Interface infantil: 1–5 estrelas + cor de raridade.
- Detalhe: overall de 40–99 e atributos numéricos.
- Raridades: Comum, Promessa, Destaque, Craque e Lenda.
- Overall calculado no servidor com pesos específicos por posição.
- XP vem de jogos e treinos; marcos de evolução gastam moedas.
- Limite de nível depende da raridade; promoção usa materiais obtidos jogando.
- Nenhuma compra garante vitória; monetização futura deve priorizar cosméticos.

### 5.4 Elenco, formação e tática

- 11 titulares + até 7 reservas; elenco máximo inicial: 30.
- Formações: 4-3-3, 4-4-2, 4-2-3-1, 3-5-2 e 5-3-2.
- Táticas: Equilibrada, Ofensiva, Defensiva, Contra-ataque e Pressão.
- Capitão, cobrador de falta e de pênalti.
- Entrosamento cresce por posição correta, sequência juntos e afinidade tática.
- Botão automático respeita posição, energia e maior força total.

### 5.5 Partida

O MVP usa partida tática 2D por eventos, não futebol de ação em tempo real.

1. Pré-jogo: comparar força, escolher formação, tática e bônus permitido.
2. Primeiro tempo: eventos animados e 1–2 decisões.
3. Intervalo: trocar jogadores ou tática.
4. Segundo tempo: novos eventos e reação do adversário.
5. Resultado: placar, melhores momentos, craque, XP e recompensas.

O cliente envia apenas escalação e escolhas permitidas. O servidor valida posse, energia e competição; calcula o resultado por força dos setores, tática, entrosamento, fadiga e aleatoriedade limitada; grava semente e eventos para auditoria/replay. Time forte tem vantagem, nunca vitória automática.

Modos: tutorial contra CPU, amistoso, campanha PvE, copa, liga, duelo assíncrono entre amigos e Copa local no mesmo aparelho.

### 5.6 Missões e atividades com tempo

- Só aparecem depois do clube criado.
- Uma atividade ativa no MVP; filas adicionais podem ser desbloqueadas no futuro.
- Duração e recompensa são configuradas no servidor.
- Exemplos: treino técnico (30 min), amistoso regional (2 h), peneira (4 h), excursão (8 h).
- Coleta concede recompensa uma vez e gera histórico econômico.
- Peneira oferece escolha entre candidatos, reduzindo frustração aleatória.

### 5.7 Mercado e contratos

- Mercado rotativo de jogadores fictícios, atualizado pelo servidor.
- Preço por raridade, nível e potencial; detalhes visíveis antes da contratação.
- Peneira apresenta 3 candidatos e permite escolher 1.
- Dispensar exige confirmação e devolve poucas moedas.
- Favoritos/bloqueados não podem ser dispensados.
- Sem leilão entre jogadores no lançamento.

### 5.8 Treino

- Escolher jogador, foco e duração.
- Focos: finalização, passe, marcação, velocidade, físico e goleiro.
- Treino consome condição ou vaga de treino, não uma energia sem explicação.
- Resultado mostra antes/depois e progresso para o próximo nível.
- Treino coletivo melhora entrosamento e moral.

### 5.9 Energia, condição e moral

- **Energia da conta** limita missões e regenera com o tempo.
- **Condição do jogador** cai em partidas e recupera com descanso.
- Moral é bônus leve e nunca pune por ficar dias sem entrar.
- Valores e tempos ficam na configuração do servidor.

### 5.10 Economia

- **Moedas:** contratos, evolução e instalações.
- **Fichas de temporada:** competição e cosméticos especiais.
- **Materiais:** promoção de jogadores, com poucas categorias.
- Fontes: partidas, missões, objetivos, conquistas, temporada e bônus diário.
- Saídas: contratos, treino, promoção, estádio e cosméticos.
- Toda alteração gera lançamento em `wallet_ledger`.
- Cliente nunca define recompensa, preço ou resultado.
- Limites diários combatem exploração sem bloquear uso normal.
- Balancear em planilha/simulação antes de cada temporada.

### 5.11 Objetivos, conquistas e coleção

- 3 objetivos diários curtos e 3 semanais.
- Conquistas permanentes: primeira vitória, 10 jogos, campeão invicto etc.
- Álbum de jogadores encontrados, troféus, uniformes e emblemas.
- Recompensas não resgatadas ficam disponíveis por período configurado.

### 5.12 Estádio e instalações

- Futuro: Centro de Treino, Olheiro, Departamento Médico e Estádio.
- Poucos níveis, custos claros e benefício transparente.
- Estádio e torcida serão um eixo cosmético de longo prazo.

### 5.13 Social seguro

- Adicionar amigo por nick/código.
- Mostrar online, última atividade aproximada, clube e divisão.
- Desafio assíncrono e comparação de troféus.
- Somente frases/emojis pré-definidos; sem chat livre no lançamento.
- Bloquear/remover amigo e denunciar nomes.
- Clãs/Ligas de amigos só após duelo e moderação estarem estáveis.

---

## 6. Competições e temporadas

### Campanha PvE

- Mapa de bairros, cidades e estádios fictícios.
- Três objetivos opcionais por fase.
- Clubes-chefe com identidade e tática marcantes.

### Copa

- Chave de 8 ou 16 clubes no online; 8/16/32 continuam no local.
- Empate: prorrogação resumida e pênaltis.
- Recompensa crescente por fase e celebração especial do campeão.

### Liga de temporada

- Temporada recomendada: 28 dias.
- Divisões: Várzea, Municipal, Estadual, Nacional, Continental e Mundial.
- Vitória 3 pontos, empate 1, derrota 0; desempate por saldo, gols e confronto direto quando aplicável.
- Pareamento por divisão e força aproximada, evitando repetições.
- Promoção/rebaixamento e reinício parcial da classificação ao final.

### Duelo assíncrono

- Desafiante registra time/tática; desafiado responde dentro do prazo.
- Resultado revelado após as etapas necessárias.
- Limite diário de duelos que valem ranking.
- Amistosos podem ser ilimitados, mas sem recompensa explorável.

---

## 7. Ranking dos jogadores

Ranking é uma tela principal, não uma lista escondida na Arena.

### Tipos

1. **Temporada:** classificação competitiva atual; principal.
2. **Amigos:** somente amigos aceitos.
3. **Global:** todos os jogadores ativos e elegíveis.
4. **Força do elenco:** vitrine, sem decidir o campeão.
5. **Títulos:** histórico acumulado.

### Regras

- Ranking sazonal usa `rating` e divisão; pontos de missões não contam.
- Entrada após onboarding e 3 partidas de colocação.
- Vitória contra adversário forte vale mais rating; abandono repetido penaliza.
- Inatividade não apaga conquistas; afeta apenas ranking sazonal após prazo configurado.
- Desempate: rating, vitórias, saldo de gols e data em que atingiu a pontuação.
- Resultado suspeito fica pendente até validação.

### Tela

- Cabeçalho com temporada, tempo restante e regras.
- Cartão fixo “Sua posição”: colocação, divisão, rating, variação e zona de promoção.
- Pódio visual de 1º, 2º e 3º com escudo, nick e clube.
- Lista paginada/virtualizada: posição, escudo, nick, clube, divisão, jogos, vitórias e rating.
- Abas Temporada / Amigos / Global / Força / Títulos.
- Filtro por divisão e busca por nick/clube.
- Indicadores: subiu, caiu, novo, online e amigo.
- Tocar na linha abre perfil público, comparação, troféus e desafio.
- Nunca mostrar senha, e-mail, UUID ou dados pessoais.

### Recompensas de temporada

- Faixas de colocação, não apenas top 3.
- Fichas, moedas, moldura, uniforme e troféu no perfil.
- Tela final mostra colocação, promoção/rebaixamento e recibo.

---

## 8. Mapa completo de telas

### Entrada

1. Splash/carregamento e estado offline.
2. Capa: Jogar, Copa Local, Novidades e Configurações.
3. Entrar / Criar conta / Recuperação futura.
4. Onboarding de clube em etapas.

### Navegação principal

Barra inferior com **Início · Elenco · Jogar · Clube · Ranking**. Sistemas secundários vivem dentro dessas áreas.

### Início/Sede

- Clube, moedas, energia e notificações.
- Próxima ação recomendada.
- Atividade atual e botão coletar.
- Objetivos diários, próximo jogo e eventos.

### Elenco

- Campo, titulares, reservas e força por setor.
- Formação, tática, filtros e detalhe do jogador.
- Evolução, treino e bloqueio de dispensa.

### Jogar

- Campanha, Copa, Liga, Amistoso, Amigos e Local.
- Pré-jogo, partida, intervalo, resultado e replay.

### Clube

- Perfil/personalização, Mercado, Peneira, Treino, Atividades, Estádio, Álbum, Troféus e Amigos.

### Ranking

- Tela especificada na seção 7.

### Sistema

- Caixa de entrada, recompensas, novidades, ajuda, configurações, acessibilidade, privacidade e sair.
- Estados de erro, manutenção, atualização obrigatória e reconexão.

---

## 9. Direção visual, som e imagens

### Estilo

- Futebol vibrante e amigável: gramado, refletores, arquibancada e cartões.
- Formas arredondadas, contraste alto, tipografia larga e números legíveis.
- Identidade própria; não reproduzir telas, personagens ou símbolos do Ninja Saga.
- Cor nunca comunica sozinha: usar também texto e ícone.

### Pacote de arte necessário

- Logo horizontal, ícones PWA e splash.
- Fundos: sede, túnel, vestiário, campo, treino, mercado e ranking.
- Campo tático 2D e marcadores por posição.
- Molduras de cartas por raridade.
- Retratos modulares de jogadores fictícios com diversidade.
- 12 escudos fictícios e peças da Oficina.
- Uniformes base e variações.
- Troféus por divisão/temporada.
- Ícones de atributos, moedas, energia, XP, materiais e estados.
- Efeitos de gol, defesa, contratação, evolução, promoção e título.

Antes da arte final, criar um **guia de estilo de uma página** e aprovar uma tela-chave (Sede). Depois gerar imagens em lotes com prompts, dimensões, transparência e nomes padronizados. Usar WebP otimizado e registrar origem/licença.

### Áudio

- Música curta opcional e sons de toque, apito, chute, gol, defesa, recompensa e título.
- Som desligável; nenhuma informação depende apenas de áudio.

---

## 10. Arquitetura técnica alvo

### Cliente

- Migrar gradualmente o arquivo único para módulos de autenticação, estado, UI, jogo, dados e serviços.
- PWA responsiva: retrato como padrão e paisagem nas partidas/chaves.
- Cache apenas de assets/dados públicos; nunca segredos.
- Estado otimista só em cosméticos; economia e partida aguardam servidor.

### Servidor Supabase

- PostgreSQL como fonte de verdade.
- Auth interno separado do nick público.
- RPCs/Edge Functions restritas para toda ação competitiva ou econômica.
- Realtime para presença, convites e ranking; nunca para confiar em placar calculado no cliente.
- Escudos do MVP usam JSON e peças pré-definidas.

### Entidades principais

| Grupo | Tabelas/entidades |
|---|---|
| Identidade | `profiles`, `clubs`, `club_cosmetics`, `friendships`, `presence` |
| Elenco | `player_templates`, `owned_players`, `lineups`, `lineup_slots`, `formations` |
| Progressão | `club_progress`, `player_progress`, `training_jobs`, `mission_defs`, `active_missions` |
| Economia | `wallets`, `wallet_ledger`, `shop_offers`, `market_rotations`, `inventory` |
| Partida | `matches`, `match_sides`, `match_lineups`, `match_events`, `match_rewards` |
| Competição | `seasons`, `divisions`, `competitions`, `competition_entries`, `standings` |
| Ranking | `ratings`, `rating_history`, views/materialized views de placar |
| Conteúdo | `objectives`, `objective_progress`, `achievements`, `inbox_rewards`, `game_config` |
| Segurança | `audit_events`, `reports`, `name_moderation`, `rate_limits` |

### Funções essenciais

- `check_nick_available`, `register_profile`, `create_club`, `grant_starter_squad`.
- `save_lineup`, `start_training`, `collect_training`, `start_mission`, `collect_mission`.
- `sign_player`, `release_player`, `refresh_market`.
- `create_match`, `submit_match_choice`, `resolve_match`, `claim_match_reward`.
- `join_competition`, `update_standings`, `finalize_season`, `claim_season_reward`.

Todas recebem apenas identificadores e escolhas; preços, recompensas, tempo, chance e saldo são calculados no servidor.

### Segurança e integridade

- RLS em tudo; negar escrita direta em economia, elenco, partida e ranking.
- Idempotência em coleta, contratação e recompensa.
- Transações com bloqueio de linha para saldo/inventário.
- Rate limit e logs de ações importantes.
- Horário sempre do servidor.
- Versão de regras registrada em cada partida.
- Backups e migrações versionadas; desenvolvimento e produção separados.

### Privacidade infantil

- Coletar o mínimo possível.
- Nicks e nomes moderáveis; denúncia e bloqueio.
- Sem chat livre, anúncios comportamentais ou localização precisa.
- Antes de cadastro público infantil, revisar LGPD e consentimento do responsável.

---

## 11. Requisitos de qualidade

- Tela principal em até 3 s numa conexão móvel razoável após primeiro acesso.
- Feedback visual em até 150 ms; operações remotas mostram progresso.
- Interface desde 360 px, confortável em tablet; alvos de toque ≥ 44×44 px.
- Contraste WCAG AA, redução de movimento e modo sem som.
- Fechar/reabrir não perde nem duplica recompensa.
- Reconexão não duplica partida, compra ou coleta.
- Ranking paginado; nunca baixar todos os perfis.
- Logs não expõem token, senha ou chave.

### Métricas

- conclusão do onboarding e tempo até primeira partida/evolução;
- retorno no dia seguinte e após 7 dias;
- partidas/dia, abandono e equilíbrio de vitórias;
- distribuição por divisão;
- fontes/saídas de moedas e inflação;
- uso de formações, táticas e sistemas;
- denúncias e falhas de integridade.

---

## 12. Roadmap executável

### Fase 0 — Fundação e protótipo

- Congelar direção, mapear banco v1.5 e criar design system.
- Protótipo navegável de Sede, Elenco, Detalhe e Ranking.
- Fórmulas iniciais em configuração/planilha.
- **Saída:** fluxo completo validado visualmente.

### Fase 1 — Clube e elenco

- Cadastro robusto, onboarding, clube, escudo, uniforme.
- Elenco inicial, cartas, detalhe, 4-3-3 e melhor time.
- Migração segura de perfis v1.5.
- **Saída:** conta nova escala o time; conta antiga migra sem perda.

### Fase 2 — Partida e progressão

- Motor no servidor, tutorial, CPU, resultado, XP e histórico.
- Treino e missões ligados ao elenco.
- **Saída:** log reproduz partida e recompensa não duplica.

### Fase 3 — Mercado e economia

- Mercado, peneira com escolha, dispensa protegida, ledger, objetivos e bônus.
- **Saída:** simulação mostra economia sustentável por 30 dias.

### Fase 4 — Ranking e temporada

- Colocação, divisões, rating, tela completa, recompensas, Liga e Copa.
- **Saída:** temporada inicia, atualiza e encerra automaticamente em homologação.

### Fase 5 — Amigos e duelo

- Amigos, convites, perfil público, desafio assíncrono e frases seguras.
- **Saída:** duelo funciona com jogadores em horários diferentes.

### Fase 6 — Conteúdo e polimento

- Campanha, instalações, álbum, sons, arte final, performance e operação.
- **Saída:** testes em celulares/tablets e plano de rollback aprovados.

---

## 13. Critérios de aceite do MVP

O MVP online está pronto quando um jogador consegue:

1. criar conta com nick único;
2. criar clube, escudo e uniforme;
3. receber elenco fictício e montar 11 titulares;
4. terminar uma partida validada pelo servidor;
5. ganhar/gastar moedas sem alteração direta no cliente;
6. treinar e evoluir um jogador;
7. contratar pelo mercado/peneira;
8. entrar no ranking após colocação;
9. consultar perfil, posição e histórico;
10. fechar e reabrir sem perder progresso nem duplicar recompensa.

O modo de Copa local deve continuar funcionando sem conta.

---

## 14. Decisões adotadas

- Jogadores **fictícios**, com renomeação futura moderada.
- Elenco inicial: **11 titulares + 3 reservas**, equilibrados.
- Qualidade: **estrelas na superfície e overall no detalhe**.
- Partida online: **tática 2D por eventos**, resolvida no servidor.
- Temporada: **28 dias**, configurável.
- Ranking principal: **rating sazonal**, separado de XP e força.
- Sem monetização ou chat livre no MVP.
- Arte após guia visual e protótipo da Sede.

Mudanças devem registrar impacto em banco, interface, balanceamento e roadmap.

---

## 15. Próximo passo recomendado

Não começar por novas missões nem mercado. O próximo pacote é a **Fase 0 + início da Fase 1**:

1. inventariar código e schema v1.5;
2. desenhar modelo de dados v2 e migração;
3. criar wireframes de Sede, Elenco, Jogador e Ranking;
4. aprovar o guia visual;
5. implementar onboarding → clube → elenco → escalação.

Ao final, o jogo terá base coerente para receber partidas, mercado, temporadas e imagens sem refazer toda a lógica.
