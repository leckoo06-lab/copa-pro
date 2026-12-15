-- SOMENTE apos publicar e testar Edge Function + frontend (docs/TURNSTILE.md).
-- Este passo bloqueia o bypass via RPC direta. Clientes antigos precisam atualizar.
begin;
revoke all on function public.register(text,text), public.register_with_recovery(text,text),
  public.reset_password_with_recovery(text,text,text) from public, anon, authenticated;
grant execute on function public.register_with_recovery(text,text),
  public.reset_password_with_recovery(text,text,text) to service_role;
commit;
select p.oid::regprocedure as assinatura,
  has_function_privilege('anon',p.oid,'EXECUTE') as anon_executa,
  has_function_privilege('authenticated',p.oid,'EXECUTE') as autenticado_executa,
  has_function_privilege('service_role',p.oid,'EXECUTE') as servidor_executa
from pg_proc p join pg_namespace n on n.oid=p.pronamespace
where n.nspname='public' and p.proname in ('register_with_recovery','reset_password_with_recovery');
