(function (global) {
  'use strict';
  const SITE_KEY = '0x4AAAAAAEkrfbGju33XCCi-'; // Public widget key, never the secret.
  let loading;
  function load() {
    if (global.turnstile) return Promise.resolve(global.turnstile);
    if (loading) return loading;
    loading = new Promise((resolve, reject) => {
      const script = document.createElement('script');
      let settled = false;
      const finish = error => {
        if (settled) return; settled = true; clearTimeout(timer);
        if (error) { script.remove(); loading = null; reject(error); }
        else resolve(global.turnstile);
      };
      const timer = setTimeout(() => finish(new Error('verification_unavailable')), 15000);
      script.src = 'https://challenges.cloudflare.com/turnstile/v0/api.js?render=explicit';
      script.async = true;
      script.onload = () => finish(global.turnstile ? null : new Error('verification_unavailable'));
      script.onerror = () => finish(new Error('verification_unavailable'));
      document.head.append(script);
    });
    return loading;
  }
  function mount(container, action, report) {
    let token = '', id, api, disposed = false;
    const observer = new MutationObserver(() => { if (!container.isConnected) dispose(); });
    observer.observe(document.body, {childList: true, subtree: true});
    function dispose() {
      if (disposed) return; disposed = true; token = ''; observer.disconnect();
      if (id !== undefined) { try { api.remove(id); } catch {} }
    }
    const clear = message => { token = ''; if (!disposed && container.isConnected) report(message); };
    load().then(value => {
      if (disposed || !container.isConnected) return;
      api = value;
      id = api.render(container, {sitekey: SITE_KEY, action, theme: 'auto', size: 'flexible',
        callback: value => { if (!disposed) { token = value; report(''); } },
        'expired-callback': () => clear('A verificação expirou. Confirme novamente.'),
        'timeout-callback': () => clear('Confirme a verificação novamente.'),
        'error-callback': () => { clear('Não foi possível carregar a verificação. Confira a conexão e recarregue a página.'); return true; }
      });
    }).catch(() => clear('Não foi possível carregar a verificação. Confira a conexão e recarregue a página.'));
    return {
      take() {
        if (!token || disposed || !container.isConnected) throw new Error('verification_required');
        const value = token; token = ''; return value;
      },
      reset() { token = ''; if (!disposed && id !== undefined) { try { api.reset(id); } catch {} } },
      dispose
    };
  }
  function normalizeRecoveryCode(value) {
    if (typeof value !== 'string') return null;
    const text = value.trim();
    if (!/^(?:[a-f0-9]{16}|[a-f0-9]{4}(?:-[a-f0-9]{4}){3})$/i.test(text)) return null;
    return text.replace(/-/g, '').toUpperCase().match(/.{4}/g).join('-');
  }
  async function submit(url, key, widget, payload) {
    if (payload.action === 'recover') {
      const code = normalizeRecoveryCode(payload.code);
      if (!code) throw new Error('invalid_recovery_format');
      payload = {...payload, code};
    }
    const token = widget?.take();
    if (!token) throw new Error('verification_required');
    try {
      const response = await fetch(`${url}/functions/v1/account-access`, {
        method: 'POST', headers: {'Content-Type': 'application/json', apikey: key},
        body: JSON.stringify({...payload, token}), signal: AbortSignal.timeout(45000), cache: 'no-store'
      });
      const data = await response.json();
      if (!response.ok) throw new Error(data.error || 'temporarily_unavailable');
      if (typeof data.recoveryCode !== 'string' || !/^[A-F0-9]{4}(?:-[A-F0-9]{4}){3}$/.test(data.recoveryCode))
        throw new Error('temporarily_unavailable');
      return data.recoveryCode;
    } finally { widget.reset(); }
  }
  function message(error) {
    return ({verification_required: 'Confirme a verificação de segurança antes de continuar.',
      verification_failed: 'A verificação expirou ou falhou. Confirme novamente.',
      rate_limited: 'Muitas tentativas. Aguarde 15 minutos e tente novamente.',
      nick_exists: 'Esse nick já existe. Escolha outro ou toque em Entrar.',
      nick_blocked: 'Esse nick parece uma conta oficial. Escolha outro apelido.',
      recovery_invalid: 'Nick ou código inválido.',
      invalid_recovery_format: 'Informe os 16 caracteres do código, com ou sem hífens.',
      invalid_request: 'Confira os campos. A senha deve ter de 8 a 40 caracteres e até 72 bytes.',
      registration_failed: 'Não foi possível criar a conta. Confira os dados e tente novamente.'})[error?.message]
      || 'Não foi possível confirmar a operação. Se criou uma conta, tente entrar; se recuperou, tente a nova senha. Não repita automaticamente.';
  }
  global.CopaProTurnstile = {mount, submit, message, normalizeRecoveryCode};
})(window);
