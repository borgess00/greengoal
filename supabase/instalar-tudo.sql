-- ============================================================
-- GreenGoal — INSTALAÇÃO COMPLETA DO BANCO (cole tudo no SQL Editor do Supabase e clique em Run)
-- Gerado a partir de supabase/migrations (mesmo conteúdo, na ordem).
-- ============================================================

-- >>> 20261026120000_core_schema.sql
-- =====================================================================
-- GreenGoal — esquema principal
-- Tabelas, funções de acesso, gatilhos e políticas RLS.
-- Todas as tabelas públicas têm RLS ativado. Tabelas operacionais
-- (fixture_data, api_cache, sync_runs) não têm políticas para anon /
-- authenticated: só o servidor (service_role) acessa.
-- =====================================================================

create extension if not exists pgcrypto;

-- ---------------------------------------------------------------------
-- Tipos
-- ---------------------------------------------------------------------
do $$ begin
  create type public.app_role as enum ('admin', 'user');
exception when duplicate_object then null; end $$;

-- ---------------------------------------------------------------------
-- Utilidades
-- ---------------------------------------------------------------------
create or replace function public.sp_today()
returns date
language sql
stable
set search_path = public
as $$
  select (now() at time zone 'America/Sao_Paulo')::date;
$$;

create or replace function public.touch_updated_at()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

-- ---------------------------------------------------------------------
-- Perfis
-- ---------------------------------------------------------------------
create table if not exists public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  full_name text check (full_name is null or char_length(full_name) <= 120),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create trigger profiles_touch before update on public.profiles
  for each row execute function public.touch_updated_at();

-- ---------------------------------------------------------------------
-- Papéis (separados do perfil para evitar escalonamento de privilégio)
-- ---------------------------------------------------------------------
create table if not exists public.user_roles (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  role public.app_role not null,
  created_at timestamptz not null default now(),
  unique (user_id, role)
);

create or replace function public.has_role(_user_id uuid, _role public.app_role)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from public.user_roles
    where user_id = _user_id and role = _role
  );
$$;

-- ---------------------------------------------------------------------
-- Planos
-- ---------------------------------------------------------------------
create table if not exists public.plans (
  id text primary key,
  name text not null,
  price_cents integer not null check (price_cents > 0),
  duration_days integer not null check (duration_days > 0),
  sort_order integer not null default 0,
  badge text,
  monthly_equivalent_cents integer,
  active boolean not null default true,
  created_at timestamptz not null default now()
);

insert into public.plans (id, name, price_cents, duration_days, sort_order, badge, monthly_equivalent_cents)
values
  ('weekly',  'Semanal', 1990,  7,   1, null, null),
  ('monthly', 'Mensal',  4990,  30,  2, null, null),
  ('annual',  'Anual',   39990, 365, 3, 'Melhor custo', 3333)
on conflict (id) do update set
  name = excluded.name,
  price_cents = excluded.price_cents,
  duration_days = excluded.duration_days,
  sort_order = excluded.sort_order,
  badge = excluded.badge,
  monthly_equivalent_cents = excluded.monthly_equivalent_cents;

-- ---------------------------------------------------------------------
-- Assinaturas e pagamentos
-- ---------------------------------------------------------------------
create table if not exists public.subscriptions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  plan_id text not null references public.plans (id),
  status text not null check (status in ('active', 'canceled', 'expired', 'pending')),
  current_period_start timestamptz not null default now(),
  current_period_end timestamptz not null,
  cancel_at_period_end boolean not null default false,
  canceled_at timestamptz,
  provider text not null default 'demo',
  provider_ref text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (current_period_end > current_period_start)
);

create index if not exists subscriptions_user_idx on public.subscriptions (user_id, status, current_period_end desc);

create trigger subscriptions_touch before update on public.subscriptions
  for each row execute function public.touch_updated_at();

create table if not exists public.payments (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  subscription_id uuid references public.subscriptions (id) on delete set null,
  plan_id text references public.plans (id),
  amount_cents integer not null check (amount_cents >= 0),
  currency text not null default 'BRL',
  method text not null check (method in ('card', 'pix')),
  status text not null check (status in ('demo', 'pending', 'paid', 'failed', 'refunded')),
  provider text not null default 'demo',
  provider_ref text,
  created_at timestamptz not null default now()
);

create index if not exists payments_user_idx on public.payments (user_id, created_at desc);

-- Assinatura válida = status active E vencimento no futuro.
create or replace function public.has_active_subscription(_user_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from public.subscriptions
    where user_id = _user_id
      and status = 'active'
      and current_period_end > now()
  );
$$;

-- Checkout DEMONSTRATIVO: não cobra nada. Cancela assinaturas ativas
-- anteriores, cria uma nova pelo prazo do plano e registra pagamento "demo".
-- Executável apenas pelo servidor (service_role).
create or replace function public.demo_checkout(_user_id uuid, _plan_id text, _method text)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  _plan public.plans%rowtype;
  _sub_id uuid;
begin
  if _method not in ('card', 'pix') then
    raise exception 'Método de pagamento inválido';
  end if;

  select * into _plan from public.plans where id = _plan_id and active;
  if not found then
    raise exception 'Plano inválido';
  end if;

  update public.subscriptions
     set status = 'canceled', canceled_at = now(), cancel_at_period_end = false
   where user_id = _user_id and status = 'active';

  insert into public.subscriptions (user_id, plan_id, status, current_period_start, current_period_end, provider)
  values (_user_id, _plan.id, 'active', now(), now() + make_interval(days => _plan.duration_days), 'demo')
  returning id into _sub_id;

  insert into public.payments (user_id, subscription_id, plan_id, amount_cents, method, status, provider)
  values (_user_id, _sub_id, _plan.id, _plan.price_cents, _method, 'demo', 'demo');

  return _sub_id;
end;
$$;

-- ---------------------------------------------------------------------
-- Campeonatos monitorados
-- ---------------------------------------------------------------------
create table if not exists public.leagues (
  id integer primary key,                 -- ID da API-Football
  name text not null,
  country text,
  category text not null default 'club' check (category in ('club', 'cup', 'continental', 'national', 'women', 'youth', 'state')),
  priority integer not null default 100,  -- ordem de exibição (menor = primeiro)
  enabled boolean not null default true,
  core boolean not null default false,    -- faz parte da lista base da especificação
  verified boolean not null default false,-- nome/ID conferidos na API
  logo text,
  api_name text,                          -- nome oficial na API (preenchido na verificação)
  api_country text,
  updated_at timestamptz not null default now()
);

create trigger leagues_touch before update on public.leagues
  for each row execute function public.touch_updated_at();

-- ---------------------------------------------------------------------
-- Partidas
-- ---------------------------------------------------------------------
create table if not exists public.fixtures (
  id bigint primary key,                  -- ID da partida na API-Football
  grade_date date not null,               -- dia da grade (madrugada < 08h pertence ao dia anterior)
  kickoff_at timestamptz not null,
  local_time text not null,               -- HH:MM em America/Sao_Paulo
  period text not null check (period in ('tarde', 'noite')),
  league_id integer not null,
  league_name text not null,
  league_country text,
  league_logo text,
  league_round text,
  season integer not null,
  home_team_id integer not null,
  home_team_name text not null,
  home_team_logo text,
  away_team_id integer not null,
  away_team_name text not null,
  away_team_logo text,
  venue text,
  status_short text not null default 'NS',
  status_long text,
  elapsed integer,
  goals_home integer,
  goals_away integer,
  ft_home integer,                        -- placar do tempo regulamentar
  ft_away integer,
  ht_home integer,
  ht_away integer,
  referee text,
  has_analysis boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists fixtures_grade_idx on public.fixtures (grade_date, kickoff_at);
create index if not exists fixtures_kickoff_idx on public.fixtures (kickoff_at);
create index if not exists fixtures_league_idx on public.fixtures (league_id, grade_date);

-- Dados brutos de apoio das análises (somente servidor).
create table if not exists public.fixture_data (
  fixture_id bigint primary key references public.fixtures (id) on delete cascade,
  payload jsonb not null default '{}'::jsonb,
  sources jsonb not null default '{}'::jsonb,
  api_calls integer not null default 0,
  collected_at timestamptz not null default now()
);

-- Cache de respostas da API-Football (somente servidor).
create table if not exists public.api_cache (
  key text primary key,
  payload jsonb not null,
  fetched_at timestamptz not null default now(),
  expires_at timestamptz
);

-- ---------------------------------------------------------------------
-- Análises
-- ---------------------------------------------------------------------
create table if not exists public.analyses (
  fixture_id bigint primary key references public.fixtures (id) on delete cascade,
  status text not null default 'pending' check (status in ('pending', 'generating', 'done', 'error')),
  content jsonb,
  model text,
  error text,
  generated_by uuid references auth.users (id) on delete set null,
  generated_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists analyses_status_idx on public.analyses (status);

create trigger analyses_touch before update on public.analyses
  for each row execute function public.touch_updated_at();

-- Mantém fixtures.has_analysis em sincronia (sinal público, sem conteúdo).
create or replace function public.sync_has_analysis()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if tg_op = 'DELETE' then
    update public.fixtures set has_analysis = false where id = old.fixture_id;
    return old;
  end if;
  update public.fixtures set has_analysis = (new.status = 'done') where id = new.fixture_id;
  return new;
end;
$$;

create trigger analyses_has_analysis
  after insert or update of status or delete on public.analyses
  for each row execute function public.sync_has_analysis();

-- ---------------------------------------------------------------------
-- Configurações e uso diário GLOBAL de IA
-- ---------------------------------------------------------------------
create table if not exists public.app_settings (
  key text primary key,
  value jsonb not null,
  updated_at timestamptz not null default now()
);

insert into public.app_settings (key, value) values
  ('ai_daily_limit', '50'::jsonb),
  ('collect_last_matches', '10'::jsonb),
  ('collect_match_stats', '5'::jsonb),
  ('collect_player_pages', '2'::jsonb)
on conflict (key) do nothing;

create table if not exists public.ai_usage (
  day date primary key,
  calls integer not null default 0 check (calls >= 0),
  updated_at timestamptz not null default now()
);

-- Consome UMA chamada de IA do teto diário global (dia de São Paulo).
-- Atômico: o UPDATE condicional impede ultrapassar o limite mesmo com
-- chamadas simultâneas.
create or replace function public.consume_ai_call()
returns table (allowed boolean, used integer, daily_limit integer)
language plpgsql
security definer
set search_path = public
as $$
declare
  _day date := public.sp_today();
  _limit integer;
  _used integer;
begin
  select coalesce((value #>> '{}')::integer, 50) into _limit
    from public.app_settings where key = 'ai_daily_limit';
  _limit := coalesce(_limit, 50);

  insert into public.ai_usage (day, calls) values (_day, 0)
  on conflict (day) do nothing;

  update public.ai_usage
     set calls = calls + 1, updated_at = now()
   where day = _day and calls < _limit
  returning calls into _used;

  if _used is null then
    select calls into _used from public.ai_usage where day = _day;
    return query select false, _used, _limit;
  else
    return query select true, _used, _limit;
  end if;
end;
$$;

-- Devolve uma chamada quando a geração falha antes de chegar à IA.
create or replace function public.refund_ai_call()
returns void
language sql
security definer
set search_path = public
as $$
  update public.ai_usage set calls = greatest(calls - 1, 0), updated_at = now()
   where day = public.sp_today();
$$;

-- ---------------------------------------------------------------------
-- Bilhetes
-- ---------------------------------------------------------------------
create table if not exists public.tickets (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  input text not null check (char_length(input) between 3 and 3000),
  results jsonb not null default '[]'::jsonb,
  summary jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

create index if not exists tickets_user_idx on public.tickets (user_id, created_at desc);

-- ---------------------------------------------------------------------
-- Registro das operações administrativas
-- ---------------------------------------------------------------------
create table if not exists public.sync_runs (
  id uuid primary key default gen_random_uuid(),
  kind text not null check (kind in ('sync', 'generate', 'collect', 'leagues')),
  grade_date date,
  fixture_id bigint,
  status text not null check (status in ('ok', 'error')),
  details jsonb not null default '{}'::jsonb,
  started_by uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now()
);

create index if not exists sync_runs_created_idx on public.sync_runs (created_at desc);

-- ---------------------------------------------------------------------
-- Novo usuário: perfil + papel. O e-mail do responsável recebe admin.
-- ---------------------------------------------------------------------
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into public.profiles (id, full_name)
  values (new.id, nullif(left(trim(coalesce(new.raw_user_meta_data ->> 'full_name', '')), 120), ''))
  on conflict (id) do nothing;

  insert into public.user_roles (user_id, role) values (new.id, 'user')
  on conflict do nothing;

  if lower(new.email) = 'contato.greengoal@gmail.com' then
    insert into public.user_roles (user_id, role) values (new.id, 'admin')
    on conflict do nothing;
  end if;

  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- Se a conta do responsável já existir, garante o papel de admin.
insert into public.user_roles (user_id, role)
select id, 'admin'::public.app_role from auth.users where lower(email) = 'contato.greengoal@gmail.com'
on conflict do nothing;

-- =====================================================================
-- RLS
-- =====================================================================
alter table public.profiles       enable row level security;
alter table public.user_roles     enable row level security;
alter table public.plans          enable row level security;
alter table public.subscriptions  enable row level security;
alter table public.payments       enable row level security;
alter table public.leagues        enable row level security;
alter table public.fixtures       enable row level security;
alter table public.fixture_data   enable row level security;
alter table public.api_cache      enable row level security;
alter table public.analyses       enable row level security;
alter table public.app_settings   enable row level security;
alter table public.ai_usage       enable row level security;
alter table public.tickets        enable row level security;
alter table public.sync_runs      enable row level security;

-- Perfis: somente o próprio usuário.
create policy "profiles_select_own" on public.profiles
  for select to authenticated using (id = auth.uid());
create policy "profiles_update_own" on public.profiles
  for update to authenticated using (id = auth.uid()) with check (id = auth.uid());

-- Papéis: leitura do próprio papel; escrita apenas pelo servidor/SQL.
create policy "user_roles_select_own" on public.user_roles
  for select to authenticated using (user_id = auth.uid());

-- Planos: leitura pública dos ativos.
create policy "plans_public_read" on public.plans
  for select to anon, authenticated using (active);

-- Assinaturas e pagamentos: leitura própria; escrita apenas pelo servidor.
create policy "subscriptions_select_own" on public.subscriptions
  for select to authenticated using (user_id = auth.uid());
create policy "payments_select_own" on public.payments
  for select to authenticated using (user_id = auth.uid());

-- Campeonatos e partidas: leitura pública.
create policy "leagues_public_read" on public.leagues
  for select to anon, authenticated using (true);
create policy "fixtures_public_read" on public.fixtures
  for select to anon, authenticated using (true);

-- Análises: somente assinantes ativos ou administradores.
create policy "analyses_subscribers_read" on public.analyses
  for select to authenticated
  using (public.has_active_subscription(auth.uid()) or public.has_role(auth.uid(), 'admin'));

-- Consumo diário e configurações: visíveis ao administrador.
create policy "ai_usage_admin_read" on public.ai_usage
  for select to authenticated using (public.has_role(auth.uid(), 'admin'));
create policy "app_settings_admin_read" on public.app_settings
  for select to authenticated using (public.has_role(auth.uid(), 'admin'));
create policy "sync_runs_admin_read" on public.sync_runs
  for select to authenticated using (public.has_role(auth.uid(), 'admin'));

-- Bilhetes: o usuário lê e exclui apenas os seus. Inserção pelo servidor
-- (que confere a assinatura antes).
create policy "tickets_select_own" on public.tickets
  for select to authenticated using (user_id = auth.uid());
create policy "tickets_delete_own" on public.tickets
  for delete to authenticated using (user_id = auth.uid());

-- fixture_data e api_cache: sem políticas => nenhum acesso via anon/authenticated.

-- =====================================================================
-- Permissões (defesa em profundidade além do RLS)
-- =====================================================================
revoke all on public.fixture_data, public.api_cache from anon, authenticated;
revoke insert, update, delete on public.fixtures, public.leagues, public.plans,
  public.analyses, public.ai_usage, public.app_settings, public.sync_runs,
  public.subscriptions, public.payments, public.user_roles from anon, authenticated;
revoke insert, update on public.tickets from anon, authenticated;
revoke all on public.profiles, public.subscriptions, public.payments,
  public.tickets, public.user_roles, public.analyses, public.ai_usage,
  public.app_settings, public.sync_runs from anon;

revoke execute on function public.consume_ai_call() from public, anon, authenticated;
revoke execute on function public.refund_ai_call() from public, anon, authenticated;
revoke execute on function public.demo_checkout(uuid, text, text) from public, anon, authenticated;
grant execute on function public.consume_ai_call() to service_role;
grant execute on function public.refund_ai_call() to service_role;
grant execute on function public.demo_checkout(uuid, text, text) to service_role;
grant execute on function public.has_role(uuid, public.app_role) to anon, authenticated, service_role;
grant execute on function public.has_active_subscription(uuid) to anon, authenticated, service_role;

-- >>> 20261026120100_seed_leagues.sql
-- Campeonatos monitorados (IDs da API-Football).
-- core = lista base da especificação. Os demais ampliam a cobertura seguindo
-- a lista de 50 competições. IDs fora da base ficam com verified = false até
-- o administrador usar "Verificar campeonatos" no painel, que confere nome,
-- país e logo diretamente na API e desativa IDs inexistentes.
-- Competições sem ID confiável (Copinha, outros estaduais) podem ser
-- adicionadas pelo painel informando o ID da API-Football.

insert into public.leagues (id, name, country, category, priority, enabled, core, verified) values
  (71,  'Brasileirão Série A',          'Brasil',      'club',        1,  true, true,  true),
  (73,  'Copa do Brasil',               'Brasil',      'cup',         2,  true, true,  true),
  (72,  'Brasileirão Série B',          'Brasil',      'club',        3,  true, true,  true),
  (13,  'Copa Libertadores',            'América do Sul','continental',4, true, true,  true),
  (11,  'Copa Sul-Americana',           'América do Sul','continental',5, true, true,  true),
  (128, 'Liga Profesional Argentina',   'Argentina',   'club',        6,  true, false, false),
  (253, 'Major League Soccer',          'EUA',         'club',        7,  true, false, false),
  (262, 'Liga MX',                      'México',      'club',        8,  true, false, false),
  (475, 'Paulistão A1',                 'Brasil',      'state',       10, true, false, false),
  (624, 'Campeonato Carioca',           'Brasil',      'state',       10, true, false, false),
  (2,   'UEFA Champions League',        'Europa',      'continental', 11, true, true,  true),
  (3,   'UEFA Europa League',           'Europa',      'continental', 12, true, true,  true),
  (848, 'UEFA Conference League',       'Europa',      'continental', 13, true, false, false),
  (39,  'Premier League',               'Inglaterra',  'club',        14, true, true,  true),
  (40,  'EFL Championship',             'Inglaterra',  'club',        15, true, false, false),
  (45,  'FA Cup',                       'Inglaterra',  'cup',         16, true, false, false),
  (48,  'EFL Cup',                      'Inglaterra',  'cup',         17, true, false, false),
  (140, 'La Liga',                      'Espanha',     'club',        18, true, true,  true),
  (143, 'Copa del Rey',                 'Espanha',     'cup',         19, true, false, false),
  (135, 'Serie A',                      'Itália',      'club',        20, true, true,  true),
  (137, 'Coppa Italia',                 'Itália',      'cup',         21, true, false, false),
  (78,  'Bundesliga',                   'Alemanha',    'club',        22, true, true,  true),
  (61,  'Ligue 1',                      'França',      'club',        23, true, true,  true),
  (94,  'Primeira Liga',                'Portugal',    'club',        24, true, false, false),
  (88,  'Eredivisie',                   'Holanda',     'club',        25, true, false, false),
  (144, 'Pro League',                   'Bélgica',     'club',        26, true, false, false),
  (203, 'Süper Lig',                    'Turquia',     'club',        27, true, false, false),
  (179, 'Scottish Premiership',         'Escócia',     'club',        28, true, false, false),
  (207, 'Super League',                 'Suíça',       'club',        29, true, false, false),
  (307, 'Saudi Pro League',             'Arábia Saudita','club',      30, true, false, false),
  (98,  'J1 League',                    'Japão',       'club',        31, true, false, false),
  (292, 'K League 1',                   'Coreia do Sul','club',       32, true, false, false),
  (169, 'Chinese Super League',         'China',       'club',        33, true, false, false),
  (188, 'A-League',                     'Austrália',   'club',        34, true, false, false),
  (268, 'Primera División',             'Uruguai',     'club',        35, true, false, false),
  (239, 'Primera A',                    'Colômbia',    'club',        36, true, false, false),
  (281, 'Liga 1',                       'Peru',        'club',        37, true, false, false),
  (75,  'Brasileirão Série C',          'Brasil',      'club',        38, true, false, false),
  (74,  'Brasileirão Feminino',         'Brasil',      'women',       39, true, false, false),
  (525, 'UEFA Women''s Champions League','Europa',     'women',       40, true, false, false),
  (1,   'Copa do Mundo FIFA',           'Mundo',       'national',    41, true, false, false),
  (4,   'Eurocopa',                     'Europa',      'national',    42, true, false, false),
  (9,   'Copa América',                 'América do Sul','national',  43, true, false, false),
  (5,   'UEFA Nations League',          'Europa',      'national',    44, true, false, false),
  (34,  'Eliminatórias — América do Sul','América do Sul','national', 45, true, false, false),
  (32,  'Eliminatórias — Europa',       'Europa',      'national',    46, true, false, false),
  (6,   'Copa das Nações Africanas',    'África',      'national',    47, true, false, false),
  (7,   'Copa da Ásia',                 'Ásia',        'national',    48, true, false, false),
  (15,  'Mundial de Clubes da FIFA',    'Mundo',       'continental', 49, true, false, false),
  (541, 'Recopa Sul-Americana',         'América do Sul','continental',50, true, false, false)
on conflict (id) do nothing;

-- >>> 20261027120000_precos_e_dia_calendario.sql
-- 1) Novos preços: Semanal R$ 13,90 e Mensal R$ 41,90 (Anual mantido em R$ 399,90).
--    Assinaturas e pagamentos já registrados não mudam.
update public.plans set price_cents = 1390 where id = 'weekly';
update public.plans set price_cents = 4190 where id = 'monthly';

-- 2) Jogos do dia = dia do calendário em America/Sao_Paulo (00h00 às 23h59).
--    Fim da divisão Tarde/Noite e da regra de madrugada.
update public.fixtures
   set grade_date = (kickoff_at at time zone 'America/Sao_Paulo')::date
 where grade_date <> (kickoff_at at time zone 'America/Sao_Paulo')::date;

alter table public.fixtures drop column if exists period;

comment on column public.fixtures.grade_date is 'Dia do calendário da partida no horário de Brasília (America/Sao_Paulo).';

-- >>> 20261028120000_bilhetes_prontos_e_automacao.sql
-- Bilhetes prontos do dia (gerados pela IA a partir das análises) e
-- configurações da automação diária.

create table if not exists public.daily_tickets (
  grade_date date primary key,
  status text not null default 'pending' check (status in ('pending', 'generating', 'done', 'error')),
  content jsonb,
  model text,
  error text,
  generated_at timestamptz,
  updated_at timestamptz not null default now()
);

drop trigger if exists daily_tickets_touch on public.daily_tickets;
create trigger daily_tickets_touch before update on public.daily_tickets
  for each row execute function public.touch_updated_at();

alter table public.daily_tickets enable row level security;

-- Mesmo acesso das análises: assinantes ativos ou administradores.
drop policy if exists "daily_tickets_subscribers_read" on public.daily_tickets;
create policy "daily_tickets_subscribers_read" on public.daily_tickets
  for select to authenticated
  using (public.has_active_subscription(auth.uid()) or public.has_role(auth.uid(), 'admin'));

revoke all on public.daily_tickets from anon;
revoke insert, update, delete on public.daily_tickets from authenticated;

-- Novos tipos de operação no registro do painel.
alter table public.sync_runs drop constraint if exists sync_runs_kind_check;
alter table public.sync_runs add constraint sync_runs_kind_check
  check (kind in ('sync', 'generate', 'collect', 'leagues', 'tickets', 'auto'));

-- Automação: liga/desliga e quantas análises gerar por execução diária.
insert into public.app_settings (key, value) values
  ('auto_enabled', 'true'::jsonb),
  ('auto_max_analyses', '4'::jsonb)
on conflict (key) do nothing;

-- >>> 20261029120000_pagamentos_asaas.sql
-- Pagamentos reais pelo Asaas (Pix e cartão, com renovação automática).
-- A ativação acontece SOMENTE pelo webhook verificado do Asaas.

-- Cliente no Asaas (CPF/CNPJ fica só aqui; acesso apenas pelo servidor).
create table if not exists public.billing_customers (
  user_id uuid primary key references auth.users (id) on delete cascade,
  provider text not null default 'asaas',
  customer_ref text not null,
  cpf_cnpj text not null,
  created_at timestamptz not null default now()
);
alter table public.billing_customers enable row level security;
revoke all on public.billing_customers from anon, authenticated;

-- Pagamentos: novos status, boleto, link da fatura e datas.
alter table public.payments drop constraint if exists payments_method_check;
alter table public.payments add constraint payments_method_check check (method in ('card', 'pix', 'boleto'));
alter table public.payments drop constraint if exists payments_status_check;
alter table public.payments add constraint payments_status_check
  check (status in ('demo', 'pending', 'paid', 'overdue', 'failed', 'refunded', 'canceled'));
alter table public.payments add column if not exists invoice_url text;
alter table public.payments add column if not exists due_date date;
alter table public.payments add column if not exists paid_at timestamptz;
create unique index if not exists payments_provider_ref_key on public.payments (provider_ref) where provider_ref is not null;
create index if not exists subscriptions_provider_ref_idx on public.subscriptions (provider, provider_ref);

-- Registro das operações: eventos de cobrança.
alter table public.sync_runs drop constraint if exists sync_runs_kind_check;
alter table public.sync_runs add constraint sync_runs_kind_check
  check (kind in ('sync', 'generate', 'collect', 'leagues', 'tickets', 'auto', 'billing'));

-- Confirma um pagamento do Asaas de forma idempotente: o mesmo pagamento
-- nunca estende o acesso duas vezes. Retorna 'extended', 'duplicate' ou
-- 'unknown_subscription'.
drop function if exists public.asaas_confirm_payment(text, text, integer, text, text, date);
create or replace function public.asaas_confirm_payment(
  _subscription_id uuid,
  _payment_ref text,
  _amount_cents integer,
  _method text,
  _invoice_url text,
  _due_date date
)
returns text
language plpgsql
security definer
set search_path = public
as $$
declare
  _sub public.subscriptions%rowtype;
  _days integer;
  _changed integer;
begin
  select * into _sub from public.subscriptions
   where id = _subscription_id and provider = 'asaas'
   for update;
  if not found then
    return 'unknown_subscription';
  end if;

  insert into public.payments (user_id, subscription_id, plan_id, amount_cents, method, status, provider, provider_ref, invoice_url, due_date, paid_at)
  values (_sub.user_id, _sub.id, _sub.plan_id, _amount_cents, _method, 'paid', 'asaas', _payment_ref, _invoice_url, _due_date, now())
  on conflict (provider_ref) where provider_ref is not null
  do update set status = 'paid', paid_at = now(), amount_cents = excluded.amount_cents
   where public.payments.status <> 'paid';
  get diagnostics _changed = row_count;
  if _changed = 0 then
    return 'duplicate';
  end if;

  select duration_days into _days from public.plans where id = _sub.plan_id;

  update public.subscriptions
     set status = 'active',
         current_period_start = case when _sub.status = 'active' then current_period_start else now() end,
         current_period_end = greatest(
           case when _sub.status = 'active' then current_period_end else now() end,
           now()
         ) + make_interval(days => coalesce(_days, 30))
   where id = _sub.id;

  return 'extended';
end;
$$;

revoke execute on function public.asaas_confirm_payment(uuid, text, integer, text, text, date) from public, anon, authenticated;
grant execute on function public.asaas_confirm_payment(uuid, text, integer, text, text, date) to service_role;

select 'GreenGoal instalado com sucesso' as resultado;

-- >>> 20261126120000_estatisticas_e_favoritos.sql
-- Estatísticas dinâmicas e favoritos.

-- Forma recente (V/E/D, mais recente primeiro) gravada na coleta, para os
-- cartões de jogos mostrarem sem carregar o pacote de dados.
alter table public.fixtures add column if not exists form_home text;
alter table public.fixtures add column if not exists form_away text;
alter table public.fixtures drop constraint if exists fixtures_form_check;
alter table public.fixtures add constraint fixtures_form_check
  check ((form_home is null or form_home ~ '^[VED]{0,10}$') and (form_away is null or form_away ~ '^[VED]{0,10}$'));

-- Times favoritos: cada pessoa vê e altera só os seus.
create table if not exists public.favorite_teams (
  user_id uuid not null references auth.users (id) on delete cascade,
  team_id bigint not null,
  team_name text not null,
  team_logo text,
  created_at timestamptz not null default now(),
  primary key (user_id, team_id)
);
alter table public.favorite_teams enable row level security;

drop policy if exists "favorite_teams_select_own" on public.favorite_teams;
create policy "favorite_teams_select_own" on public.favorite_teams
  for select to authenticated using (user_id = auth.uid());
drop policy if exists "favorite_teams_insert_own" on public.favorite_teams;
create policy "favorite_teams_insert_own" on public.favorite_teams
  for insert to authenticated with check (user_id = auth.uid());
drop policy if exists "favorite_teams_delete_own" on public.favorite_teams;
create policy "favorite_teams_delete_own" on public.favorite_teams
  for delete to authenticated using (user_id = auth.uid());

revoke all on public.favorite_teams from anon;
revoke update on public.favorite_teams from authenticated;
grant select, insert, delete on public.favorite_teams to authenticated;

-- Limite de favoritos por pessoa (evita abuso).
create or replace function public.favorite_teams_limit()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if (select count(*) from public.favorite_teams where user_id = new.user_id) >= 50 then
    raise exception 'Limite de 50 times favoritos atingido.';
  end if;
  return new;
end;
$$;
drop trigger if exists favorite_teams_limit on public.favorite_teams;
create trigger favorite_teams_limit before insert on public.favorite_teams
  for each row execute function public.favorite_teams_limit();

-- Automação: quantas partidas terão estatísticas coletadas por execução
-- (sem IA; só consultas à API-Football, a maioria em cache).
insert into public.app_settings (key, value) values ('auto_max_stats', '6'::jsonb)
on conflict (key) do nothing;

-- >>> 20261127120000_preco_semanal.sql
-- Plano semanal passa a custar R$ 10,90 (mensal e anual sem mudança).
update public.plans set price_cents = 1090 where id = 'weekly';

-- >>> 20261128120000_precos_novos.sql
-- Novos preços: Semanal R$ 7,90 · Mensal R$ 16,90 · Anual R$ 99,90 (≈ R$ 8,33/mês).
update public.plans set price_cents = 790 where id = 'weekly';
update public.plans set price_cents = 1690 where id = 'monthly';
update public.plans set price_cents = 9990, monthly_equivalent_cents = 833 where id = 'annual';

-- >>> 20261128120100_resultados_e_meus_bilhetes.sql
-- Resultados das partidas encerradas e "Meus bilhetes".

-- Estatísticas finais e eventos (gols, cartões) das partidas encerradas.
-- São fatos públicos do jogo: leitura liberada; escrita só pelo servidor.
create table if not exists public.fixture_results (
  fixture_id bigint primary key references public.fixtures (id) on delete cascade,
  stats jsonb not null default '[]'::jsonb,
  events jsonb not null default '[]'::jsonb,
  collected_at timestamptz not null default now()
);
alter table public.fixture_results enable row level security;
drop policy if exists "fixture_results_public_read" on public.fixture_results;
create policy "fixture_results_public_read" on public.fixture_results
  for select to anon, authenticated using (true);
revoke insert, update, delete on public.fixture_results from anon, authenticated;
grant select on public.fixture_results to anon, authenticated;

-- Bilhetes montados pela própria pessoa. Cada um vê e apaga só os seus;
-- criação e liquidação passam pelo servidor (que valida jogos e mercados).
create table if not exists public.user_slips (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  title text check (title is null or char_length(title) <= 80),
  selections jsonb not null check (jsonb_typeof(selections) = 'array' and jsonb_array_length(selections) between 1 and 20),
  stake_units numeric(6, 2) not null default 1 check (stake_units > 0 and stake_units <= 100),
  odd_total numeric(12, 2),
  status text not null default 'open' check (status in ('open', 'won', 'lost', 'void')),
  source text not null default 'manual' check (source in ('manual', 'ready')),
  settled_at timestamptz,
  created_at timestamptz not null default now()
);
create index if not exists user_slips_user_idx on public.user_slips (user_id, created_at desc);
create index if not exists user_slips_open_idx on public.user_slips (status) where status = 'open';
alter table public.user_slips enable row level security;

drop policy if exists "user_slips_select_own" on public.user_slips;
create policy "user_slips_select_own" on public.user_slips
  for select to authenticated using (user_id = auth.uid());
drop policy if exists "user_slips_delete_own" on public.user_slips;
create policy "user_slips_delete_own" on public.user_slips
  for delete to authenticated using (user_id = auth.uid());
revoke all on public.user_slips from anon;
revoke insert, update on public.user_slips from authenticated;
grant select, delete on public.user_slips to authenticated;

-- Limite por pessoa (evita abuso).
create or replace function public.user_slips_limit()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if (select count(*) from public.user_slips where user_id = new.user_id) >= 500 then
    raise exception 'Limite de 500 bilhetes atingido. Apague bilhetes antigos para salvar novos.';
  end if;
  return new;
end;
$$;
drop trigger if exists user_slips_limit on public.user_slips;
create trigger user_slips_limit before insert on public.user_slips
  for each row execute function public.user_slips_limit();

-- Automação: quantas partidas encerradas terão estatísticas finais coletadas por execução.
insert into public.app_settings (key, value) values ('auto_max_results', '8'::jsonb)
on conflict (key) do nothing;

-- >>> 20261128120200_extras.sql
-- Extras: jogo quente, classificação dos campeonatos, notificações,
-- e-mails automáticos, logos guardados e novos tipos no registro.

-- Selo "jogo quente": quantos mercados se repetiram em todos os ângulos.
alter table public.fixtures add column if not exists hot_markets smallint;

-- Classificação por campeonato (coletada pela automação; leitura pública).
create table if not exists public.league_standings (
  league_id integer not null,
  season integer not null,
  standings jsonb not null default '[]'::jsonb,
  updated_at timestamptz not null default now(),
  primary key (league_id, season)
);
alter table public.league_standings enable row level security;
drop policy if exists "league_standings_public_read" on public.league_standings;
create policy "league_standings_public_read" on public.league_standings
  for select to anon, authenticated using (true);
revoke insert, update, delete on public.league_standings from anon, authenticated;
grant select on public.league_standings to anon, authenticated;

-- Preferências da pessoa (e-mails e notificações).
alter table public.profiles add column if not exists email_opt_out boolean not null default false;
alter table public.profiles add column if not exists notify_prefs jsonb not null
  default '{"bilhetes_prontos": true, "favoritos": true, "conferidos": true}'::jsonb;

-- Inscrições de notificação no navegador/celular (Web Push).
create table if not exists public.push_subscriptions (
  endpoint text primary key check (char_length(endpoint) <= 1000),
  user_id uuid not null references auth.users (id) on delete cascade,
  p256dh text not null check (char_length(p256dh) <= 200),
  auth text not null check (char_length(auth) <= 100),
  created_at timestamptz not null default now()
);
create index if not exists push_subscriptions_user_idx on public.push_subscriptions (user_id);
alter table public.push_subscriptions enable row level security;
drop policy if exists "push_select_own" on public.push_subscriptions;
create policy "push_select_own" on public.push_subscriptions for select to authenticated using (user_id = auth.uid());
drop policy if exists "push_delete_own" on public.push_subscriptions;
create policy "push_delete_own" on public.push_subscriptions for delete to authenticated using (user_id = auth.uid());
revoke all on public.push_subscriptions from anon;
revoke insert, update on public.push_subscriptions from authenticated;
grant select, delete on public.push_subscriptions to authenticated;

-- Registro de envios (evita mandar o mesmo e-mail/aviso duas vezes). Só o servidor.
create table if not exists public.notification_log (
  user_id uuid not null references auth.users (id) on delete cascade,
  channel text not null check (channel in ('email', 'push')),
  kind text not null check (char_length(kind) <= 40),
  ref text not null check (char_length(ref) <= 80),
  sent_at timestamptz not null default now(),
  primary key (user_id, channel, kind, ref)
);
alter table public.notification_log enable row level security;
revoke all on public.notification_log from anon, authenticated;

-- Novos tipos de operação no registro do painel.
alter table public.sync_runs drop constraint if exists sync_runs_kind_check;
alter table public.sync_runs add constraint sync_runs_kind_check
  check (kind in ('sync', 'generate', 'collect', 'leagues', 'tickets', 'auto', 'billing', 'discord', 'email', 'push', 'live', 'logos', 'standings'));

-- Configurações novas.
insert into public.app_settings (key, value) values
  ('live_enabled', 'false'::jsonb),
  ('auto_max_standings', '4'::jsonb),
  ('discord_enabled', 'true'::jsonb),
  ('emails_enabled', 'true'::jsonb),
  ('push_enabled', 'true'::jsonb)
on conflict (key) do nothing;

-- Logos guardados no próprio Supabase (Storage). Só existe no Supabase real.
do $$
begin
  if exists (select 1 from information_schema.schemata where schema_name = 'storage') then
    insert into storage.buckets (id, name, public) values ('logos', 'logos', true)
    on conflict (id) do update set public = true;
  end if;
end $$;

-- >>> 20261201120000_limite_de_tentativas.sql
-- Limite de tentativas para ações do site (checkout, bilhetes, buscas...).
-- Contador por chave e janela de tempo, atualizado de forma atômica.
-- Só o servidor (service role) usa; ninguém lê ou grava pelo navegador.
create table if not exists public.rate_limits (
  key text not null check (char_length(key) <= 200),
  window_start timestamptz not null,
  hits integer not null default 0,
  primary key (key, window_start)
);
alter table public.rate_limits enable row level security;
revoke all on public.rate_limits from anon, authenticated;

-- Registra uma tentativa e devolve true se ainda está dentro do limite.
create or replace function public.hit_rate_limit(_key text, _max integer, _window_seconds integer)
returns boolean
language plpgsql
security definer
set search_path = public
as $$
declare
  _start timestamptz := to_timestamp(floor(extract(epoch from now()) / _window_seconds) * _window_seconds);
  _hits integer;
begin
  insert into public.rate_limits (key, window_start, hits) values (_key, _start, 1)
  on conflict (key, window_start) do update set hits = public.rate_limits.hits + 1
  returning hits into _hits;
  -- Limpeza ocasional de janelas antigas.
  if random() < 0.01 then
    delete from public.rate_limits where window_start < now() - interval '1 day';
  end if;
  return _hits <= _max;
end;
$$;
revoke all on function public.hit_rate_limit(text, integer, integer) from public, anon, authenticated;
grant execute on function public.hit_rate_limit(text, integer, integer) to service_role;
