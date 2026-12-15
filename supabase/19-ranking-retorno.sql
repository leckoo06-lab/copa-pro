-- Copa Pro - correção do contrato de retorno do ranking
-- Execute depois de 18-permissoes-rpc.sql.
-- O campo profiles.nick usa citext; a RPC publica declara text e precisa de cast explícito.

begin;

create or replace function public.get_season_leaderboard(
  p_season_id uuid default null,
  p_page int default 1,
  p_page_size int default 20,
  p_search text default null,
  p_division text default null
)
returns table(
  "position" bigint,club_id uuid,club_name text,short_name text,nick text,division text,
  played int,wins int,draws int,losses int,goal_difference int,points int,
  rating int,rating_delta int,eligible boolean,placement_remaining int,zone text,total_count bigint
)
language plpgsql
security definer
set search_path=public
as $$
declare
  sid uuid;
  safe_page int:=greatest(1,coalesce(p_page,1));
  safe_size int:=least(50,greatest(1,coalesce(p_page_size,20)));
  needle text:=nullif(trim(coalesce(p_search,'')),'');
begin
  if auth.uid() is null then raise exception 'not_authenticated'; end if;
  sid:=p_season_id;
  if sid is null then select id into sid from public.seasons where status='active' order by created_at desc limit 1; end if;
  if sid is null then return; end if;

  return query
  select l.position::bigint,l.club_id::uuid,l.club_name::text,l.short_name::text,l.nick::text,l.division::text,
         l.played::int,l.wins::int,l.draws::int,l.losses::int,l.goal_difference::int,l.points::int,
         l.rating::int,l.rating_delta::int,l.eligible::boolean,l.placement_remaining::int,l.zone::text,(count(*) over())::bigint
    from public.season_leaderboard l
   where l.season_id=sid
     and (p_division is null or p_division='' or p_division='Todas' or l.division=p_division)
     and (needle is null or l.club_name ilike '%'||needle||'%' or l.nick ilike '%'||needle||'%')
   order by l.position
   limit safe_size offset (safe_page-1)*safe_size;
end;
$$;

revoke all on function public.get_season_leaderboard(uuid,integer,integer,text,text) from public,anon,authenticated;
grant execute on function public.get_season_leaderboard(uuid,integer,integer,text,text) to authenticated;

commit;

select 'COPA_PRO_CAMADA_19_RANKING_APLICADA' as status;
