-- ============================================================
-- COPA PRÓ v2.1 — identidade visual e progressão do clube
-- Execute depois de 04-clubes-elenco-v2.sql.
-- ============================================================

alter table public.clubs add column if not exists accent_color text not null default '#ffffff';
alter table public.clubs add column if not exists crest_shape text not null default 'classic';
alter table public.clubs add column if not exists crest_pattern text not null default 'halves';
alter table public.clubs add column if not exists crest_emblem text not null default 'ball';
alter table public.clubs add column if not exists kit_pattern text not null default 'solid';
alter table public.clubs add column if not exists tactic text not null default 'Equilibrada';
alter table public.clubs add column if not exists training_tokens int not null default 3;

create or replace function public.update_club_style(
  p_name text,
  p_short text,
  p_primary text,
  p_secondary text,
  p_accent text,
  p_shape text,
  p_pattern text,
  p_emblem text,
  p_kit text
)
returns public.clubs
language plpgsql
security definer
set search_path=public
as $$
declare
  me uuid := auth.uid();
  c public.clubs;
begin
  if me is null then raise exception 'not_authenticated'; end if;
  p_name := trim(p_name);
  p_short := upper(trim(p_short));
  if char_length(p_name) not between 3 and 24 then raise exception 'invalid_club_name'; end if;
  if p_short !~ '^[A-Z0-9]{2,4}$' then raise exception 'invalid_short_name'; end if;
  if p_primary !~ '^#[0-9A-Fa-f]{6}$' or p_secondary !~ '^#[0-9A-Fa-f]{6}$' or p_accent !~ '^#[0-9A-Fa-f]{6}$' then raise exception 'invalid_color'; end if;
  if p_shape not in ('classic','round','diamond','circle') then raise exception 'invalid_shape'; end if;
  if p_pattern not in ('solid','halves','vert','horz','diag','sash','cross','checker') then raise exception 'invalid_pattern'; end if;
  if p_emblem not in ('none','ball','star','crown','lightning','flame','heart','paw','diamond','ring') then raise exception 'invalid_emblem'; end if;
  if p_kit not in ('solid','stripes','hoops','sash') then raise exception 'invalid_kit'; end if;

  update public.clubs
     set name=p_name,short_name=p_short,primary_color=p_primary,secondary_color=p_secondary,
         accent_color=p_accent,crest_shape=p_shape,crest_pattern=p_pattern,
         crest_emblem=p_emblem,kit_pattern=p_kit,updated_at=now()
   where owner_id=me returning * into c;
  if c.id is null then raise exception 'club_missing'; end if;

  update public.profiles set team=jsonb_build_object(
    'name',c.name,'short',c.short_name,'primary',c.primary_color,'secondary',c.secondary_color,
    'accent',c.accent_color,'shape',c.crest_shape,'pattern',c.crest_pattern,'emblem',c.crest_emblem,'kit',c.kit_pattern
  ) where id=me;
  return c;
end;
$$;

grant execute on function public.update_club_style(text,text,text,text,text,text,text,text,text) to authenticated;

create or replace function public.update_club_tactic(p_tactic text)
returns public.clubs
language plpgsql
security definer
set search_path=public
as $$
declare c public.clubs;
begin
  if auth.uid() is null then raise exception 'not_authenticated'; end if;
  if p_tactic not in ('Defensiva','Equilibrada','Ofensiva') then raise exception 'invalid_tactic'; end if;
  update public.clubs set tactic=p_tactic,updated_at=now() where owner_id=auth.uid() returning * into c;
  if c.id is null then raise exception 'club_missing'; end if;
  return c;
end;
$$;

grant execute on function public.update_club_tactic(text) to authenticated;

-- pronto: o Estúdio do Clube sincroniza a identidade visual. ✅
