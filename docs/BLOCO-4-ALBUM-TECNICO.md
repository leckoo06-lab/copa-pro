# Bloco 4 — Álbum dos Craques: contrato técnico

## Objetivo

O Álbum é uma visão da coleção e da evolução dos jogadores do clube. Ele não deve ser a origem soberana de moedas, energia, resultados ou rating. No protótipo local, o motor puro em `src/domain/album-engine.mjs` permite testar todas as regras sem depender da interface. Na versão online, as operações competitivas passam a ser confirmadas pelo servidor.

## Modelo de domínio

### Definição imutável do jogador

Dados publicados pelo jogo e iguais para todos:

- `id`, `name`, `position`, `rarity` e `potential`;
- atributos-base e arquétipo;
- condição de desbloqueio;
- metadados visuais.

### Progresso por clube

Dados que pertencem ao clube do usuário:

- desbloqueado ou bloqueado;
- favorito;
- nível, XP e overall atual;
- energia individual;
- partidas restantes no contrato;
- quantidade e data dos treinos.

### Perfil do clube

- moedas;
- rating competitivo;
- energia do clube e instante da última regeneração;
- fichas de treino;
- vitórias, empates e derrotas.

## Regras implementadas

- pesquisa, filtro por posição e raridade, favoritos, bloqueados e ordenação;
- treino técnico, físico e equilibrado com custo, XP, energia e limite de potencial;
- evolução por curva de XP dependente do nível;
- energia do clube regenerada em intervalos fixos;
- contratos consumidos ao escalar jogadores em uma partida;
- renovação de contrato com custo e limite máximo;
- atualização de campanha e rating depois de uma partida;
- desbloqueios baseados em vitórias, rating ou treinos;
- comparação de até dois atletas;
- serialização versionada e migração de um formato legado de favoritos.

## Fronteira cliente/servidor

### Pode acontecer no cliente

- busca, filtros, ordenação e comparação;
- estado visual de modais e painéis;
- prévia do custo e do ganho de uma ação;
- cache local do último estado confirmado pelo servidor.

### Deve ser confirmado no servidor

- treino e consumo de fichas;
- regeneração e consumo de energia;
- compra e renovação de contrato;
- escalação válida e disponibilidade do atleta;
- resultado da partida, recompensas e rating;
- desbloqueio de jogador;
- concessão ou gasto de moedas.

O relógio do navegador nunca será fonte de verdade. O servidor calcula intervalos usando seu próprio horário e devolve `serverTime` e `nextEnergyAt`.

## Comandos previstos

Cada comando mutável recebe `requestId` único para ser idempotente. Uma repetição causada por conexão instável devolve o mesmo resultado, sem cobrar duas vezes.

- `train_player(requestId, playerId, trainingType)`
- `renew_contract(requestId, playerId, matches)`
- `submit_lineup(requestId, seasonId, matchId, playerIds)`
- `complete_match(requestId, matchId, signedSimulation)`
- `toggle_favorite(playerId)` — pode usar atualização otimista

## Eventos de auditoria

As ações relevantes devem gerar eventos append-only:

- `player_trained`;
- `contract_renewed`;
- `lineup_submitted`;
- `match_completed`;
- `player_unlocked`;
- `currency_changed`;
- `rating_changed`.

O evento registra `clubId`, `seasonId`, `requestId`, instante do servidor, valores anteriores e posteriores e o motivo da alteração.

## Persistência sugerida

- `player_catalog`: catálogo global e versionado;
- `club_players`: progresso do atleta por clube;
- `club_wallets`: moedas e fichas com versão otimista;
- `club_energy`: energia e instante-base de regeneração;
- `club_lineups`: escalações salvas por formação;
- `season_entries`: campanha e rating no campeonato;
- `domain_events`: auditoria imutável;
- `processed_requests`: garantia de idempotência.

Atualizações críticas devem ocorrer em uma única transação no banco. A linha do clube pode usar um campo `version`; se dois dispositivos alterarem o mesmo estado, a segunda operação recebe conflito e recarrega o estado atual.

## Segurança e antitrapaça

- políticas de acesso sempre vinculadas ao usuário autenticado e ao clube que ele controla;
- nenhuma função competitiva aceita moedas, XP, rating ou placar calculados pelo cliente;
- limites de frequência para treino, renovação e envio de escalação;
- resultado assinado pelo serviço de simulação;
- verificação de exatamente 11 atletas elegíveis e sem duplicidade;
- validação de contrato e energia dentro da mesma transação que inicia a partida;
- histórico suficiente para reverter recompensas em caso de partida anulada.

## Estratégia de testes

O arquivo `scripts/test-album-engine.mjs` cobre estado inicial, filtros, treino, ausência de recursos, regeneração, partida, desbloqueio, comparação, contratos, resumo do elenco, serialização e migração. A próxima camada de testes deve incluir:

1. concorrência entre dois dispositivos;
2. repetição do mesmo `requestId`;
3. alteração do relógio local;
4. escalações duplicadas ou incompletas;
5. falha no meio de uma transação;
6. reconexão depois de uma partida;
7. mudança de temporada e preservação do histórico.

## Próximo incremento técnico

Transformar os comandos acima em funções transacionais no Supabase, criar as tabelas com RLS e conectar a página apenas como cliente dessas funções. A interface não deve reproduzir regras competitivas; ela apenas exibe o estado confirmado e solicita comandos.
