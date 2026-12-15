-- Rodar APENAS apos a camada 21, preferencialmente em staging e sem trafego.
-- Teste transacional: nao cria contas e reverte todas as alteracoes ao terminar.
begin;
select pg_advisory_xact_lock(20260902,1);
select pg_advisory_xact_lock(20260902,2);
delete from public.account_access_windows;
do $$
declare v_count integer;
begin
  if has_function_privilege('anon','public.consume_account_access_attempt(text,text)','EXECUTE')
    or has_function_privilege('authenticated','public.consume_account_access_attempt(text,text)','EXECUTE') then
    raise exception 'FAIL: limiter exposto a clientes';
  end if;
  for i in 1..5 loop
    if not public.consume_account_access_attempt('recover','qa_turnstile') then
      raise exception 'FAIL: bloqueou antes da quinta tentativa';
    end if;
  end loop;
  if public.consume_account_access_attempt('recover','qa_turnstile') then
    raise exception 'FAIL: sexta tentativa passou';
  end if;
  -- Erro posterior tratado numa subtransacao nao desfaz a contagem anterior.
  begin raise exception 'simulated_recovery_invalid'; exception when others then null; end;
  select attempts into v_count from public.account_access_windows where bucket='recover:global';
  if v_count <> 6 then raise exception 'FAIL: contagem perdida'; end if;
  if not public.consume_account_access_attempt('register','qa_turnstile') then
    raise exception 'FAIL: acoes nao independentes';
  end if;
  update public.account_access_windows set opened_at=now()-interval '16 minutes' where bucket like 'recover:%';
  if not public.consume_account_access_attempt('recover','qa_turnstile') then
    raise exception 'FAIL: janela nao renovou';
  end if;
  update public.account_access_windows set attempts=300 where bucket='recover:global';
  if public.consume_account_access_attempt('recover','qa_other') then
    raise exception 'FAIL: teto global ignorado';
  end if;
end $$;
rollback;
select 'TURNSTILE_LIMITER_TEST_OK_ROLLED_BACK' as status;
