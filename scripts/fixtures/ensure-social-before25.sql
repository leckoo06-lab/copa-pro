CREATE OR REPLACE FUNCTION public.ensure_social_profile()
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_code text;begin
  select friend_code into v_code from public.social_profiles where user_id=auth.uid();if found then return v_code;end if;
  loop v_code=upper(substr(encode(extensions.gen_random_bytes(3),'hex'),1,3)||'-'||substr(encode(extensions.gen_random_bytes(3),'hex'),1,3));begin insert into public.social_profiles(user_id,friend_code) values(auth.uid(),v_code);return v_code;exception when unique_violation then end;end loop;
end $function$;
