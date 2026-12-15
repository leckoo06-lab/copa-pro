-- ============================================================
-- COPA PRÓ v2.6 — planos táticos por setor
-- Execute depois de 09-motor-partida.sql.
-- ============================================================

alter table public.club_lineups
  add column if not exists tactical_style text not null default 'balanced'
    check (tactical_style in ('defensive','balanced','offensive')),
  add column if not exists tactical_instructions jsonb not null default '{"defense":"hold_shape","midfield":"support","attack":"mixed"}'::jsonb,
  add column if not exists last_tactical_request_id uuid,
  add column if not exists tactical_updated_at timestamptz not null default now();

alter table public.match_simulations
  add column if not exists home_tactical_plan jsonb,
  add column if not exists away_tactical_plan jsonb;

create or replace function public.valid_tactical_instructions(p_instructions jsonb)
returns boolean
language sql
immutable
strict
set search_path=public
as $$
  select jsonb_typeof(p_instructions)='object'
     and p_instructions ?& array['defense','midfield','attack']
     and not exists(select 1 from jsonb_object_keys(p_instructions) key where key not in ('defense','midfield','attack'))
     and p_instructions->>'defense' in ('protect_box','hold_shape','high_line')
     and p_instructions->>'midfield' in ('keep_ball','support','fast_pass')
     and p_instructions->>'attack' in ('counter','wings','mixed','central')
$$;

alter table public.club_lineups drop constraint if exists club_lineups_tactical_instructions_check;
alter table public.club_lineups add constraint club_lineups_tactical_instructions_check
  check (public.valid_tactical_instructions(tactical_instructions));

-- Modificadores usados pelo servidor para recalcular a partida.
create or replace function public.tactical_plan_modifiers(p_instructions jsonb,p_style text)
returns jsonb
language plpgsql
immutable
strict
set search_path=public
as $$
declare attack int:=0;midfield int:=0;defense int:=0;fatigue int:=10;risk int:=20;
begin
  if not public.valid_tactical_instructions(p_instructions) then raise exception 'invalid_tactical_instructions'; end if;
  case p_instructions->>'defense'
    when 'protect_box' then defense:=defense+8;attack:=attack-2;midfield:=midfield-2;fatigue:=fatigue-3;risk:=risk-6;
    when 'hold_shape' then defense:=defense+3;midfield:=midfield+1;
    when 'high_line' then defense:=defense+1;attack:=attack+3;midfield:=midfield+4;fatigue:=fatigue+7;risk:=risk+9;
  end case;
  case p_instructions->>'midfield'
    when 'keep_ball' then attack:=attack-1;midfield:=midfield+7;defense:=defense+2;fatigue:=fatigue+1;risk:=risk-3;
    when 'support' then attack:=attack+2;midfield:=midfield+4;defense:=defense+2;fatigue:=fatigue+2;
    when 'fast_pass' then attack:=attack+6;midfield:=midfield+2;defense:=defense-2;fatigue:=fatigue+5;risk:=risk+5;
  end case;
  case p_instructions->>'attack'
    when 'counter' then attack:=attack+4;midfield:=midfield-1;defense:=defense+2;fatigue:=fatigue+2;risk:=risk+2;
    when 'wings' then attack:=attack+6;midfield:=midfield+1;defense:=defense-1;fatigue:=fatigue+4;risk:=risk+2;
    when 'mixed' then attack:=attack+3;midfield:=midfield+2;fatigue:=fatigue+1;
    when 'central' then attack:=attack+7;midfield:=midfield+2;defense:=defense-2;fatigue:=fatigue+4;risk:=risk+4;
  end case;
  if p_style='defensive' then defense:=defense+6;attack:=attack-3;fatigue:=fatigue-2;risk:=risk-4;
  elsif p_style='offensive' then attack:=attack+6;midfield:=midfield+2;defense:=defense-3;fatigue:=fatigue+5;risk:=risk+6;
  elsif p_style<>'balanced' then raise exception 'invalid_tactical_style';end if;
  return jsonb_build_object('attack',attack,'midfield',midfield,'defense',defense,'fatigue',greatest(4,least(35,fatigue)),'risk',greatest(0,least(100,risk)));
end;
$$;

create or replace function public.save_tactical_plan(
  p_request_id uuid,
  p_lineup_id uuid,
  p_expected_revision int,
  p_style text,
  p_instructions jsonb
)
returns public.club_lineups
language plpgsql
security definer
set search_path=public
as $$
declare lineup public.club_lineups;cid uuid;club_level int;new_tactic text;required_level int;
begin
  if auth.uid() is null then raise exception 'not_authenticated';end if;
  if p_request_id is null then raise exception 'request_id_required';end if;
  if p_style not in ('defensive','balanced','offensive') then raise exception 'invalid_tactical_style';end if;
  if not public.valid_tactical_instructions(p_instructions) then raise exception 'invalid_tactical_instructions';end if;
  select c.id,c.level into cid,club_level from public.clubs c where c.owner_id=auth.uid() for update;
  if cid is null then raise exception 'club_missing';end if;
  select * into lineup from public.club_lineups where id=p_lineup_id and club_id=cid and is_active for update;
  if lineup.id is null then raise exception 'lineup_not_found';end if;
  if lineup.last_tactical_request_id=p_request_id then return lineup;end if;
  if p_expected_revision is null or lineup.revision<>p_expected_revision then raise exception 'lineup_revision_conflict';end if;
  new_tactic:=case p_style when 'defensive' then 'Defensiva' when 'offensive' then 'Ofensiva' else 'Equilibrada' end;
  select unlock_level into required_level from public.tactics where id=new_tactic and active;
  if required_level is null or club_level<required_level then raise exception 'tactic_locked';end if;
  perform public.tactical_plan_modifiers(p_instructions,p_style);
  update public.club_lineups
     set tactic_id=new_tactic,tactical_style=p_style,tactical_instructions=p_instructions,
         revision=revision+1,last_tactical_request_id=p_request_id,tactical_updated_at=now(),updated_at=now()
   where id=lineup.id returning * into lineup;
  return lineup;
end;
$$;

-- Congela o plano junto da escalação quando a simulação nasce.
create or replace function public.snapshot_match_tactical_plans()
returns trigger
language plpgsql
security definer
set search_path=public
as $$
begin
  select jsonb_build_object('style',tactical_style,'instructions',tactical_instructions,'modifiers',public.tactical_plan_modifiers(tactical_instructions,tactical_style))
    into new.home_tactical_plan from public.club_lineups where id=new.home_lineup_id;
  select jsonb_build_object('style',tactical_style,'instructions',tactical_instructions,'modifiers',public.tactical_plan_modifiers(tactical_instructions,tactical_style))
    into new.away_tactical_plan from public.club_lineups where id=new.away_lineup_id;
  return new;
end;
$$;

drop trigger if exists before_match_simulation_snapshot_tactics on public.match_simulations;
create trigger before_match_simulation_snapshot_tactics
before insert on public.match_simulations
for each row execute function public.snapshot_match_tactical_plans();

revoke execute on function public.valid_tactical_instructions(jsonb) from public;
revoke execute on function public.tactical_plan_modifiers(jsonb,text) from public;
revoke execute on function public.snapshot_match_tactical_plans() from public;
revoke execute on function public.save_tactical_plan(uuid,uuid,int,text,jsonb) from public;
grant execute on function public.save_tactical_plan(uuid,uuid,int,text,jsonb) to authenticated;

-- O cliente envia escolhas, nunca os modificadores calculados.
