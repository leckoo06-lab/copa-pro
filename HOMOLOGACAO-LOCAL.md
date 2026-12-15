# Copa Pró — homologação local

Esta versão está em fechamento local. Não publique antes de concluir a homologação do Supabase descrita em `supabase/README-ORDEM.md`.

O backend conectado foi identificado até a camada 06. O pacote local supabase/APLICAR-07-A-17.sql foi preparado, mas ainda precisa ser revisado e executado manualmente no SQL Editor antes do teste online completo.

## Comandos

```bash
npm install
npm run check
npm run dev
```

`npm run check` executa todos os testes, compila as 12 páginas, injeta o precache do PWA e verifica links, assets, ícones, manifesto, service worker e worker do servidor.

## Fluxos manuais prioritários

1. Cadastro, cópia do código, logout, login e recuperação de senha.
2. Criação e edição de clube; retorno do Estúdio sem perder identidade.
3. Elenco, melhor time, substituição, Táticas e sincronização com a escalação oficial.
4. Campeonato com duas contas: preparação, primeiro tempo, intervalo, decisão, fim, tabela e recompensa única.
5. Evolução: treino, missão, mercado, peneira e álbum.
6. Estádio: iniciar, cancelar no prazo, coletar e conferir carteira.
7. Social: convite, aceite, desafio assíncrono, mensagem pronta, denúncia e bloqueio.
8. Tutorial: avançar, voltar, pular e reabrir em Clube.
9. Teclado: foco visível, Tab preso dentro dos diálogos, Escape e retorno do foco.
10. PWA: instalar, abrir uma vez online, fechar a conexão e reabrir as telas já armazenadas.

## Condição para publicar depois

- `npm run check` verde.
- Migrações 1–17 aplicadas em homologação.
- Cenário de duas contas aprovado.
- Política de privacidade infantil, canal de moderação e responsáveis operacionais definidos.
- Domínio, monitoramento de erros e backup configurados.

Nenhuma publicação é feita pelos comandos acima.
