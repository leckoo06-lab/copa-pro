-- ============================================================
-- COPA PRÓ — RPG online (Supabase schema)
-- Cole tudo isso no Supabase: SQL Editor -> New query -> Run
-- ============================================================

create extension if not exists citext;

-- ---------- PERFIL DO JOGADOR ----------
create table if not exists public.profiles (
  id          uuid primary key references auth.users(id) on delete cascade,
  nick        citext unique not null,
  level       int  not null default 1,
  xp          int  not null default 0,
  coins       int  not null default 100,
  points      int  not null default 0,
  energy      int  not null default 5,
  energy_max  int  not null default 5,
  last_energy timestamptz not null default now(),
  wins        int  not null default 0,
  team        jsonb not null default '{}'::jsonb,   -- escudo/nome do time (cosmético)
  created_at  timestamptz not null default now()
);

-- ---------- DEFINIÇÃO DAS MISSÕES (autoridade no servidor) ----------
create table if not exists public.mission_defs (
  key         text primary key,
  label       text not null,
  seconds     int  not null,
  xp          int  not null,
  coins       int  not null,
  points      int  not null,
  energy_cost int  not null default 1
);

insert into public.mission_defs (key,label,seconds,xp,coins,points,energy_cost) values
  ('treino',   'Treino leve', 1800,   20,  30,  10, 1),  -- 30 min
  ('amistoso', 'Amistoso',    7200,   60,  90,  35, 1),  -- 2 h
  ('peneira',  'Peneira',     14400, 140, 180,  80, 2),  -- 4 h
  ('excursao', 'Excursão',    28800, 320, 400, 200, 3)   -- 8 h
on conflict (key) do update set
  label=excluded.label, seconds=excluded.seconds, xp=excluded.xp,
  coins=excluded.coins, points=excluded.points, energy_cost=excluded.energy_cost;

-- ---------- MISSÃO ATIVA (uma por jogador) ----------
create table if not exists public.active_missions (
  profile_id uuid primary key references public.profiles(id) on delete cascade,
  mission_key text not null references public.mission_defs(key),
  started_at timestamptz not null default now(),
  ends_at    timestamptz not null
);

-- ---------- cria o perfil quando o usuário se cadastra ----------
create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path=public as $$
begin
  insert into public.profiles (id, nick)
  values (new.id, coalesce(nullif(new.raw_user_meta_data->>'nick',''), 'Jogador'));
  return new;
end; $$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users for each row execute function public.handle_new_user();

-- ---------- curva de nível ----------
create or replace function public.level_for_xp(p_xp int)
returns int language sql immutable as $$
  select greatest(1, floor(sqrt(greatest(p_xp,0)::numeric/50))::int + 1);
$$;

-- ---------- regenera energia com o tempo (1 a cada 30 min, até o máximo) ----------
create or replace function public.regen_energy(p_id uuid)
returns void language plpgsql security definer set search_path=public as $$
declare p public.profiles; gained int; mins int;
begin
  select * into p from public.profiles where id=p_id for update;
  if p.energy >= p.energy_max then
    update public.profiles set last_energy=now() where id=p_id; return;
  end if;
  mins := floor(extract(epoch from (now()-p.last_energy))/60)::int;
  gained := floor(mins/30)::int;
  if gained > 0 then
    update public.profiles
      set energy = least(energy_max, energy + gained),
          last_energy = last_energy + make_interval(mins => gained*30)
      where id=p_id;
  end if;
end; $$;

-- ---------- COMEÇAR MISSÃO ----------
create or replace function public.start_mission(p_key text)
returns public.active_missions language plpgsql security definer set search_path=public as $$
declare d public.mission_defs; me uuid := auth.uid(); prof public.profiles; row public.active_missions;
begin
  if me is null then raise exception 'not authenticated'; end if;
  select * into d from public.mission_defs where key=p_key;
  if not found then raise exception 'missao invalida'; end if;
  if exists (select 1 from public.active_missions where profile_id=me) then
    raise exception 'ja esta em uma missao';
  end if;
  perform public.regen_energy(me);
  select * into prof from public.profiles where id=me for update;
  if prof.energy < d.energy_cost then raise exception 'sem energia'; end if;
  update public.profiles set energy = energy - d.energy_cost where id=me;
  insert into public.active_missions(profile_id,mission_key,started_at,ends_at)
    values (me, p_key, now(), now() + make_interval(secs => d.seconds))
    returning * into row;
  return row;
end; $$;

-- ---------- COLETAR MISSÃO ----------
create or replace function public.collect_mission()
returns public.profiles language plpgsql security definer set search_path=public as $$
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
end; $$;

-- ---------- registrar vitória de Copa (dá XP/pontos extras) ----------
create or replace function public.record_cup_win()
returns public.profiles language plpgsql security definer set search_path=public as $$
declare me uuid := auth.uid(); prof public.profiles; newxp int;
begin
  if me is null then raise exception 'not authenticated'; end if;
  select xp into newxp from public.profiles where id=me;
  newxp := newxp + 250;
  update public.profiles
    set wins=wins+1, xp=newxp, level=public.level_for_xp(newxp), points=points+150
    where id=me returning * into prof;
  return prof;
end; $$;

-- ---------- atualizar time/escudo (cosmético) ----------
create or replace function public.update_team(p_team jsonb)
returns public.profiles language plpgsql security definer set search_path=public as $$
declare me uuid := auth.uid(); prof public.profiles;
begin
  if me is null then raise exception 'not authenticated'; end if;
  update public.profiles set team=p_team where id=me returning * into prof;
  return prof;
end; $$;

-- ============================================================
-- SEGURANÇA (RLS + permissões por coluna = anti-trapaça)
-- ============================================================
alter table public.profiles       enable row level security;
alter table public.active_missions enable row level security;
alter table public.mission_defs   enable row level security;

-- ninguém escreve direto nas colunas de stats: só via as funções acima
revoke all on public.profiles from anon, authenticated;
grant select on public.profiles to authenticated;
-- (sem grant de UPDATE: toda alteração passa pelas funções SECURITY DEFINER)

grant select on public.mission_defs to authenticated;
grant select on public.active_missions to authenticated;

-- todos logados leem o ranking; missão ativa só a sua
drop policy if exists "read profiles" on public.profiles;
create policy "read profiles" on public.profiles for select to authenticated using (true);

drop policy if exists "read missions" on public.mission_defs;
create policy "read missions" on public.mission_defs for select to authenticated using (true);

drop policy if exists "read own active" on public.active_missions;
create policy "read own active" on public.active_missions for select to authenticated using (profile_id = auth.uid());

-- ============================================================
-- TEMPO REAL (ranking e presença ao vivo)
-- ============================================================
alter publication supabase_realtime add table public.profiles;

-- pronto! ✅
