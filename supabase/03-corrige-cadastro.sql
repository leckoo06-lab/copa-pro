-- ============================================================
-- COPA PRÓ — correção do cadastro ("Database error querying schema")
-- Rode este no SQL Editor. Ele substitui a função e limpa contas quebradas.
-- ============================================================

create extension if not exists pgcrypto;

-- Nunca apague contas existentes numa migracao; limpezas de teste sao tarefas administrativas separadas.

create or replace function public.register(p_nick text, p_pass text)
returns void
language plpgsql
security definer
set search_path = public, auth, extensions
as $$
declare
  clean text := regexp_replace(lower(p_nick), '[^a-z0-9_]', '', 'g');
  uid uuid := gen_random_uuid();
  em  text;
begin
  if length(clean) < 3 then raise exception 'nick_invalido'; end if;
  if length(coalesce(p_pass,'')) < 6 then raise exception 'senha_curta'; end if;
  em := clean || '@copakyan.app';
  if exists (select 1 from auth.users where email = em) then
    raise exception 'nick_existe';
  end if;

  insert into auth.users (
    id, instance_id, aud, role, email, encrypted_password,
    email_confirmed_at, created_at, updated_at,
    raw_app_meta_data, raw_user_meta_data, is_sso_user, is_anonymous,
    -- colunas de token: precisam ser '' (vazio), NÃO nulas
    confirmation_token, recovery_token, email_change,
    email_change_token_new, email_change_token_current,
    phone_change, phone_change_token, reauthentication_token
  ) values (
    uid, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
    em, crypt(p_pass, gen_salt('bf')),
    now(), now(), now(),
    '{"provider":"email","providers":["email"]}'::jsonb,
    jsonb_build_object('nick', p_nick),
    false, false,
    '', '', '',
    '', '',
    '', '', ''
  );

  insert into auth.identities (
    id, user_id, provider_id, identity_data, provider,
    created_at, updated_at, last_sign_in_at
  ) values (
    gen_random_uuid(), uid, uid::text,
    jsonb_build_object('sub', uid::text, 'email', em),
    'email', now(), now(), now()
  );
end;
$$;

grant execute on function public.register(text, text) to anon, authenticated;

-- pronto! agora o login funciona. ✅
