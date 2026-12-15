-- Camada preparatoria, sem ativacao no app. Nao modifica o campeonato legado.
-- Aplicar somente em homologacao por enquanto. Funcoes restritas ao servidor.
begin;
create schema if not exists league_v2;
revoke all on schema league_v2 from public,anon,authenticated;
grant usage on schema league_v2 to service_role;

create table if not exists league_v2.groups (
  id uuid primary key default gen_random_uuid(),
  category smallint not null check(category between 1 and 4),
  status text not null default 'open' check(status in ('open','active','finished')),
  created_at timestamptz not null default now()
);
create table if not exists league_v2.seats (
  group_id uuid not null references league_v2.groups(id),
  slot smallint not null check(slot between 1 and 10),
  kind text not null check(kind in ('npc','human')),
  club_id uuid references public.clubs(id),
  display_name text not null,
  npc_strength smallint,
  revision integer not null default 1 check(revision>=1),
  primary key(group_id,slot),
  unique(group_id,club_id),
  check((kind='npc' and club_id is null and npc_strength is not null and npc_strength between 40 and 99)
     or (kind='human' and club_id is not null and npc_strength is null))
);
create table if not exists league_v2.matches (
  id uuid primary key default gen_random_uuid(),
  group_id uuid not null references league_v2.groups(id),
  round_no smallint not null check(round_no between 1 and 9),
  home_slot smallint not null,
  away_slot smallint not null,
  scheduled_at timestamptz not null,
  status text not null default 'scheduled' check(status in ('scheduled','prepared','halftime','completed')),
  home_revision integer,
  away_revision integer,
  home_goals smallint,
  away_goals smallint,
  foreign key(group_id,home_slot) references league_v2.seats(group_id,slot),
  foreign key(group_id,away_slot) references league_v2.seats(group_id,slot),
  check(home_slot<>away_slot),
  check(status='scheduled' or (home_revision is not null and away_revision is not null)),
  check(status<>'completed' or (home_goals is not null and away_goals is not null and home_goals>=0 and away_goals>=0))
);
create unique index if not exists league_v2_pair on league_v2.matches(group_id,least(home_slot,away_slot),greatest(home_slot,away_slot));
create table if not exists league_v2.memberships (
  club_id uuid primary key references public.clubs(id),
  group_id uuid not null,
  slot smallint not null,
  joined_at timestamptz not null default now(),
  unique(group_id,slot),
  foreign key(group_id,slot) references league_v2.seats(group_id,slot)
);
alter table league_v2.groups enable row level security;
alter table league_v2.seats enable row level security;
alter table league_v2.matches enable row level security;
alter table league_v2.memberships enable row level security;
revoke all on league_v2.groups,league_v2.seats,league_v2.matches,league_v2.memberships from public,anon,authenticated,service_role;

create or replace function league_v2.create_group(p_category smallint)
returns uuid language plpgsql security definer set search_path=pg_catalog,league_v2,public as $$
declare gid uuid; r integer; j integer; slots integer[]:=array[1,2,3,4,5,6,7,8,9,10]; h integer; a integer;
begin
  if p_category is null or p_category not between 1 and 4 then raise exception 'invalid_category';end if;
  insert into league_v2.groups(category) values(p_category) returning id into gid;
  insert into league_v2.seats(group_id,slot,kind,display_name,npc_strength)
    select gid,n,'npc',(array['Vila Nova','Uniao da Praca','Bola de Rua','Estrela do Parque','Amigos da Vila','Atletico Jardim','Turma do Campo','Real Bairro','Juventude Local','Bons de Bola'])[n] || ' · NPC',
      50+(p_category-1)*10+(n%5) from generate_series(1,10) n;
  -- Round-robin: dez vagas, nove rodadas, cinco jogos por rodada.
  for r in 1..9 loop
    for j in 1..5 loop
      h:=slots[j];a:=slots[11-j];
      if r%2=0 then h:=slots[11-j];a:=slots[j];end if;
      insert into league_v2.matches(group_id,round_no,home_slot,away_slot,scheduled_at)
      values(gid,r,h,a,now()+(r-1)*interval '1 day');
    end loop;
    slots:=array[slots[1],slots[10]]||slots[2:9];
  end loop;
  return gid;
end $$;

create or replace function league_v2.enroll_club(p_club_id uuid)
returns league_v2.memberships language plpgsql security definer set search_path=pg_catalog,league_v2,public as $$
declare member league_v2.memberships; g league_v2.groups; chosen smallint; cname text;
begin
  if p_club_id is null then raise exception 'club_missing';end if;
  -- Serializa escolha/criacao de vagas. O motor futuro deve travar grupo antes do jogo.
  perform pg_advisory_xact_lock(260026);
  select name into cname from public.clubs where id=p_club_id;
  if not found then raise exception 'club_missing';end if;
  select m.* into member from league_v2.memberships m join league_v2.groups x on x.id=m.group_id
    where m.club_id=p_club_id and x.status<>'finished';
  if found then return member;end if;
  -- Categoria inicial 1. Promocao/rebaixamento sera uma migracao posterior.
  for g in select * from league_v2.groups where category=1 and status in ('open','active') order by created_at,id for update loop
    select s.slot into chosen from league_v2.seats s where s.group_id=g.id and s.kind='npc'
      and not exists(select 1 from league_v2.matches m where m.group_id=s.group_id
        and (m.home_slot=s.slot or m.away_slot=s.slot) and m.status<>'scheduled')
      order by s.slot limit 1;
    exit when chosen is not null;
  end loop;
  if chosen is null then
    g.id:=league_v2.create_group(1::smallint);chosen:=1;
  end if;
  update league_v2.seats set kind='human',club_id=p_club_id,display_name=cname,npc_strength=null,revision=revision+1
    where group_id=g.id and slot=chosen and kind='npc';
  if not found then raise exception 'seat_unavailable';end if;
  insert into league_v2.memberships(club_id,group_id,slot) values(p_club_id,g.id,chosen)
    on conflict(club_id) do update set group_id=excluded.group_id,slot=excluded.slot,joined_at=now()
    returning * into member;
  return member;
end $$;

create or replace function league_v2.prepare_match(p_match_id uuid,p_home_revision integer,p_away_revision integer)
returns league_v2.matches language plpgsql security definer set search_path=pg_catalog,league_v2,public as $$
declare gid uuid; m league_v2.matches; hr integer; ar integer;
begin
  select group_id into gid from league_v2.matches where id=p_match_id;
  if gid is null then raise exception 'match_missing';end if;
  perform 1 from league_v2.groups where id=gid and status<>'finished' for update;
  if not found then raise exception 'group_finished';end if;
  select * into m from league_v2.matches where id=p_match_id for update;
  select revision into hr from league_v2.seats where group_id=gid and slot=m.home_slot;
  select revision into ar from league_v2.seats where group_id=gid and slot=m.away_slot;
  if p_home_revision is distinct from hr or p_away_revision is distinct from ar then raise exception 'participant_changed';end if;
  if m.status<>'scheduled' then return m;end if;
  update league_v2.matches set status='prepared',home_revision=hr,away_revision=ar where id=m.id returning * into m;
  update league_v2.groups set status='active' where id=gid;
  return m;
end $$;

revoke all on function league_v2.create_group(smallint),league_v2.enroll_club(uuid),league_v2.prepare_match(uuid,integer,integer) from public,anon,authenticated,service_role;
grant execute on function league_v2.enroll_club(uuid),league_v2.prepare_match(uuid,integer,integer) to service_role;
-- create_group e tabelas permanecem internas; sem RPC publico, trigger ou cron de ativacao.
commit;
