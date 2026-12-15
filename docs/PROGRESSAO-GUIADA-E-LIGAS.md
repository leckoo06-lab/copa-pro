# Direção aprovada — começo simples, profundidade progressiva

## Primeira entrega: apresentação guiada

- Início com próximo jogo, elenco e tabela. Atividades adicionais recolhidas.
- Nível oficial de club_progress, com fallback de leitura de clubs para registros antigos; nunca usar nível local para os marcos.
- Etapas de aprendizado: turma (1), bairro (3), cidade (6), competitivo (10). Não são promoções de divisão.
- Mercado/peneira apresentados no 3, instalações no 6, centro tático no 10. Requisitos adicionais de cada operação continuam validados pelos RPCs existentes.
- Esses bloqueios são de descoberta da interface, não novas regras de autorização do banco. Rotas/protótipos antigos ainda precisam de revisão antes de tratar os desbloqueios como regras globais.
- Professor Bola contextual, sem sobreposição. Parar/retomar e dispensar por área são preferências locais por usuário, não progresso econômico. Sem nova arte do personagem nesta entrega.
- Contas, saldos e resultados preservados.

## Próxima entrega necessária: ligas preenchidas com NPCs

Base isolada implementada em `supabase/26-base-ligas-npcs.sql` e validada em PostgreSQL local; ainda NÃO integrada nem ativada. O banco atual continua com uma temporada ativa global e clubes associados a profiles. Nenhuma conta falsa foi criada e nenhum clube real mudou de proprietário. Consulte `docs/LIGAS-NPCS-BASE.md` para o estado exato da entrega.

Plano de migração isolado:

1. Introduzir grupos de liga por categoria e vagas estáveis, sem mudar a temporada histórica.
2. Representar NPC explicitamente, sem credencial de acesso. Identificar na tabela e nos confrontos.
3. Criar calendário completo para a lotação da liga; força dos NPCs definida pela categoria, não por resultado desejado.
4. Inscrever pessoas sob lock transacional: substituir somente vaga NPC sem preparação, partida iniciada ou resultado; impedir duas pessoas de ocupar a mesma vaga.
5. Se não houver vaga segura, abrir outro grupo preenchido por NPCs. Nunca bloquear o jogador aguardando população suficiente.
6. NPC prepara e responde ao intervalo pelo servidor. Encerramento e recompensas idempotentes, inclusive NPC contra NPC; sem premiar contas NPC com recursos transferíveis.
7. Preservar partidas/placares anteriores. Migrar grupos somente em fronteira de temporada; não alterar adversários de partidas em andamento.
8. Testar concorrência, duplicação, acesso de outro clube, recuperação após falha, substituição recusada após estreia, calendário cheio e fechamento de temporada em banco local antes da publicação.

Pendentes também: promoção/rebaixamento por categoria, balanceamento de força e recompensas, patrocínios, imagens/poses do treinador e motor técnico detalhado. Não anunciar essas funções como disponíveis.

Publicação da primeira entrega: Cloudflare → copa-pro → New deployment → pasta COPA-PRO-INICIO-GUIADO. Nenhum SQL desta etapa. A versão inclui sons, transmissão e correções anteriores.
