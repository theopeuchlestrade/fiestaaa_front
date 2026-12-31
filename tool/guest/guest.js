(() => {
  'use strict';
  let token = location.hash.slice(1);
  // No network access, analytics or rendering of private data before cleanup.
  history.replaceState(null, '', '/i');
  const uuid = /^[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}$/i;
  const copy = {
    invite: ['Invitation privée', 'Private invitation'],
    question: ['Tu seras là ?', 'Will you be there?'],
    yes: ['Oui', 'Yes'], no: ['Non', 'No'],
    name: ['Prénom ou pseudo', 'First name or nickname'],
    privacy: ['Seule la personne qui organise verra ton nom et ta réponse. Aucun compte nécessaire.', 'Only the organizer will see your name and reply. No account needed.'],
    lost: ['Déjà répondu dans un autre onglet ou avant de recharger ? Contacte la personne qui organise pour éviter un doublon.', 'Already replied in another tab or before reloading? Contact the organizer to avoid a duplicate.'],
    incomplete: ['Lien incomplet. Rouvre le lien original dans ton navigateur, ou demande un nouveau lien.', 'Incomplete link. Reopen the original link in your browser or ask for a new one.'],
    unavailable: ['Ce lien est invalide, expiré ou désactivé. Contacte la personne qui organise.', 'This link is invalid, expired or disabled. Contact the organizer.'],
    full: ['Plus de place pour cette réponse. Réessaie plus tard ou contacte la personne qui organise.', 'There is no room for this reply. Try later or contact the organizer.'],
    closed: ['Impossible de modifier cette réponse. Contacte la personne qui organise.', 'This reply can no longer be changed. Contact the organizer.'],
    invalid: ['Indique un nom de 1 à 60 caractères et choisis oui ou non.', 'Enter a name of 1–60 characters and choose yes or no.'],
    wait: ['Trop de tentatives. Patiente avant de réessayer.', 'Too many attempts. Wait before retrying.'],
    failed: ['Envoi non confirmé. Réessaie ici sans recharger la page.', 'Submission unconfirmed. Retry here without reloading.'],
    offline: ['Invitation inaccessible pour le moment. Vérifie ta connexion.', 'Invitation unavailable right now. Check your connection.'],
    loading: ['Ouverture de l’invitation…', 'Opening invitation…'],
    sending: ['Envoi en cours…', 'Sending…'],
    send: ['Envoyer ma réponse', 'Send my reply'],
    sent: ['Réponse enregistrée. Tu peux la corriger une fois dans cet onglet, avant sa validation. Ne recharge pas la page.', 'Reply saved. You can edit it once in this tab before review. Do not reload the page.'],
    edit: ['Corriger ma réponse', 'Edit my reply'],
    save: ['Enregistrer la correction', 'Save changes'],
    corrected: ['Correction enregistrée. Merci !', 'Changes saved. Thank you!'],
    retry: ['Réessayer', 'Retry'],
  };

  document.addEventListener('DOMContentLoaded', () => {
    const byId = id => document.getElementById(id);
    const form = document.querySelector('form');
    const api = document.querySelector('meta[name=api]').content;
    let en = navigator.language.toLowerCase().startsWith('en');
    let preview, pending, receipt, controller;
    let status = 'loading';
    const text = key => copy[key][en ? 1 : 0];
    const language = byId('language');

    function render() {
      const locale = en ? 'en' : 'fr';
      document.documentElement.lang = locale;
      language.lang = en ? 'fr' : 'en';
      language.textContent = en ? 'Français' : 'English';
      for (const element of document.querySelectorAll('[data-text]')) {
        element.textContent = text(element.dataset.text);
      }
      if (preview) {
        byId('label').textContent = preview.label;
        const date = byId('date');
        date.dateTime = preview.date;
        date.textContent = new Intl.DateTimeFormat(locale, {
          dateStyle: 'full', timeZone: 'UTC',
        }).format(new Date(preview.date));
        date.hidden = false;
      }
      byId('submit').textContent = text(receipt ? 'save' : 'send');
      byId('status').textContent = status ? text(status) : '';
      byId('edit').hidden = status !== 'sent';
      byId('retry').hidden = !['failed', 'wait', 'offline'].includes(status);
      form.hidden = !preview || ['sent', 'corrected', 'closed', 'unavailable'].includes(status);
      byId('fields').disabled = !!pending;
    }

    language.onclick = () => { en = !en; render(); };

    function finish(reason) {
      status = reason;
      if (!['failed', 'wait', 'offline'].includes(reason)) pending = null;
      if (['corrected', 'closed', 'unavailable', 'incomplete'].includes(reason)) {
        token = receipt = preview = null;
        form.reset();
        byId('label').textContent = 'Fiestaaa';
        byId('date').hidden = true;
        byId('date').textContent = '';
        byId('date').removeAttribute('datetime');
      }
      render();
      if (status) byId('status').focus();
    }

    async function send() {
      if (!pending || controller) return;
      const { operation, body } = pending;
      const active = controller = new AbortController();
      const timer = setTimeout(() => active.abort(), 15000);
      status = operation === 'preview' ? 'loading' : 'sending';
      render();
      try {
        const response = await fetch(api + '/group/' + operation, {
          method: 'POST', credentials: 'omit', cache: 'no-store', redirect: 'error',
          referrerPolicy: 'no-referrer', signal: active.signal,
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify(body),
        });
        const data = response.status === 204 ? null : await response.json().catch(() => null);
        if (!pending || controller !== active) return;
        if (response.status === 429) return finish('wait');
        if ([401, 403, 404, 410].includes(response.status)) return finish('unavailable');
        if (response.status === 409) return finish(data?.error === 'group_full' ? 'full' : 'closed');
        if (response.status === 400) return finish(preview ? 'invalid' : 'unavailable');
        if (operation === 'preview' && response.status === 200 &&
            typeof data?.label === 'string' && /^\d{4}-\d{2}-\d{2}$/.test(data.date) &&
            Number.isFinite(Date.parse(data.date))) {
          preview = { label: data.label, date: data.date };
          return finish('');
        }
        if (operation === 'respond' && [200, 201].includes(response.status) &&
            uuid.test(data?.response_id) && typeof data.correction_token === 'string' && data.correction_token) {
          receipt = { response_id: data.response_id, correction_token: data.correction_token };
          return finish('sent');
        }
        if (operation === 'correct' && response.status === 204) return finish('corrected');
        finish(preview ? 'failed' : 'offline');
      } catch {
        if (pending && controller === active) finish(preview ? 'failed' : 'offline');
      } finally {
        clearTimeout(timer);
        if (controller === active) controller = null;
      }
    }

    byId('retry').onclick = send;
    byId('edit').onclick = () => { finish(''); form.elements.answer[0].focus(); };
    form.onsubmit = event => {
      event.preventDefault();
      if (!preview || pending || !token) return;
      const name = byId('name').value.trim();
      const answer = form.elements.answer.value;
      if (!name || [...name].length > 60 || !answer) return finish('invalid');
      if (!crypto.randomUUID) return finish('unavailable');
      pending = {
        operation: receipt ? 'correct' : 'respond',
        body: { token, name, attending: answer === 'yes', ...(receipt ?? { request_id: crypto.randomUUID() }) },
      };
      send();
    };
    function reset() {
      controller?.abort();
      controller = null;
      finish('incomplete');
    }
    function openInvitation() {
      if (!uuid.test(token)) return finish('incomplete');
      pending = { operation: 'preview', body: { token } };
      send();
    }
    addEventListener('pagehide', reset);
    addEventListener('hashchange', () => {
      const next = location.hash.slice(1);
      history.replaceState(null, '', '/i');
      reset();
      token = next;
      openInvitation();
    });
    openInvitation();
  });
})();
