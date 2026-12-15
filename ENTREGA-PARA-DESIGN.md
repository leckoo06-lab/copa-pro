# Copa Pró — entrega técnica para design

## Estado da entrega

A arquitetura funcional está fechada em 12 blocos. O próximo trabalho deve ser visual: identidade, ilustrações, animações, tipografia, espaçamento, cartas, estádios, retratos e responsividade fina.

Não reescrever regras de progressão, economia, partida, ranking, instalações ou social dentro do HTML. Os arquivos em `src/domain/` são a fonte das regras locais; as migrações em `supabase/` são a autoridade de produção.

## Rotas de teste

| Bloco | Área | Página |
|---|---|---|
| 1 | Fundação visual e componentes | `design-system.html` |
| 2 | Clube, brasão e uniforme | `bloco-2-clube.html` e `bloco-2-estudio.html` |
| 3 | Central do campeonato | `bloco-3-central.html` |
| 4 | Álbum dos Craques | `bloco-4-album.html` |
| 5 | Ranking sazonal | `bloco-5-ranking.html` |
| 6 | Elenco e gestão | `bloco-6-elenco.html` |
| 7 | Partida por eventos | `bloco-7-partida.html` |
| 8 | Táticas e escalação | `bloco-8-taticas.html` |
| 9 | Tutorial/onboarding | já está incorporado no início do jogo |
| 10 | Evolução e coleção | `bloco-10-evolucao.html` |
| 11 | Estádio e instalações | `bloco-11-estadio.html` |
| 12 | Amigos e social seguro | `bloco-12-social.html` |

## Fontes de lógica que o design deve preservar

- `src/domain/album-engine.mjs`
- `src/domain/ranking-engine.mjs`
- `src/domain/lineup-engine.mjs`
- `src/domain/match-engine.mjs`
- `src/domain/tactics-engine.mjs`
- `src/domain/evolution-engine.mjs`
- `src/domain/facilities-engine.mjs`
- `src/domain/social-engine.mjs`

O design pode trocar todo CSS, estrutura de cartões e recursos visuais, desde que mantenha IDs, imports e contratos dos botões ou adapte os seletores com cuidado.

## Regras inegociáveis

1. Sem chat livre entre crianças.
2. Sem loot box paga ou contratação cega.
3. Peneira mostra três candidatos antes do gasto.
4. Preço, recompensa, tempo, XP, placar e rating são calculados no servidor.
5. Toda ação econômica usa request ID, transação e ledger.
6. Derrota ainda ensina e dá progresso mínimo; não apaga torcida nem sequência.
7. Estádio e cosméticos nunca aumentam força competitiva.
8. Amistoso entre amigos não muda rating e não paga moedas.
9. Presença social é aproximada; horário exato fica privado.
10. Bloqueio cancela amizade e desafios; denúncia usa motivos fechados.
11. A tática adversária fica escondida até ambos prepararem o desafio.
12. Nenhum sistema cobra para acelerar espera.

## Migrações de produção

Executar em ordem numérica. Os módulos finais são:

- `11-evolucao-colecao.sql`
- `12-estadio-instalacoes.sql`
- `13-social-seguro.sql`
- `14-fechamento-seguranca.sql`

A migração 14 remove a antiga assinatura de renda do estádio que aceitava resultado do cliente. Ela é obrigatória.

## Recursos visuais que ainda podem ser produzidos

- Retratos modulares e diversos dos atletas fictícios.
- Ilustrações de Centro de Treino, Olheiros, Departamento Médico e cinco níveis de estádio.
- Cartas por raridade com leitura infantil clara.
- Fundos de sede, mercado, túnel, campo e torcida.
- Animações curtas de gol, evolução, contratação, construção e troféu.
- Ícones próprios para moedas, XP, condição, materiais, presença e segurança.
- Estados visuais de carregamento, offline, reconexão, erro e sucesso.

## Modos de teste que não pertencem à produção

Algumas páginas possuem botões como “Simular partida”, “Concluir no modo de teste”, “Simular aceite” e “Simular resposta do amigo”. Eles existem para testar o fluxo sem esperar tempo real ou uma segunda conta. Na integração final, devem aparecer somente em ambiente de desenvolvimento.

## Validação

Os scripts em `scripts/test-*.mjs` verificam regras, contratos das páginas e proteções estruturais do SQL. O build oficial continua sendo `npm run build`.

