-- Copa Pro - Bloco 12: social seguro e desafios assincronos
-- Execute depois de 12-estadio-instalacoes.sql.
-- Sem chat livre. Presenca aproximada. Amistosos nao alteram rating nem pagam moedas.

create extension if not exists pgcrypto;

create table if not exists public.social_profiles (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  friend_code text not null unique check(friend_code~'^[A-Z0-9]{3}-[A-Z0-9]{3}$'),
  allow_friend_requests boolean not null default true,
  allow_challenges boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.player_presence (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  is_online boolean not null default false,
  last_seen_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.friendships (
  id uuid primary key default gen_random_uuid(),
  user_low uuid not null references public.profiles(id) on delete cascade,
  user_high uuid not null references public.profiles(id) on delete cascade,
  requester_id uuid not null references public.profiles(id) on delete cascade,
  status text not null default 'pending' check(status in('pending','accepted','declined')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check(user_low<>user_high),
  check(requester_id in(user_low,user_high)),
  unique(user_low,user_high)
);

create table if not exists public.player_blocks (
  blocker_id uuid not null references public.profiles(id) on delete cascade,
  blocked_id uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key(blocker_id,blocked_id),
  check(blocker_id<>blocked_id)
);

create table if not exists public.name_reports (
  id uuid primary key default gen_random_uuid(),
  reporter_id uuid not null references public.profiles(id) on delete cascade,
  reported_id uuid not null references public.profiles(id) on delete cascade,
  nick_snapshot text not null,
  reason text not null check(reason in('inappropriate_name','impersonation','bullying','spam')),
  status text not null default 'queued' check(status in('queued','reviewing','actioned','dismissed')),
  created_at timestamptz not null default now(),
  check(reporter_id<>reported_id)
);
create index if not exists name_reports_recent_lookup on public.name_reports(reporter_id,reported_id,created_at desc);

create table if not exists public.social_rate_events (
  id bigint generated always as identity primary key,
  user_id uuid not null references public.profiles(id) on delete cascade,
  action text not null check(action in('friend_request','challenge','report')),
  created_at timestamptz not null default now()
);

create table if not exists public.friend_challenges (
  id uuid primary key default gen_random_uuid(),
  request_id text not null,
  home_user_id uuid not null references public.profiles(id) on delete cascade,
  away_user_id uuid not null references public.profiles(id) on delete cascade,
  home_club_id uuid not null references public.clubs(id),
  away_club_id uuid not null references public.clubs(id),
  home_rating_snapshot integer not null,
  away_rating_snapshot integer not null,
  status text not null default 'invited' check(status in('invited','accepted','declined','resolved','canceled','expired')),
  rules_version text not null default 'friend-v1',
  home_ready boolean not null default false,
  away_ready boolean not null default false,
  home_tactic text,
  away_tactic text,
  home_message text,
  away_message text,
  home_goals smallint,
  away_goals smallint,
  created_at timestamptz not null default now(),
  expires_at timestamptz not null default(now()+interval '48 hours'),
  resolved_at timestamptz,
  updated_at timestamptz not null default now(),
  check(home_user_id<>away_user_id),
  check(home_club_id<>away_club_id),
  check(home_tactic is null or home_tactic in('Defensiva','Equilibrada','Ofensiva','Contra-ataque','Pressao')),
  check(away_tactic is null or away_tactic in('Defensiva','Equilibrada','Ofensiva','Contra-ataque','Pressao')),
  check(home_message is null or home_message in('good_luck','lets_play','great_match','well_played','nice_team','see_you_next')),
  check(away_message is null or away_message in('good_luck','lets_play','great_match','well_played','nice_team','see_you_next')),
  unique(home_user_id,request_id)
);
create unique index if not exists one_active_friend_challenge_per_pair on public.friend_challenges(least(home_user_id::text,away_user_id::text),greatest(home_user_id::text,away_user_id::text)) where status in('invited','accepted');

create or replace function public.ensure_social_profile()
returns text language plpgsql security definer set search_path=public as $$
declare v_code text;begin
  select friend_code into v_code from public.social_profiles where user_id=auth.uid();if found then return v_code;end if;
  loop v_code=upper(substr(encode(extensions.gen_random_bytes(3),'hex'),1,3)||'-'||substr(encode(extensions.gen_random_bytes(3),'hex'),1,3));begin insert into public.social_profiles(user_id,friend_code) values(auth.uid(),v_code);return v_code;exception when unique_violation then end;end loop;
end $$;

create or replace function public.touch_social_presence(p_online boolean default true)
returns void language plpgsql security definer set search_path=public as $$
begin insert into public.player_presence(user_id,is_online,last_seen_at,updated_at) values(auth.uid(),p_online,now(),now()) on conflict(user_id) do update set is_online=excluded.is_online,last_seen_at=now(),updated_at=now();end $$;

create or replace function public.lookup_player_by_friend_code(p_code text)
returns table(user_id uuid,nick text,club_name text,division text,rating integer,trophies bigint,presence_bucket text)
language sql security definer stable set search_path=public as $$
  select p.id,p.nick::text,c.name,c.division,c.rating,(select count(*) from public.club_trophies t where t.club_id=c.id),
    case when pr.is_online then 'online' when now()-pr.last_seen_at<interval '2 hours' then 'recent' when now()-pr.last_seen_at<interval '1 day' then 'today' when now()-pr.last_seen_at<interval '7 days' then 'week' else 'away' end
  from public.social_profiles sp join public.profiles p on p.id=sp.user_id join public.clubs c on c.owner_id=p.id left join public.player_presence pr on pr.user_id=p.id
  where sp.friend_code=upper(trim(p_code)) and p.id<>auth.uid() and not exists(select 1 from public.player_blocks b where (b.blocker_id=auth.uid() and b.blocked_id=p.id) or (b.blocker_id=p.id and b.blocked_id=auth.uid()))
$$;

create or replace function public.check_social_rate(p_action text,p_limit integer,p_window interval)
returns void language plpgsql security definer set search_path=public as $$
begin if (select count(*) from public.social_rate_events where user_id=auth.uid() and action=p_action and created_at>now()-p_window)>=p_limit then raise exception 'rate_limited';end if;insert into public.social_rate_events(user_id,action) values(auth.uid(),p_action);end $$;
revoke all on function public.check_social_rate(text,integer,interval) from public,authenticated;

create or replace function public.send_friend_request(p_friend_code text)
returns public.friendships language plpgsql security definer set search_path=public as $$
declare v_target uuid;v_low uuid;v_high uuid;v_friend public.friendships;begin
  perform public.ensure_social_profile();perform public.check_social_rate('friend_request',10,interval '1 day');select user_id into v_target from public.social_profiles where friend_code=upper(trim(p_friend_code)) and allow_friend_requests;
  if v_target is null or v_target=auth.uid() then raise exception 'player_not_found';end if;if exists(select 1 from public.player_blocks where (blocker_id=auth.uid() and blocked_id=v_target) or(blocker_id=v_target and blocked_id=auth.uid())) then raise exception 'player_blocked';end if;
  v_low=case when auth.uid()::text<v_target::text then auth.uid() else v_target end;v_high=case when auth.uid()::text<v_target::text then v_target else auth.uid() end;
  insert into public.friendships(user_low,user_high,requester_id,status) values(v_low,v_high,auth.uid(),'pending') on conflict(user_low,user_high) do update set requester_id=auth.uid(),status=case when friendships.status='accepted' then 'accepted' else 'pending' end,updated_at=now() returning * into v_friend;return v_friend;
end $$;

create or replace function public.respond_friend_request(p_friendship_id uuid,p_accept boolean)
returns public.friendships language plpgsql security definer set search_path=public as $$
declare v_friend public.friendships;begin select * into v_friend from public.friendships where id=p_friendship_id and auth.uid() in(user_low,user_high) and requester_id<>auth.uid() and status='pending' for update;if not found then raise exception 'request_not_found';end if;update public.friendships set status=case when p_accept then 'accepted' else 'declined' end,updated_at=now() where id=p_friendship_id returning * into v_friend;return v_friend;end $$;

create or replace function public.block_player(p_user_id uuid)
returns void language plpgsql security definer set search_path=public as $$
begin if p_user_id=auth.uid() then raise exception 'invalid_target';end if;insert into public.player_blocks(blocker_id,blocked_id) values(auth.uid(),p_user_id) on conflict do nothing;delete from public.friendships where auth.uid() in(user_low,user_high) and p_user_id in(user_low,user_high);update public.friend_challenges set status='canceled',updated_at=now() where auth.uid() in(home_user_id,away_user_id) and p_user_id in(home_user_id,away_user_id) and status in('invited','accepted');end $$;

create or replace function public.report_player_name(p_user_id uuid,p_reason text)
returns uuid language plpgsql security definer set search_path=public as $$
declare v_id uuid;v_nick text;begin if exists(select 1 from public.name_reports where reporter_id=auth.uid() and reported_id=p_user_id and created_at>now()-interval '1 day') then raise exception 'report_already_sent';end if;if p_reason not in('inappropriate_name','impersonation','bullying','spam') then raise exception 'invalid_reason';end if;perform public.check_social_rate('report',5,interval '1 day');select nick::text into v_nick from public.profiles where id=p_user_id;if v_nick is null or p_user_id=auth.uid() then raise exception 'invalid_target';end if;insert into public.name_reports(reporter_id,reported_id,nick_snapshot,reason) values(auth.uid(),p_user_id,v_nick,p_reason) returning id into v_id;return v_id;end $$;

create or replace function public.create_friend_challenge(p_friend_user_id uuid,p_tactic text,p_message text,p_request_id text)
returns uuid language plpgsql security definer set search_path=public as $$
declare v_home public.clubs;v_away public.clubs;v_id uuid;v_low uuid;v_high uuid;begin
  select id into v_id from public.friend_challenges where home_user_id=auth.uid() and request_id=p_request_id;if found then return v_id;end if;
  if p_tactic not in('Defensiva','Equilibrada','Ofensiva','Contra-ataque','Pressao') then raise exception 'invalid_tactic';end if;if p_message not in('good_luck','lets_play','great_match','well_played','nice_team','see_you_next') then raise exception 'unsafe_message';end if;perform public.check_social_rate('challenge',6,interval '1 hour');
  v_low=case when auth.uid()::text<p_friend_user_id::text then auth.uid() else p_friend_user_id end;v_high=case when auth.uid()::text<p_friend_user_id::text then p_friend_user_id else auth.uid() end;if not exists(select 1 from public.friendships where user_low=v_low and user_high=v_high and status='accepted') then raise exception 'friend_required';end if;if exists(select 1 from public.player_blocks where (blocker_id=auth.uid() and blocked_id=p_friend_user_id) or(blocker_id=p_friend_user_id and blocked_id=auth.uid())) then raise exception 'player_blocked';end if;
  select * into v_home from public.clubs where owner_id=auth.uid();select * into v_away from public.clubs where owner_id=p_friend_user_id;if v_home.id is null or v_away.id is null then raise exception 'club_not_found';end if;
  insert into public.friend_challenges(request_id,home_user_id,away_user_id,home_club_id,away_club_id,home_rating_snapshot,away_rating_snapshot,home_ready,home_tactic,home_message)
  values(p_request_id,auth.uid(),p_friend_user_id,v_home.id,v_away.id,v_home.rating,v_away.rating,true,p_tactic,p_message) returning id into v_id;return v_id;
end $$;

create or replace function public.prepare_friend_challenge(p_challenge_id uuid,p_accept boolean,p_tactic text,p_message text)
returns jsonb language plpgsql security definer set search_path=public as $$
declare v public.friend_challenges;v_roll integer;v_chance integer;v_hg integer;v_ag integer;begin
  if p_accept and p_tactic not in('Defensiva','Equilibrada','Ofensiva','Contra-ataque','Pressao') then raise exception 'invalid_tactic';end if;if p_accept and p_message not in('good_luck','lets_play','great_match','well_played','nice_team','see_you_next') then raise exception 'unsafe_message';end if;
  select * into v from public.friend_challenges where id=p_challenge_id and auth.uid()=away_user_id and status='invited' and expires_at>now() for update;if not found then raise exception 'challenge_not_available';end if;if not p_accept then update public.friend_challenges set status='declined',updated_at=now() where id=v.id;return jsonb_build_object('status','declined');end if;
  update public.friend_challenges set status='accepted',away_ready=true,away_tactic=p_tactic,away_message=p_message,updated_at=now() where id=v.id returning * into v;
  if v.home_ready and v.away_ready then v_chance=greatest(220,least(780,500+round((v.home_rating_snapshot-v.away_rating_snapshot)*1.3)::integer));v_roll=abs(hashtextextended(v.id::text||v.rules_version,0)%1000);if abs(v_roll-v_chance)<100 then v_hg=1;v_ag=1;elsif v_roll<v_chance then v_hg=2+abs(hashtextextended(v.id::text,1)%2);v_ag=abs(hashtextextended(v.id::text,2)%2);else v_hg=abs(hashtextextended(v.id::text,1)%2);v_ag=2+abs(hashtextextended(v.id::text,2)%2);end if;update public.friend_challenges set status='resolved',home_goals=v_hg,away_goals=v_ag,resolved_at=now(),updated_at=now() where id=v.id;return jsonb_build_object('status','resolved','home_goals',v_hg,'away_goals',v_ag,'rating_change',0,'coin_reward',0);end if;return jsonb_build_object('status','accepted');
end $$;

create or replace function public.get_my_friend_challenges()
returns table(id uuid,friend_user_id uuid,status text,my_tactic text,opponent_tactic text,my_message text,opponent_message text,home_goals smallint,away_goals smallint,created_at timestamptz,expires_at timestamptz)
language sql security definer stable set search_path=public as $$
  select c.id,case when c.home_user_id=auth.uid() then c.away_user_id else c.home_user_id end,c.status,case when c.home_user_id=auth.uid() then c.home_tactic else c.away_tactic end,
  case when c.status='resolved' then case when c.home_user_id=auth.uid() then c.away_tactic else c.home_tactic end else 'hidden' end,
  case when c.home_user_id=auth.uid() then c.home_message else c.away_message end,case when c.status='resolved' then case when c.home_user_id=auth.uid() then c.away_message else c.home_message end else null end,c.home_goals,c.away_goals,c.created_at,c.expires_at
  from public.friend_challenges c where auth.uid() in(c.home_user_id,c.away_user_id) order by c.created_at desc limit 30
$$;

revoke all on function public.ensure_social_profile(),public.touch_social_presence(boolean),public.lookup_player_by_friend_code(text),public.send_friend_request(text),public.respond_friend_request(uuid,boolean),public.block_player(uuid),public.report_player_name(uuid,text),public.create_friend_challenge(uuid,text,text,text),public.prepare_friend_challenge(uuid,boolean,text,text),public.get_my_friend_challenges() from public;
grant execute on function public.ensure_social_profile(),public.touch_social_presence(boolean),public.lookup_player_by_friend_code(text),public.send_friend_request(text),public.respond_friend_request(uuid,boolean),public.block_player(uuid),public.report_player_name(uuid,text),public.create_friend_challenge(uuid,text,text,text),public.prepare_friend_challenge(uuid,boolean,text,text),public.get_my_friend_challenges() to authenticated;

alter table public.social_profiles enable row level security;alter table public.player_presence enable row level security;alter table public.friendships enable row level security;alter table public.player_blocks enable row level security;alter table public.name_reports enable row level security;alter table public.social_rate_events enable row level security;alter table public.friend_challenges enable row level security;
drop policy if exists read_own_social_profile on public.social_profiles;create policy read_own_social_profile on public.social_profiles for select to authenticated using(user_id=auth.uid());
drop policy if exists read_own_friendships on public.friendships;create policy read_own_friendships on public.friendships for select to authenticated using(auth.uid() in(user_low,user_high));
drop policy if exists read_own_blocks on public.player_blocks;create policy read_own_blocks on public.player_blocks for select to authenticated using(blocker_id=auth.uid());
drop policy if exists read_own_reports on public.name_reports;create policy read_own_reports on public.name_reports for select to authenticated using(reporter_id=auth.uid());
revoke all on public.player_presence,public.social_rate_events,public.friend_challenges from authenticated;
revoke insert,update,delete on public.social_profiles,public.friendships,public.player_blocks,public.name_reports from authenticated;
grant select on public.social_profiles,public.friendships,public.player_blocks,public.name_reports to authenticated;

comment on table public.player_presence is 'Horario exato privado; cliente recebe apenas faixa aproximada pelas RPCs.';
comment on table public.friend_challenges is 'Amistoso assincrono sem rating, moedas ou chat livre; tatica rival fica oculta ate resolver.';



