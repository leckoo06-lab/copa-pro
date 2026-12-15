CREATE OR REPLACE FUNCTION public.collect_mission()
 RETURNS public.profiles
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare am public.active_missions; d public.mission_defs; me uuid := auth.uid(); prof public.profiles; newxp int;
begin
  if me is null then raise exception 'not authenticated'; end if;
  select * into am from public.active_missions where profile_id=me;
  if not found then raise exception 'sem missao ativa'; end if;
  if am.ends_at > now() then raise exception 'missao ainda nao terminou'; end if;
  select * into d from public.mission_defs where key=am.mission_key;
  select xp into newxp from public.profiles where id=me;
  newxp := newxp + d.xp;
  update public.profiles
    set xp=newxp, level=public.level_for_xp(newxp),
        coins=coins + d.coins, points=points + d.points
    where id=me returning * into prof;
  delete from public.active_missions where profile_id=me;
  return prof;
end; $function$;
