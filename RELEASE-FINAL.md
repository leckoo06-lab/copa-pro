# Copa Pró — estado da entrega local

Data da build local: 31/08/2026

## O que está implementado

- Conta por nick e senha com código secreto de recuperação de uso único.
- Central, navegação unificada e tutorial guiado que pode ser pulado e reaberto.
- Clube, estúdio de brasão/uniforme, elenco, escalação e táticas sincronizados.
- Campeonato online compartilhado, preparação assíncrona, dois tempos, intervalo e resolução automática após 24 horas.
- Ranking e calendário baseados apenas em dados reais; falhas de conexão não inventam adversários.
- Evolução, treinos, missões, mercado, peneira, álbum e recompensas calculados no servidor.
- Estádio, instalações, prazos, receitas e proteção contra pagamento duplicado.
- Amigos por código, desafios sem chat livre, presença aproximada, bloqueio e denúncia.
- PWA instalável, cache offline versionado, foco/teclado, redução de movimento e estados de erro/retry.

## Estado atual

A aplicação e o schema remoto concluíram a **homologação funcional com duas contas**, mas não foram publicados. A pasta `dist` é recriada por `npm run build`; não use ZIPs antigos da pasta `release` como fonte da versão atual.

O backend conectado está aplicado até a camada 19. A segurança remota, a suíte local de 39 arquivos e a homologação completa com duas contas foram aprovadas. A incompatibilidade de tipo encontrada na primeira execução foi corrigida e o ranking compartilhado passou no novo cenário. A versão está tecnicamente finalizada para uma futura etapa de publicação.

## Validação automatizada

Execute:

```bash
npm run check
```

O comando roda a suíte completa, cria a build de produção e verifica as 12 páginas, assets, links, PWA e worker. A contagem final válida é a mostrada pelo próprio comando; este documento não fixa uma contagem que possa ficar desatualizada.

## Caminhos principais

- Aplicação: `index.html`
- Build local: `dist`
- Migrações: `supabase`
- Ordem do banco: `supabase\README-ORDEM.md`
- Homologação: `HOMOLOGACAO-LOCAL.md`