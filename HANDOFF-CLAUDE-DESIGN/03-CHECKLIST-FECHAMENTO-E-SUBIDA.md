# Checklist de fechamento e subida

## Fase A — inventário e proteção

- [ ] Ler todo o pacote de handoff.
- [ ] Abrir as 12 rotas e mapear IDs, eventos e estados.
- [ ] Registrar a lista de arquivos que serão alterados.
- [ ] Preservar `src/domain`, `supabase` e contratos dos testes.
- [ ] Confirmar que o servidor local inicia em `http://127.0.0.1:8765/`.

## Fase B — sistema visual

- [ ] Centralizar tokens de cor, tipografia, sombra, borda, espaço e movimento.
- [ ] Criar botões primário, secundário, perigo, desabilitado, carregando e pressionado.
- [ ] Criar superfícies de papel, cartão recortado, faixa, ingresso e prancheta.
- [ ] Criar componentes de placar, XP, energia, moeda, cronômetro, notificação e tooltip.
- [ ] Garantir contraste e foco de teclado.
- [ ] Implementar `prefers-reduced-motion`.

## Fase C — shell e navegação

- [ ] Unificar cabeçalho do clube.
- [ ] Unificar navegação Início, Elenco, Jogar, Clube e Ranking.
- [ ] Definir comportamento de voltar em telas internas.
- [ ] Implementar estados offline, reconectando, erro e atualização obrigatória.
- [ ] Manter a próxima partida como foco da tela inicial.

## Fase D — redesenho por camada

- [ ] Aplicar o mapa das 12 camadas.
- [ ] Substituir emojis por ícones ou arte própria.
- [ ] Criar retratos fictícios consistentes.
- [ ] Criar família de escudos sem marcas reais.
- [ ] Criar cinco níveis visuais das instalações.
- [ ] Criar raridades legíveis sem efeito de cassino.
- [ ] Desenhar telas vazias, bloqueadas e concluídas.

## Fase E — integração de produção

- [ ] Manter preços, tempos, recompensas e resultados vindos dos motores/servidor.
- [ ] Não criar regras no CSS ou duplicar cálculos no HTML.
- [ ] Esconder `Simular partida`, `Concluir no modo de teste`, `Simular aceite` e equivalentes fora do ambiente de desenvolvimento.
- [ ] Não mostrar valores falsos durante carregamento; usar skeleton ou estado pendente.
- [ ] Confirmar que ações econômicas aguardam o servidor.
- [ ] Confirmar que mensagens sociais continuam limitadas à lista segura.

## Fase F — assets e performance

- [ ] Usar SVG para ícones e geometria simples.
- [ ] Usar WebP/AVIF para ilustrações quando compatível; manter PNG quando transparência/qualidade exigir.
- [ ] Definir dimensões para evitar layout shift.
- [ ] Carregar primeiro apenas assets acima da dobra.
- [ ] Evitar imagens com textos funcionais embutidos.
- [ ] Verificar peso total em rede móvel.
- [ ] Manter fallback de fonte e imagem.

## Fase G — responsividade

- [ ] Testar 320, 360, 390, 430, 768, 1024 e desktop.
- [ ] Testar retrato em todo o app.
- [ ] Testar paisagem em partida e chave.
- [ ] Confirmar ausência de rolagem horizontal acidental.
- [ ] Confirmar toque mínimo de 44 px.
- [ ] Confirmar que modais cabem com teclado virtual aberto.

## Fase H — validação técnica

- [ ] Executar todos os arquivos `scripts/test-*.mjs`.
- [ ] Executar `npm run build`.
- [ ] Corrigir falhas reais sem relaxar os testes de segurança.
- [ ] Validar as rotas por HTTP.
- [ ] Confirmar que as migrações 11, 12, 13 e 14 estão documentadas em ordem.
- [ ] Confirmar que a migração 14 é obrigatória no ambiente de produção.

## Fase I — homologação antes da subida

- [ ] Criança consegue criar clube em até três minutos.
- [ ] Criança identifica o melhor jogador.
- [ ] Criança treina um atleta.
- [ ] Criança joga e entende o resultado.
- [ ] Criança encontra ranking e próxima ação.
- [ ] Criança modifica o brasão novamente.
- [ ] Criança pula e reabre o tutorial.
- [ ] Responsável entende bloqueio, denúncia e ausência de chat livre.
- [ ] Nenhuma compra, recompensa ou bilheteria duplica ao clicar duas vezes.
- [ ] Definir rollback e backup antes de publicação.

## Condição para subir

Não publicar apenas porque o design parece pronto. A subida exige aprovação visual, testes completos, ambiente Supabase com migrações na ordem correta, variáveis de ambiente revisadas, conta nova testada, conta existente testada e plano de rollback registrado.

