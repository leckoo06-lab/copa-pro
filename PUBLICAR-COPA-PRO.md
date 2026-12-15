# Copa Pró — publicação futura (não executar agora)

O projeto não deve ser publicado nesta etapa. Este arquivo registra o procedimento para quando a homologação for aprovada.

## Pré-condições

1. `npm run check` concluído sem falhas.
2. Migrações de `schema.sql` até `17-recuperacao-conta.sql` aplicadas na ordem de `supabase/README-ORDEM.md`.
3. Cadastro, recuperação, campeonato com duas contas, evolução, estádio e social aprovados em homologação.
4. Política de privacidade infantil, moderação, backups e monitoramento definidos.

## Artefato correto

Gere a versão atual somente com:

```bash
npm run build
```

O diretório de saída é `dist`. O próprio build falha se páginas, referências, ícones, manifesto, precache ou worker estiverem incompletos.

## Configuração de uma hospedagem futura

- Comando de build: `npm run build`
- Diretório de publicação: `dist`
- Página inicial: `index.html`
- Nunca exponha a chave `service_role` do Supabase.

Os arquivos ZIP antigos são históricos e não substituem uma nova build. Nenhum deploy foi executado nesta fase.