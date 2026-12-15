# Gólions — primeira etapa

Implementação de interface preparada em 03/09/2026. Não aplicada ao site público pelo assistente. Sem alteração de SQL, saldos ou contas.

## O que muda

- Energia e Gólions no cabeçalho são botões acessíveis por teclado e toque, com nomes descritivos e alvo mínimo de 44px.
- O cabeçalho lê somente `club_wallets.coins` para Gólions (GL), a mesma carteira usada pelas funções online de mercado, missões diárias e instalações. Não soma `profiles.coins` nem `bonus_coins` de armazenamento local.
- Finanças mostra saldo oficial, até 20 lançamentos recentes de `wallet_ledger` e atalhos para evolução/missões diárias, campeonato e estádio. A carteira inicial de 500 definida na camada 11 pode não ter lançamento no extrato; o extrato não pretende reconstruir o saldo total.
- O painel explica e preserva separadamente o saldo antigo de `profiles.coins`. Não houve transferência, conversão nem criação de créditos. As missões de duração continuam pagando nesse sistema anterior e estão identificadas na interface. Unificar economicamente os dois sistemas é uma próxima migração, não algo concluído por esta etapa.
- O nome Gólions é usado nas telas online integradas. As páginas antigas de demonstração não foram reescritas nem devem ser tratadas como fonte financeira oficial.
- Energia usa o registro de `profiles`, projeta a recuperação de 1 ponto/30 minutos até `energy_max` e informa que o relógio é uma previsão. O início de missão valida e atualiza energia no servidor. O relógio do dispositivo pode alterar a previsão, mas nunca autoriza consumo ou compra.
- Não há compra de energia, Gólions por dinheiro real, negociação, itens ou patrocinadores nesta entrega. Não foram apagadas contas.

## Segurança e estados

O novo módulo só faz consultas de leitura pelo cliente autenticado. Carteira/extrato filtram o clube e perfil filtra o usuário; as políticas RLS existentes são a autorização efetiva. Não há service role no navegador, nova RPC nem escrita no banco. O módulo não é uma camada de autorização para outras partes do jogo.

Sem carteira/perfil ou em falha de conexão, não inventa zero nem usa bônus locais. O topo permanece indisponível e os painéis oferecem nova tentativa. Uma falha apenas no extrato preserva o saldo consultado, mas avisa que o histórico não carregou. Respostas de telas/contas anteriores são descartadas; a navegação limpa o contador do painel e a entrada nos painéis encerra assinaturas da arena anterior.

Saldo e extrato são leituras separadas, não um snapshot transacional. Uma movimentação concorrente pode exigir Atualizar carteira e extrato. O painel consulta até 20 registros, sem paginação nesta etapa.

## Verificação

`scripts/test-resources-ui.mjs` executa o módulo real em um ambiente de teste com DOM e Supabase simulados: carteira oficial versus perfil/bônus local, recuperação e limite de energia, relógio inválido, ações de navegação, extrato limitado e filtrado, erros, carteira ausente, troca de conta com respostas atrasadas, limpeza do contador, acessibilidade estrutural e ausência de chamadas de escrita.

`npm run check` executa toda a suíte e a build. Não foi feita inspeção visual nem teste com contas reais no navegador nesta etapa; a prévia local foi aberta após resposta HTTP 200. Validar visualmente em celular e computador após publicação.

## Publicação no fluxo existente

Manter Cloudflare Workers → `copa-pro`. Não trocar hospedagem para Sites nem modificar `.openai/hosting.json`.

1. Usar somente a pasta pública `release/COPA-PRO-GOLIONS`, preparada a partir da build validada.
2. Cloudflare → Workers & Pages → copa-pro → New deployment.
3. Selecionar o conteúdo da pasta indicada e publicar com Deploy.
4. Não enviar `dist/server`, `dist/.openai`, scripts, SQL ou credenciais. Não enviar o projeto inteiro.
5. Reabrir o jogo/recarregar para ativar o cache `copa-pro-v3-5`.
6. Entrar em conta própria existente; clicar na energia e no saldo GL. Conferir que o saldo corresponde à carteira de mercado/instalações. Reabrir os painéis e testar os atalhos. O saldo antigo permanece visível em Finanças, separado.

Não é necessário executar SQL nem republicar a Edge Function `account-access`. Cadastro/recuperação Turnstile continuam usando a origem de produção; não testar novos cadastros pelo localhost.
