-- Preparacao: aplicar antes de publicar account-access. Nao corta o cliente antigo.
begin;
create table if not exists public.account_access_windows (
  bucket text primary key,
  opened_at timestamptz not null,
  attempts integer not null check (attempts > 0)
);
alter table public.account_access_windows enable row level security;
revoke all on public.account_access_windows from public, anon, authenticated;

create or replace function public.consume_account_access_attempt(p_action text, p_nick text)
returns boolean language plpgsql security definer set search_path = '' as $$
declare
  v_now timestamptz := clock_timestamp();
  v_global text;
  v_nick text;
  v_count integer;
begin
  if p_action is null or p_action not in ('register','recover') or
     p_nick is null or p_nick !~ '^[a-z0-9_]{3,16}$' then return false; end if;
  -- Serializa operacoes da mesma acao, inclusive nick e limite global.
  perform pg_catalog.pg_advisory_xact_lock(20260902, case when p_action='register' then 1 else 2 end);
  v_now := clock_timestamp();
  v_global := p_action || ':global';
  v_nick := p_action || ':' || encode(extensions.digest(p_nick,'sha256'),'hex');
  delete from public.account_access_windows where bucket like p_action || ':%'
    and opened_at <= v_now - interval '15 minutes';
  insert into public.account_access_windows(bucket,opened_at,attempts) values(v_global,v_now,1)
    on conflict(bucket) do update set attempts=least(public.account_access_windows.attempts+1,301)
    returning attempts into v_count;
  if v_count > 300 then return false; end if;
  insert into public.account_access_windows(bucket,opened_at,attempts) values(v_nick,v_now,1)
    on conflict(bucket) do update set attempts=least(public.account_access_windows.attempts+1,6)
    returning attempts into v_count;
  return v_count <= 5;
end $$;
revoke all on function public.consume_account_access_attempt(text,text) from public, anon, authenticated;
grant execute on function public.consume_account_access_attempt(text,text) to service_role;
grant execute on function public.register_with_recovery(text,text),
  public.reset_password_with_recovery(text,text,text) to service_role;
commit;
select 'TURNSTILE_PREPARACAO_OK' as status;
