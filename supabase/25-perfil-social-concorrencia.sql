-- Copa Pro: camada 25, criacao concorrente do perfil social.
-- Execute inteiro apos 24. Nao reaplique as migracoes antigas.
-- Preserva codigos existentes, preferencias, assinatura, owner e permissoes.
begin;

do $preflight$
declare v_oid oid; v_hash text;
begin
  v_oid := to_regprocedure('public.ensure_social_profile()');
  if v_oid is null then raise exception 'missing_function: public.ensure_social_profile()'; end if;
  select md5(replace(p.prosrc,chr(13),'')) into v_hash from pg_proc p where p.oid=v_oid;
  if v_hash not in ('cf7dcac418a0569ad132c014546deb1b','2def841de4a309fac2c806512f0098c1') then
    raise exception 'definition_changed: public.ensure_social_profile(); exporte a definicao atual antes de continuar';
  end if;
end $preflight$;

CREATE OR REPLACE FUNCTION public.ensure_social_profile()
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_code text; v_user uuid := auth.uid();
begin
  if v_user is null then raise exception 'not_authenticated'; end if;
  select friend_code into v_code from public.social_profiles where user_id=v_user;
  if found then return v_code; end if;

  for v_attempt in 1..16 loop
    v_code=upper(substr(encode(extensions.gen_random_bytes(3),'hex'),1,3)||'-'||substr(encode(extensions.gen_random_bytes(3),'hex'),1,3));
    insert into public.social_profiles(user_id,friend_code) values(v_user,v_code)
      on conflict do nothing returning friend_code into v_code;
    if found then return v_code; end if;

    -- Nova consulta: enxerga o perfil confirmado pela chamada concorrente.
    -- Nao atualiza a linha existente nem altera as preferencias do jogador.
    select friend_code into v_code from public.social_profiles where user_id=v_user;
    if found then return v_code; end if;
    -- Sem perfil proprio: colisao de codigo. Tenta outro, com limite.
  end loop;
  raise exception 'friend_code_generation_failed';
end $function$;

commit;
select 'PERFIL_SOCIAL_CONCORRENCIA_OK' as status;
