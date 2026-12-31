// Shared by the page and the messaging worker. A read/write transaction
// serializes claims across multiple tabs and foreground/background changes.
// Never persist the FID or authentication material here.
const reminderState = (() => {
  const uuid = value => typeof value === 'string' &&
    /^[a-f0-9]{8}-[a-f0-9]{4}-4[a-f0-9]{3}-[89ab][a-f0-9]{3}-[a-f0-9]{12}$/i.test(value);
  function valid(data) {
    if (!data || data.version !== '1' || !uuid(data.notification_id) ||
        !uuid(data.web_binding)) return false;
    const event = data.destination === 'event';
    const fields = ['version', 'notification_id', 'web_binding', 'destination'];
    if (event) fields.push('event_id');
    if (!Object.keys(data).every(key => fields.includes(key))) return false;
    if (!event) return ['home', 'friends'].includes(data.destination);
    return typeof data.event_id === 'string' && /^[1-9][0-9]{0,15}$/.test(data.event_id) &&
      Number.isSafeInteger(Number(data.event_id));
  }

  function edit(change) {
    return new Promise((resolve, reject) => {
      const open = indexedDB.open('fiestaaa-reminders', 1);
      open.onerror = open.onblocked = () => reject(new Error('Storage unavailable'));
      open.onupgradeneeded = () => open.result.createObjectStore('session');
      open.onsuccess = () => {
        const db = open.result;
        const tx = db.transaction('session', 'readwrite');
        const store = tx.objectStore('session');
        const read = store.get('current');
        let result;
        read.onsuccess = () => {
          const current = read.result;
          result = change(current, next => next ? store.put(next, 'current') : store.delete('current'));
        };
        tx.oncomplete = () => { db.close(); resolve(result); };
        tx.onabort = () => { db.close(); reject(new Error('State change failed')); };
      };
    });
  }

  function matches(state, data) {
    return valid(data) && state?.active && state.binding === data.web_binding &&
      state.exp > Date.now() / 1000;
  }
  function claim(data, generation) {
    return edit((state, write) => {
      if (!matches(state, data) || (generation && state.generation !== generation) ||
          state.seen.includes(data.notification_id)) return false;
      state.seen = [...state.seen.slice(-127), data.notification_id];
      write(state);
      return true;
    });
  }
  return { edit, claim, matches, valid, uuid };
})();
