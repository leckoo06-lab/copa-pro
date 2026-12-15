-- Registro das correcoes ja aplicadas manualmente no projeto em setembro/2026.
-- Nao reabre permissoes anonimas se o corte Turnstile ja foi aplicado.
begin;
alter view public.match_replays set (security_invoker = true);
alter function public.club_xp_required(integer) set search_path = '';
alter function public.level_for_xp(integer) set search_path = '';
alter function public.owns_progression_club(uuid) set search_path = '';
create schema if not exists extensions;
grant usage on schema extensions to anon, authenticated, service_role;
do $$ begin
  if exists (select 1 from pg_extension e join pg_namespace n on n.oid=e.extnamespace
    where e.extname='citext' and n.nspname <> 'extensions') then
    alter extension citext set schema extensions;
  end if;
end $$;
revoke execute on function public.register_with_recovery(text,text),
  public.reset_password_with_recovery(text,text,text) from public, authenticated;
grant execute on function public.register_with_recovery(text,text),
  public.reset_password_with_recovery(text,text,text) to service_role;
commit;
