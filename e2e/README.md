# Testes de ponta a ponta

Rodam contra um Supabase local e um mock das APIs externas (dados fictícios, só para teste).

```bash
npx supabase start -x studio,imgproxy,storage-api,edge-runtime,logflare,vector,realtime,supavisor,postgres-meta
npm run mock:apis   # porta 4010
# .env.local com as chaves do `npx supabase status -o env` e:
#   API_FOOTBALL_BASE_URL=http://localhost:4010/football
#   OPENAI_BASE_URL=http://localhost:4010/openai/v1
#   API_FOOTBALL_KEY=teste-local  OPENAI_API_KEY=teste-local
npm run dev
# em outro terminal, com as mesmas variáveis exportadas:
npm run test:e2e
```

Cobrem: aviso 18+, 404, papel admin automático, busca dos jogos do dia (dia do calendário e filtro de ligas),
geração de análise (poda de seções e de promessas), bloqueio para visitante e não assinante
(inclusive leitura direta via RLS), assinatura demo, bilhete, cancelamento, vencimento,
teto diário de IA no lote, radar de escanteios e layout no celular.

`e2e/estatisticas.mjs` (rodar depois do `run.mjs`) cobre: painel de estatísticas (bloqueio para visitante, recorte 5/10,
abas, tooltip, radar, leitura), forma nos cartões, destaque do início, busca, favoritos, barra inferior no celular e
automação coletando estatísticas sem a chave da IA.

`e2e/painel-bilhetes.mjs` (rodar depois dos dois anteriores) cobre: Painel com mercado oculto para visitante e revelado para
assinante, tema claro/escuro salvo, partidas encerradas (filtro, gols e estatísticas finais), montar/salvar bilhete e
conferência automática quando o jogo acaba, bloqueio de inserção direta e barra inferior no celular.

`e2e/novidades.mjs` (rodar depois dos anteriores) cobre: página do time e do campeonato (classificação), comparador,
histórico público conferido pelo placar, selo de jogo quente, bilhete em imagem (PNG), aba Notificações gravando as
preferências, Admin › Negócio com o gerador de chaves VAPID, script do placar ao vivo (desligado/ligado) e
`e2e/notify-check.ts` (chaves VAPID aceitas pelo web-push, layout dos e-mails e Discord sem repetir, contra o mock).

`e2e/mobile-375.mjs` audita 24 páginas em 375px (rolagem horizontal, texto de corpo < 16px, áreas de toque < 44px;
`--detalhes` lista cada item). `e2e/seo-check.mjs` confere o HTML entregue pelo servidor: title até 60, description até
155, um H1, hierarquia de títulos, alt, canonical, Open Graph, JSON-LD e noindex nas páginas privadas.
