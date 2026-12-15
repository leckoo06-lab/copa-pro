# Entrega: liga piloto e Professor Bola

## Treinador

O Professor Bola aparece acima da interface, junto de um balão contextual. “Entendi” registra a etapa neste navegador por conta. Fechar ou Escape recolhe a conversa; “Chamar Professor Bola” reabre. “Parar tutorial” suspende dicas automáticas; o botão permite retomá-las. Não há chat livre nem IA respondendo ao jogador: são orientações preparadas por etapa.

Imagem original gerada com imagegen em modo criação, com transparência: `public/professor-bola-v1.png`. Estilo e posicionamento: `public/copa-pro-coach.css`. Uma pose nesta entrega; outras expressões ficam para depois.

Prompt utilizado:

> Use case: stylized-concept. Asset type: transparent character cutout for a football management game's tutorial dialogue overlay. Create an original friendly Brazilian neighborhood football coach called Professor Bola, a warm middle-aged man with medium brown skin, short salt-and-pepper curly hair, expressive kind eyebrows and small moustache, navy tracksuit with teal panels and yellow piping, whistle on a lanyard, holding a football tactics clipboard in one arm and gesturing invitingly with the other hand as if explaining something directly to the player. Polished hand-drawn 2D mobile game illustration, confident dark outlines, warm cel shading, charming and approachable, matching a cream/navy/teal/yellow football game. Three-quarter body from head to mid-thigh, entire head and both hands visible, strong readable silhouette, centered with modest transparent padding. A single character only. Genuinely transparent background with alpha, no scenery, no floor, no speech bubble, no words, no lettering, no logos, no watermark. This will sit beside an HTML dialogue bubble, so deliver only the character.

## Liga piloto — não ativada em produção

Entrada separada em Jogar → Liga piloto com NPCs. O campeonato antigo não é substituído. Não há recompensas de XP ou Gólions, nem promoções entre categorias nesta etapa.

Em homologação, aplicar `supabase/26-base-ligas-npcs.sql` e depois `supabase/27-ligas-piloto-partidas.sql`. A lista `league_v2.pilot_clubs` começa vazia. É necessário conferir o UUID do clube escolhido e incluí-lo nessa lista por administração; a interface não pode se autorizar. Não executar uma ativação em massa. Nenhuma conta foi apagada.

O piloto oferece tabela de 10 clubes, 9 confrontos próprios, planos para cada tempo e resultado calculado no servidor. A força considera a média dos 11 titulares; ainda não modela posições, cansaço, substituições ou detalhes da futura prancheta.

NPCs respondem à preparação e ao intervalo. Jogos vencidos NPC × NPC são resolvidos pelo botão Atualizar jogos e tabela. Não existe agendamento contínuo: ninguém abrindo/atualizando significa que esses jogos ainda não avançam. O preenchimento automático de uma decisão humana de intervalo expirada também depende de atualização após 24 horas. Não há prazo automático para a primeira preparação humana.

## Validação

- `npm run check`: testes locais e build.
- `scripts/verify-npc-matches-postgres.mjs`: PostgreSQL temporário, aplica 26 e 27 e reaplica 27; nove grupos verificam permissões, isolamento, calendário, concorrência, intervalo, idempotência e tabela.
- Ainda exige homologação visual no navegador e teste integrado com as contas escolhidas no Supabase real. Testes locais não equivalem a liberação geral.

Para conferir o técnico: recarregue a página e toque em Chamar Professor Bola, mesmo se já tiver marcado as dicas como vistas. Confira celular e desktop, fechar, Escape, parar e retomar.
