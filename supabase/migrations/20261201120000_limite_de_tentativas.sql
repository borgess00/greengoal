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
