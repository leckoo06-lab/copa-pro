-- Copa Pro - recuperação de conta por código de uso único
-- Execute depois de 16-campeonato-fechamento.sql.
-- Não usa e-mail real e nunca devolve senhas ou hashes ao cliente.

create extension if not exists pgcrypto with schema extensions;

create table if not exists public.account_recovery_codes(
  user_id uuid primary key references auth.users(id) on delete cascade,
  code_hash text not null,
  created_at timestamptz not null default now(),
  used_at timestamptz
);

create table if not exists public.account_recovery_attempts(
  id bigint generated always as identity primary key,
  nick_hash text not null,
  attempted_at timestamptz not null default now()
);
create index if not exists account_recovery_attempts_recent on public.account_recovery_attempts(nick_hash,attempted_at desc);

create or replace function public.new_recovery_code()
returns text language sql volatile set search_path=public as $$
  select upper(substr(v,1,4)||'-'||substr(v,5,4)||'-'||substr(v,9,4)||'-'||substr(v,13,4))
  from (select encode(extensions.gen_random_bytes(8),'hex') v) x
$$;
revoke all on function public.new_recovery_code() from public,anon,authenticated;

create or replace function public.register_with_recovery(p_nick text,p_pass text)
returns text language plpgsql security definer set search_path=public,auth,extensions as $$
declare v_clean text:=regexp_replace(lower(p_nick),'[^a-z0-9_]','','g');v_user uuid;v_code text;
begin
  if length(v_clean)<3 or length(v_clean)>16 then raise exception 'nick_invalido';end if;
  if v_clean ~ '(^|_)(admin|moderador|moderacao|suporte|oficial|copapro|copa_pro)($|_)' then raise exception 'nick_bloqueado';end if;
  if length(coalesce(p_pass,''))<8 then raise exception 'senha_curta';end if;
  perform public.register(p_nick,p_pass);
  select id into v_user from auth.users where email=v_clean||'@copakyan.app';
  if v_user is null then raise exception 'registration_failed';end if;
  v_code=public.new_recovery_code();
  insert into public.account_recovery_codes(user_id,code_hash) values(v_user,encode(extensions.digest(v_code,'sha256'),'hex'))
  on conflict(user_id) do update set code_hash=excluded.code_hash,created_at=now(),used_at=null;
  return v_code;
end $$;

create or replace function public.reset_password_with_recovery(p_nick text,p_code text,p_new_pass text)
returns text language plpgsql security definer set search_path=public,auth,extensions as $$
declare v_clean text:=regexp_replace(lower(p_nick),'[^a-z0-9_]','','g');v_normalized text:=upper(trim(p_code));v_nick_hash text;v_user uuid;v_new_code text;
begin
  if length(coalesce(p_new_pass,''))<8 then raise exception 'senha_curta';end if;
  v_nick_hash=encode(extensions.digest(v_clean,'sha256'),'hex');
  delete from public.account_recovery_attempts where attempted_at<now()-interval '1 day';
  if (select count(*) from public.account_recovery_attempts where nick_hash=v_nick_hash and attempted_at>now()-interval '15 minutes')>=30 then raise exception 'recovery_rate_limited';end if;
  insert into public.account_recovery_attempts(nick_hash) values(v_nick_hash);
  select r.user_id into v_user from public.account_recovery_codes r join auth.users u on u.id=r.user_id
    where u.email=v_clean||'@copakyan.app' and r.used_at is null and r.code_hash=encode(extensions.digest(v_normalized,'sha256'),'hex') for update of r;
  if v_user is null then raise exception 'recovery_invalid';end if;
  update auth.users set encrypted_password=extensions.crypt(p_new_pass,extensions.gen_salt('bf')),updated_at=now(),recovery_token='' where id=v_user;
  update public.account_recovery_codes set used_at=now() where user_id=v_user;
  v_new_code=public.new_recovery_code();
  update public.account_recovery_codes set code_hash=encode(extensions.digest(v_new_code,'sha256'),'hex'),created_at=now(),used_at=null where user_id=v_user;
  return v_new_code;
end $$;

create or replace function public.rotate_my_recovery_code()
returns text language plpgsql security definer set search_path=public,auth,extensions as $$
declare v_code text;
begin
  if auth.uid() is null then raise exception 'not_authenticated';end if;
  v_code=public.new_recovery_code();
  insert into public.account_recovery_codes(user_id,code_hash) values(auth.uid(),encode(extensions.digest(v_code,'sha256'),'hex'))
  on conflict(user_id) do update set code_hash=excluded.code_hash,created_at=now(),used_at=null;
  return v_code;
end $$;

alter table public.account_recovery_codes enable row level security;
alter table public.account_recovery_attempts enable row level security;
revoke all on public.account_recovery_codes,public.account_recovery_attempts from public,anon,authenticated;
revoke all on function public.register_with_recovery(text,text),public.reset_password_with_recovery(text,text,text),public.rotate_my_recovery_code() from public;
-- O cadastro público sempre passa pelo fluxo seguro, que entrega o código de recuperação.
revoke execute on function public.register(text,text) from anon,authenticated;
grant execute on function public.register_with_recovery(text,text),public.reset_password_with_recovery(text,text,text) to anon,authenticated;
grant execute on function public.rotate_my_recovery_code() to authenticated;

comment on function public.reset_password_with_recovery(text,text,text) is 'Troca a senha com código secreto de uso único e devolve um novo código; erro não revela se o nick existe.';
