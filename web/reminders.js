(() => {
  const scope = '/firebase-cloud-messaging-push-scope';
  const state = reminderState;
  function generation() {
    try { return localStorage.getItem('fiestaaa_session_generation'); }
    catch { return null; }
  }
  let cold = location.hash.startsWith('#reminder-') ? location.hash.slice(10) : null;
  if (cold !== null) history.replaceState(history.state, '', location.pathname + location.search);
  let current;
  let alert;
  const quiet = promise => promise.catch(() => {});
  const alive = session => !!session && current === session && session.generation === generation();
  const report = (session, status) => {
    if (!alive(session)) return;
    clearTimeout(session.timer);
    if (status === 'busy') {
      session.timer = setTimeout(() => report(session, 'error'), 15000);
    }
    session.changed(status, !!session.binding);
  };

  function capability() {
    const ios = /iPhone|iPad|iPod/.test(navigator.userAgent) ||
      (navigator.platform === 'MacIntel' && navigator.maxTouchPoints > 1);
    if (ios && !navigator.standalone && !matchMedia('(display-mode: standalone)').matches) {
      return 'install';
    }
    if (!isSecureContext || !('serviceWorker' in navigator) || !window.PushManager ||
        !window.Notification || !window.indexedDB || !crypto.randomUUID) return 'unsupported';
    return Notification.permission === 'denied' ? 'denied' : 'off';
  }

  async function allowed(session, data) {
    return alive(session) && await state.edit(record =>
      record?.generation === session.generation && state.matches(record, data));
  }

  async function route(session, data) {
    if (!await allowed(session, data)) return;
    const eventId = data.destination === 'event' ? data.event_id : '';
    // A denied or deleted event falls back to the signed-in events list.
    const result = await session.verify(eventId);
    if (!result || !await allowed(session, data) || !alive(session)) return;
    session.navigate(result === 'home' ? 'home' : data.destination, eventId);
  }

  async function consume(session, nonce) {
    if (!alive(session) || !state.uuid(nonce)) return;
    const data = await state.edit((record, write) => {
      if (record?.generation !== session.generation || record.pending?.nonce !== nonce) return;
      const pending = record.pending;
      delete record.pending;
      write(record);
      if (pending.until > Date.now()) return pending.data;
    });
    if (data) await route(session, data);
  }

  navigator.serviceWorker?.addEventListener('message', event => {
    if (event.data?.type !== 'fiestaaa-reminder' ||
        event.source?.scriptURL !== location.origin + '/firebase-messaging-sw.js') return;
    if (current) quiet(consume(current, event.data.nonce));
    else cold = event.data.nonce;
  });

  async function foreground(session, data) {
    if (document.hidden || !alive(session) ||
        !await state.claim(data, session.generation) || !await allowed(session, data)) return;
    alert?.remove();
    const button = document.createElement('button');
    alert = button;
    button.textContent = navigator.language.startsWith('fr')
      ? 'Fiestaaa · Voir la nouveauté' : 'Fiestaaa · View update';
    button.style.cssText = 'position:fixed;bottom:15%;left:50%;transform:translateX(-50%);' +
      'z-index:2147483646;color:white;background:#4836ac;border:0;border-radius:1rem;' +
      'padding:1rem;font:1rem system-ui;cursor:pointer';
    button.onclick = () => { button.remove(); quiet(route(session, data)); };
    document.body.append(button);
    setTimeout(() => button.remove(), 10000);
  }

  function detach(session) {
    session?.unsubscribe?.();
    session?.stopMessages?.();
    alert?.remove();
  }

  addEventListener('storage', () => {
    if (current && !alive(current)) {
      const stale = current.generation;
      quiet(state.edit((record, write) => {
        if (record?.generation !== stale) return;
        write(null);
        quiet(closeNotifications(record.binding));
      }));
      detach(current);
      current = null;
      cold = null;
    }
  });

  async function legacySubscription() {
    const worker = await navigator.serviceWorker?.getRegistration(scope);
    if (worker?.scope !== location.origin + scope) return false;
    quiet(worker.update());
    return !!await worker.pushManager.getSubscription();
  }

  async function closeNotifications(binding) {
    const worker = await navigator.serviceWorker?.getRegistration(scope);
    if (worker?.scope !== location.origin + scope) return;
    for (const n of await worker.getNotifications()) {
      if (n.data?.web_binding === binding) n.close();
    }
  }

  async function disable(session, logout) {
    detach(session);
    const pending = session?.binding;
    if (session) {
      session.binding = null;
      session.cancelled = true;
    }
    if (logout) { current = null; cold = null; }
    const previous = await state.edit((record, write) => {
      if (!record || record.generation !== (session?.generation ?? generation())) return;
      write(null);
      return record.binding;
    });
    if (previous) quiet(closeNotifications(previous));
    if (!(previous || pending) || !session) return;
    if (session.generation !== generation()) return;
    report(session, 'busy');
    try {
      // An in-flight save must settle before its revoke. A failed refresh
      // can leave the prior installation registered as well.
      await session.inFlight;
      if (!await session.initialize()) throw new Error();
      const sdk = window.firebase_messaging;
      let fid = session.attempted || session.fid;
      if (!fid) {
        // A disabled build can still revoke an existing installation without
        // asking for permission or re-registering with Messaging.
        const mod = await import('https://www.gstatic.com/firebasejs/13.4.0/firebase-installations.js');
        fid = await mod.getId(mod.getInstallations());
      }
      if (session.generation !== generation()) return;
      let status = await session.send(fid, '', '');
      if (session.generation !== generation()) return;
      if (session.fid && session.fid !== fid) {
        if (await session.send(session.fid, '', '') !== 'ok') status = 'error';
      }
      if (session.generation !== generation()) return;
      await sdk.unregister(sdk.getMessaging());
      if (status !== 'ok') throw new Error();
      session.fid = session.attempted = null;
      report(session, session.enabled ? capability() : 'hidden');
    } catch {
      // The local binding is already gone. Leave an explicit retry affordance.
      session.binding = previous || pending;
      report(session, 'revokeError');
    }
  }

  async function register(session) {
    if (!alive(session)) return;
    session.cancelled = false;
    report(session, 'busy');
    try {
      if (!session.vapid || !await session.initialize()) throw new Error();
      if (!alive(session) || session.cancelled) return;
      const sdk = window.firebase_messaging;
      const messaging = sdk.getMessaging();
      const registration = await navigator.serviceWorker.register('/firebase-messaging-sw.js',
        { scope, updateViaCache: 'none' });
      if (!alive(session)) return;
      const owner = session.owner;
      const binding = await state.edit((record, write) => {
        if (!alive(session) || session.cancelled) return;
        if (record?.owner === owner && record.generation === session.generation) return record.binding;
        const id = crypto.randomUUID();
        write({ owner, generation: session.generation, binding: id, active: false, seen: [] });
        return id;
      });
      if (!binding || !alive(session) || session.cancelled) return;
      session.binding = binding;
      const valid = () => alive(session) && session.binding === binding && !session.cancelled;
      detach(session);
      session.stopMessages = sdk.onMessage(messaging,
        payload => quiet(foreground(session, payload.data)));
      let queue = Promise.resolve();
      const save = async fid => {
        if (!valid() || !fid) return;
        const exp = Number(await session.verify(''));
        if (!valid() || !(exp > Date.now() / 1000)) throw new Error();
        const previous = session.fid;
        if (!await state.edit(record => record?.binding === binding) || !valid()) return;
        session.attempted = fid;
        session.inFlight = session.send(fid, previous === fid ? '' : previous || '', binding);
        const status = await session.inFlight;
        if (!valid()) return;
        const stored = await state.edit((record, write) => {
          if (record?.binding !== binding || !valid()) return false;
          write({ ...record, exp, active: status === 'ok' });
          return true;
        });
        if (!stored || !valid()) return;
        if (status === 'ok') session.fid = fid;
        report(session, status === 'ok' ? 'active' : status);
      };
      session.unsubscribe = sdk.onRegistered(messaging, {
        next(fid) {
          queue = queue.then(() => save(fid)).catch(() => { if (valid()) report(session, 'error'); });
        },
        error() { if (valid()) report(session, 'error'); },
      });
      await sdk.register(messaging, { vapidKey: session.vapid, serviceWorkerRegistration: registration });
    } catch { if (alive(session)) report(session, 'error'); }
  }

  async function bind(publicId, enabled, vapid, initialize, verify, send, changed, navigate) {
    const gen = generation();
    if (!gen || !publicId) return;
    detach(current);
    const session = { generation: gen, enabled, vapid, initialize, verify, send, changed, navigate };
    current = session;
    try {
      const support = capability();
      if (support === 'install' || support === 'unsupported') {
        return report(session, enabled ? support : 'hidden');
      }
      const digest = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(gen + publicId));
      session.owner = Array.from(new Uint8Array(digest)).join('.');
      const record = await state.edit((saved, write) => {
        if (!alive(session) || !saved) return;
        if (saved.generation === gen && saved.owner === session.owner) return saved;
        write(null);
        quiet(closeNotifications(saved.binding));
      });
      if (!alive(session)) return;
      const nonce = cold;
      cold = null;
      if (!record) {
        if (await legacySubscription() && alive(session)) {
          session.binding = 'legacy';
          return report(session, 'legacy');
        }
        return report(session, enabled ? support : 'hidden');
      }
      session.binding = record.binding;
      if (nonce) quiet(consume(session, nonce));
      if (Notification.permission !== 'granted') return disable(session, false);
      if (!record.active) return report(session, 'error');
      if (!enabled) {
        report(session, 'existing');
        // Rollback disables enrollment, not receipt for existing subscribers.
        if (await session.initialize() && alive(session) && session.binding) {
          const sdk = window.firebase_messaging;
          session.stopMessages = sdk.onMessage(sdk.getMessaging(),
            payload => quiet(foreground(session, payload.data)));
        }
        return;
      }
      await register(session);
    } catch {
      report(session, session.binding || enabled ? 'error' : 'hidden');
    }
  }

  window.fiestaaaReminders = {
    bind,
    async enable() {
      const session = current;
      if (!session?.enabled || !alive(session)) return;
      try {
        // This is the only permission request. Invoke it synchronously in the
        // user gesture before awaiting SDK loads or a network round trip.
        const permission = Notification.permission === 'default'
          ? await Notification.requestPermission() : Notification.permission;
        if (permission !== 'granted') return report(session, capability());
        await register(session);
      } catch { report(session, 'error'); }
    },
    disable: () => disable(current, false),
    logout: () => disable(current, true),
  };
})();
