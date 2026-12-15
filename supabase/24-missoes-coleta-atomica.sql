-- Copa Pro: camada 24, coleta unica de recompensa da missao.
-- Aplicar apos 23. Execute este arquivo inteiro, sem reaplicar schema.sql.
-- Preserva assinatura, owner, permissoes, valores e prazo das recompensas.
-- Nao altera contas, tabelas, Turnstile ou arquivos do site.
begin;

do $preflight$
declare v_oid oid; v_hash text;
begin
  v_oid := to_regprocedure('public.collect_mission()');
  if v_oid is null then raise exception 'missing_function: public.collect_mission()'; end if;
  select md5(replace(p.prosrc,chr(13),'')) into v_hash from pg_proc p where p.oid=v_oid;
  if v_hash not in ('3aad2c59260317748a1464c3a23d39c0','ab35412b68c2484ab2b7c762f080ec7a') then
    raise exception 'definition_changed: public.collect_mission(); exporte a definicao atual antes de continuar';
  end if;
end $preflight$;

CREATE OR REPLACE FUNCTION public.collect_mission()
 RETURNS public.profiles
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare am public.active_missions; d public.mission_defs; me uuid := auth.uid(); prof public.profiles;
begin
  if me is null then raise exception 'not authenticated'; end if;
  select * into am from public.active_missions where profile_id=me for update;
  if not found then raise exception 'sem missao ativa'; end if;
  if am.ends_at > now() then raise exception 'missao ainda nao terminou'; end if;
  select * into d from public.mission_defs where key=am.mission_key;
  update public.profiles
    set xp=xp + d.xp, level=public.level_for_xp(xp + d.xp),
        coins=coins + d.coins, points=points + d.points
    where id=me returning * into prof;
  delete from public.active_missions where profile_id=me;
  return prof;
end; $function$;

commit;
select 'MISSOES_COLETA_ATOMICA_OK' as status;
