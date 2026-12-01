# GreenGoal

Desenvolvido pela **PredyX IAs**.

Site de estatísticas e probabilidades de futebol por assinatura, em português do Brasil, **exclusivo para maiores de 18 anos**.
O GreenGoal é fonte de informação estatística — não promete lucro, ganho ou resultado. Apostas envolvem risco.

## Stack

- TanStack Start v1 (React 19, TypeScript), TanStack Router e TanStack Query
- Tailwind CSS v4 + componentes no padrão shadcn/ui (Radix), Lucide e Sonner
- Lovable Cloud (Supabase): autenticação, Postgres com RLS
- Funções de servidor com `createServerFn`
- API-Football (API-Sports) e IA (Claude via `@anthropic-ai/sdk`, ou OpenAI) chamadas **somente no servidor**

## Estrutura

```
src/
  routes/                 páginas (/, /jogos, /jogo/$id, /planos, /auth, /reset-password,
                          /perfil, /bilhete, /admin, /escanteios, /sobre, /termos,
                          /privacidade, /jogo-responsavel) + 404 e tela de erro
  server/
    football.server.ts    helpers da API-Football (exclusivos do servidor)
    ai.server.ts          geração estruturada com Claude ou OpenAI (exclusivo do servidor)
    access.server.ts      validação de token, papel e assinatura
    auth-middleware.ts    middlewares requireAuth / requireAdmin / requireSubscriber
    *.functions.ts        createServerFn (partidas, análises, admin, bilhete, planos, escanteios)
  lib/
    grade.ts              dia do calendário no fuso America/Sao_Paulo
    fixture-groups.ts     agrupamento dos jogos por país e competição
    facts.ts              transforma os dados da API em fatos (nunca inventa valores)
    analysis.ts           esquema JSON da IA, poda de seções e filtro de promessas
    tickets.ts            leitura, busca e conferência de bilhetes
    corners.ts            radar de escanteios (médias gerais)
supabase/
  migrations/             esquema, RLS, funções (has_role, has_active_subscription,
                          consume_ai_call, demo_checkout) e campeonatos
  tests/                  testes de RLS e regras de negócio em Postgres
e2e/                      testes de ponta a ponta (Playwright) + mock local das APIs
public/                   logo, ícones 192/512, manifesto, og-image
```

## Variáveis e segredos

| Nome | Onde | Uso |
| --- | --- | --- |
| `VITE_SUPABASE_URL`, `VITE_SUPABASE_PUBLISHABLE_KEY` | público | cliente do navegador (preenchidas pelo Lovable Cloud) |
| `SUPABASE_URL`, `SUPABASE_SERVICE_ROLE_KEY` | **segredo do servidor** | operações privilegiadas após checagem de permissão |
| `API_FOOTBALL_KEY` | **segredo do servidor** | API-Football |
| `ANTHROPIC_API_KEY` | **segredo do servidor** | IA das análises com Claude (tem prioridade se existir) |
| `ANTHROPIC_MODEL` | opcional | padrão `claude-opus-5-5`; ex.: `claude-sonnet-5-5`, `claude-haiku-5-5` |
| `OPENAI_API_KEY` | **segredo do servidor** | alternativa: IA com OpenAI |
| `OPENAI_MODEL` | opcional | padrão `gpt-4.1-mini` |
| `VAPID_PUBLIC_KEY`, `VAPID_PRIVATE_KEY` | **segredo** (Netlify + GitHub) | notificações no aparelho; gere em Admin › Negócio › Chaves das notificações |
| `DISCORD_WEBHOOK_URL` | **segredo** (GitHub) | resumo diário no canal do Discord |
| `GMAIL_USER`, `GMAIL_APP_PASSWORD` | **segredo** (GitHub) | e-mails automáticos pelo Gmail (senha de app, não a senha da conta) |
| `SITE_URL` | variável (GitHub) | endereço do site nos links de e-mails e do Discord (padrão: greengoalanalises.netlify.app) |
| `AO_VIVO` | variável (GitHub) | `on` liga o workflow do placar ao vivo |
| `VITE_SITE_URL` | público (Netlify) | domínio oficial usado em canonical, Open Graph, sitemap e JSON-LD (padrão: https://greengoalanalises.netlify.app) |

Chaves privadas nunca vão para o navegador, para arquivos públicos ou para o repositório (`.env` está no `.gitignore`).
Arquivos `*.server.ts` são bloqueados no bundle do cliente pelo TanStack Start.

## Rodando

```bash
npm install
cp .env.example .env      # preencha as variáveis
npm run dev               # http://localhost:3000
npm test                  # testes unitários (grade, bilhete, redirecionamento)
npm run test:db           # migrações + RLS num Postgres 16 temporário
npm run typecheck
npm run build
```

Aplicar as migrações no Lovable Cloud / Supabase: `supabase db push` (ou cole os arquivos de `supabase/migrations` no editor SQL, em ordem).

## Regras implementadas

- **Aviso 18+** no primeiro acesso (autodeclarado, salvo no navegador). Quem responde “Não” permanece bloqueado.
- **Jogos do dia**: dia do calendário em Brasília (00h00–23h59), sem divisão Tarde/Noite. A página agrupa por país e por competição, com filtros de país e liga.
- **Páginas leem o banco**, nunca a API-Football. Sem partidas salvas, a lista fica vazia (sem jogos fictícios).
- **Análises**: só assinantes ativos ou administradores leem — RLS em `analyses` + checagem no servidor. Não assinantes recebem só o bloqueio; o conteúdo real não é enviado.
- **Limite global de IA**: 50 gerações/dia (dia de São Paulo), controlado atomicamente por `consume_ai_call`. O lote é sequencial e para no teto. Falha na coleta (antes da IA) devolve a cota.
- **Seções sem dados são removidas** após a resposta da IA; frases que prometem resultado são descartadas.
- **Assinatura válida** = `status = 'active'` e `current_period_end` no futuro.

## Ampliações em relação à especificação base

- **Cobertura de campeonatos**: além dos 12 IDs base, a tabela `leagues` traz as competições da lista de 50 com ID conhecido. A sincronização faz 2 chamadas por grade (todas as partidas da data, filtradas pelos campeonatos habilitados), então ampliar a cobertura não aumenta o custo da sincronização. IDs fora da base ficam “não verificados” até o admin usar **Verificar campeonatos**; o admin pode adicionar IDs (ex.: Copinha, outros estaduais).
- **Escanteios**: a coleta agora busca estatísticas por partida dos jogos recentes (escanteios, finalizações, cartões, impedimentos), com cache permanente para partidas encerradas. Com isso a seção **Escanteios** passa a ter dados reais (médias totais por partida). A fonte não informa o minuto de cada escanteio — nada sobre “primeiros 10 minutos” é estimado.
- **Radar de escanteios** (`/escanteios`, assinantes): todas as equipes da grade com amostra, sem limite de 3, com exportação de relatório vertical em PNG (verde e branco).
- **Dados extras da análise**: classificação, desfalques informados, odds com probabilidade implícita sem margem, destaques por mercado com risco (baixo / médio / médio-alto), motivos a favor e contra, alertas.

## Estatísticas dinâmicas, busca e favoritos

- **Painel “Estatísticas”** na página da partida (`src/components/stats/match-stats-panel.tsx`): recorte dos últimos 5, 10 ou todos os jogos coletados, abas Resumo / Gols / Finalizações / Escanteios / Cartões, comparativo mandante x visitante, gráfico de barras por jogo com tooltip, radar comparativo (escalas fixas em `RADAR_SCALES`), leitura automática da partida (sem IA) e lista dos últimos jogos. Cálculos puros e testados em `src/lib/match-stats.ts`.
- **Acesso**: a forma recente (V/E/D) é pública; os números detalhados só vão para assinantes ativos e administradores (checagem no servidor em `getMatchStats`).
- **Início**: “Destaque do dia” com forma, números por jogo e radar de uma partida prioritária de hoje.
- **Cartões de jogos** mostram a forma recente (colunas `fixtures.form_home/form_away`, gravadas na coleta).
- **Busca** (`/busca`) por time ou campeonato nos jogos carregados de 7 dias para trás e para a frente.
- **Favoritos** (`/favoritos`): estrela ao lado do escudo na página da partida; tabela `favorite_teams` com RLS (cada pessoa só vê e altera os seus).
- **Barra inferior** no celular (Início, Jogos, Favoritos, Bilhetes, Conta).
- **Automação**: coleta as estatísticas de até `auto_max_stats` partidas por execução (sem IA; funciona mesmo sem a chave do Claude). Para “últimos 10” ter finalizações/escanteios em todos os jogos, suba “Jogos com estatística detalhada” para 10 em Admin › Coleta (mais consultas à API-Football).
- Banco: incluído em `supabase/atualizacao-novidades.sql`. Sem ela o site continua funcionando, mas sem forma nos cartões, favoritos e Meus bilhetes.

## App: Painel, Partidas, Meus bilhetes e tema

- **Layout de app**: no computador, cabeçalho em duas linhas (`src/components/layout/top-bar.tsx`): marca, busca, “Seja Pro”, tema e conta em cima; abas de navegação embaixo. No celular, cabeçalho + barra inferior com “Meus bilhetes” em destaque no centro. A página inicial continua sendo a vitrine.
- **Tema claro/escuro** (`src/lib/theme.ts`): escuro por padrão, botão sol/lua para trocar; a escolha fica salva no navegador e um script no `<head>` aplica o tema antes da primeira pintura. Tokens em `.dark` (`src/styles.css`); títulos usam `text-brand-dark` (vira verde-menta no escuro) e fundos fixos usam `bg-brand-deep`.
- **Painel** (`/painel`, `getDashboard`): duas colunas — grandes jogos de hoje (o principal em destaque, com odds 1X2 quando houver) e destaques do dia em cartões com anel de %; à direita, Meus bilhetes/desempenho, convite ao Pro e resultados de ontem/hoje. **Para quem não assina, o servidor remove o nome do mercado** e mostra só as linhas que se cumpriram (até 3 ângulos).
- **Partidas** (`/jogos`): filtros Todas / Ao vivo / Próximas / Encerradas; em telas grandes, três colunas — competições à esquerda, lista compacta (forma em tracinhos e placar) no meio e painel da partida à direita (gols, estatísticas finais, montar bilhete).
- **Partidas encerradas**: tabela `fixture_results` (leitura pública) com estatísticas finais e eventos (gols, cartões), coletados pela automação (`collectFixtureResult`, 2 consultas por jogo, cache permanente) ou pelo botão do admin.
- **Meus bilhetes** (`/meus-bilhetes`, grátis com login): “+ Bilhete” nos mercados da partida e nos cartões de mercados por ângulo, montador flutuante (`src/components/slips/slip-dock.tsx`, rascunho no navegador), salvar com nome, unidades e odds; abas Abertos/Ganhos/Perdidos/Anulados, “Sua rodada” e desempenho (acerto, unidades, ROI). Liquidação pelo placar do tempo regulamentar (`src/lib/slips.ts`); jogo adiado/cancelado anula a seleção. Tabela `user_slips`: cada pessoa lê/apaga só os seus; criação e liquidação só pelo servidor. Bilhetes prontos podem ser salvos em Meus bilhetes.
- A antiga “Conferir bilhete” (`/bilhete`) redireciona para Meus bilhetes.
- Banco: quem já instalou roda `supabase/atualizacao-novidades.sql` (estatísticas, favoritos, preços novos, resultados e Meus bilhetes).

## Visual e mercados por ângulo (inspirado em apps esportivos premium)

- **Entrada do site** escura (`src/routes/index.tsx`): título grande, imagem dos celulares (`public/celulares-app*.webp`, marcada como ilustrativa), vitrine dos mercados com dados reais do destaque do dia, grade de hoje, “O que você recebe”, planos, perguntas frequentes (`src/lib/faq.ts`) e chamada final.
- **Mercados por ângulo** (`marketAngles` em `src/lib/match-stats.ts`): cada mercado (mais de 1,5/2,5 gols, menos de 3,5, ambos marcam, time marca, não sofre gol, 9+ escanteios, 4+ cartões) contado nos últimos 10 e 5 jogos, no mesmo mando, na mesma competição e no confronto direto; ordenado pela consistência (menor taxa entre os ângulos com 3+ jogos). O rótulo sempre diz quantos jogos entraram na conta. Aba “Mercados” na partida (assinantes).
- **Planos** (`src/components/billing/pricing-plans.tsx`): Grátis x GreenGoal Pro, com seletor semanal / mensal / anual e economia calculada em relação ao mensal.
- Cabeçalho, rodapé e barra do celular escuros (tokens `--ink*` em `src/styles.css`).

## Pagamentos (Asaas)

- Com `ASAAS_API_KEY` configurada, a contratação é real: o site cria o cliente (CPF/CNPJ) e a assinatura no Asaas (ciclo semanal, mensal ou anual) e leva a pessoa à fatura do Asaas (Pix ou cartão). Sem a chave, continua o checkout demonstrativo.
- O acesso é liberado **somente** pelo webhook `POST /api/asaas/webhook`, validado pelo cabeçalho `asaas-access-token` (= `ASAAS_WEBHOOK_TOKEN`). A função `asaas_confirm_payment` é idempotente: o mesmo pagamento nunca estende o acesso duas vezes; renovações somam ao vencimento.
- Cancelar remove a assinatura no Asaas (sem novas cobranças) e mantém o acesso até o vencimento; "Retomar renovação" cria nova assinatura com primeira cobrança no vencimento. Estorno/contestação encerra o acesso.
- Testes: `e2e/asaas.mjs` (6 cenários) contra o Asaas simulado.

## Automação e bilhetes prontos

- **Bilhetes prontos** (`/bilhetes-prontos`, assinantes): a IA monta bilhetes do dia em quatro faixas de odd total (baixa ≤ 2,00 · média ≤ 5,00 · alta ≤ 15,00 · altíssima > 15,00; o site reclassifica pela odd real quando todas as seleções têm odd) a partir das análises concluídas, com odd por seleção (quando a fonte informa), odd total e chance combinada estimada. Tabela `daily_tickets` com RLS igual à das análises. Cada geração consome 1 chamada do teto diário de IA.
- **Automação diária**: `.github/workflows/automacao.yml` roda `scripts/automacao.ts` no GitHub Actions às 08h05, 14h05 e 23h40 (Brasília) e sob demanda (Run workflow). Também atualiza os jogos de ontem, coleta os resultados das partidas encerradas (`auto_max_results`) e confere os bilhetes dos usuários. Busca os jogos, gera até `auto_max_analyses` análises das partidas que ainda não começaram (prioridade por campeonato e horário) e depois os bilhetes. Liga/desliga e limite no painel Admin › Coleta. Segredos do repositório: `SUPABASE_URL`, `SUPABASE_SERVICE_ROLE_KEY`, `API_FOOTBALL_KEY`, `ANTHROPIC_API_KEY` (opcional: variável `ANTHROPIC_MODEL`).
- Roda fora do Netlify porque as funções de lá têm limite de 30 s, e uma análise pode passar disso.

## Novidades (time, campeonato, comparador, histórico, avisos)

- **Página do time** (`/time/$id`): forma, próximos jogos, médias 5/10 (finalizações, escanteios, cartões e posse só no Pro), últimos jogos e botão Comparar.
- **Página do campeonato** (`/campeonato/$id`): classificação (`league_standings`, coletada pela automação nos dias com jogos, limite `auto_max_standings`), próximos jogos, resultados e médias calculadas das partidas guardadas.
- **Comparar times** (`/comparar?a=&b=`): busca de times; Pro vê o painel completo, visitante vê forma e gols.
- **Histórico de acertos** (`/historico`, público): bilhetes prontos dos dias passados conferidos pelo placar (`src/lib/ticket-history.ts`), taxa por faixa e por mês, com acertos e erros.
- **Jogo quente**: `fixtures.hot_markets` = nº de mercados com ≥ 80% nos últimos 5 jogos em todos os ângulos; selo a partir de 3.
- **Escudos guardados**: a automação copia escudos e logos para o bucket público `logos` do Supabase; o site tenta a cópia e cai no original.
- **Bilhete em imagem**: botão “Imagem” em Meus bilhetes e nos bilhetes prontos (PNG 1080 de largura, compartilhar no celular ou baixar).
- **App instalável**: `public/sw.js` (só notificações, sem cache offline) + manifesto; instruções em Minha conta › Notificações.
- **Avisos** (`src/server/notify.server.ts`, no fim da automação; cada um só roda com a chave dele e pode ser desligado em Admin › Coleta):
  notificações no aparelho (bilhetes prontos, times favoritos, bilhetes conferidos), e-mails (boas-vindas, plano perto de vencer, resumo semanal às segundas; respeitam `profiles.email_opt_out`) e Discord (grandes jogos de manhã; resultado dos bilhetes prontos depois). Envio único via `notification_log` / `sync_runs`.
- **Placar ao vivo** (opcional): `.github/workflows/ao-vivo.yml` + `scripts/ao-vivo.mjs`, a cada 20 min das 09h à 00h, só com a variável `AO_VIVO=on` **e** `live_enabled` no Admin. Exige plano pago da API-Football. Em repositório privado, conta minutos do GitHub Actions (~45 execuções/dia).
- **Admin › Negócio**: cadastros, assinantes por plano, receita/MRR, cancelamentos, uso de Meus bilhetes, cota das APIs, estado das automações e gerador das chaves VAPID.

## Segurança, SEO e celular (auditoria de 01/12/2026)

- `src/start.ts`: cabeçalhos de segurança em todas as respostas (CSP, X-Frame-Options, nosniff, Referrer-Policy, Permissions-Policy, COOP, HSTS) e filtro de erros das funções de servidor (`src/lib/safe-error.ts`): o usuário vê mensagem simples; detalhe técnico vai para o log. Estáticos recebem os cabeçalhos pelo `netlify.toml`.
- Limite de tentativas (`hit_rate_limit` no banco, `src/server/rate-limit.server.ts`): checkout, assinatura, bilhetes, favoritos, notificações e buscas. Login e cadastro têm o limite próprio do Supabase Auth.
- Senhas: só no Supabase Auth (bcrypt); nenhuma tabela do site guarda senha.
- `/sitemap.xml` e `/robots.txt` gerados pelo servidor; JSON-LD `Organization` + `WebSite` (busca) em todas as páginas e `Product` com os planos em `/planos`.
- Celular: áreas de toque de 44px e texto de corpo de 16px em telas de toque/pequenas (`src/styles.css`), sem mudar o computador.
- Testes: `e2e/mobile-375.mjs` (rolagem, texto, toque em 375px) e `e2e/seo-check.mjs` (title, description, H1, hierarquia, alt, canonical, OG, JSON-LD).

## Pendências (não declarar como prontas)

- **Pagamento real**: integrado com o Asaas, mas só ativo depois de configurar `ASAAS_API_KEY` e `ASAAS_WEBHOOK_TOKEN` e o webhook no painel do Asaas. Validar com uma cobrança real (ou no sandbox) antes de abrir ao público.
- **Offline**: há manifesto, ícones e um service worker só para notificações; não há funcionamento offline.
- **Avisos e placar ao vivo**: prontos no código e testados contra mocks; só funcionam depois de guardar as chaves (VAPID, Discord, Gmail) e, no ao vivo, com plano pago da API-Football.
- **Integrações externas**: o código foi exercitado contra um mock local (`e2e/mock-apis.mjs`); ainda falta validar com jogos reais usando `API_FOOTBALL_KEY` e `OPENAI_API_KEY` reais.
- **E-mail**: confirmar configurações de autenticação e entrega de e-mail no Lovable Cloud (confirmação de cadastro e recuperação de senha).
- **Árbitro**: a fonte traz apenas o nome, não o histórico.
- **Redes sociais e e-mail de contato** do rodapé (`src/lib/site.ts`) precisam ser confirmados com o responsável.
- **Administrador**: `contato.greengoal@gmail.com` recebe o papel `admin` automaticamente ao se cadastrar (gatilho `handle_new_user`); se a conta já existir, a migração concede o papel.
