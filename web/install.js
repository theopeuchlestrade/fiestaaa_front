// Capture the one-shot browser event before Flutter mounts. Installation is
// always initiated from Profile, never while handling an invitation.
(() => {
  const hidden = 'fiestaaa_install_hidden';
  const eligible = 'fiestaaa_install_eligible';
  const standalone = matchMedia('(display-mode: standalone)');
  let deferred;
  let busy = false;
  let dismissed = false;

  function available() {
    try {
      return !dismissed && !standalone.matches && !navigator.standalone &&
        localStorage.getItem(hidden) !== '1' && sessionStorage.getItem(eligible) === '1';
    } catch {
      return false;
    }
  }

  function dismiss() {
    dismissed = true;
    deferred = null;
    try { localStorage.setItem(hidden, '1'); } catch { /* Keep the tab preference. */ }
  }

  window.addEventListener('beforeinstallprompt', event => {
    event.preventDefault();
    deferred = event;
  });
  window.addEventListener('appinstalled', dismiss);

  window.fiestaaaInstall = {
    record() {
      try { sessionStorage.setItem(eligible, '1'); } catch { /* Optional UI. */ }
    },
    available,
    dismiss,
    async request() {
      if (!available() || busy) return 'hidden';
      if (typeof deferred?.prompt === 'function') {
        const event = deferred;
        deferred = null;
        busy = true;
        try {
          await event.prompt();
          await event.userChoice;
          dismiss();
          return 'hidden';
        } catch {
          // A stale event cannot be reused. Fall back to the browser menu.
        } finally {
          busy = false;
        }
      }
      if (/iPad|iPhone|iPod/.test(navigator.userAgent) ||
          (navigator.platform === 'MacIntel' && navigator.maxTouchPoints > 1)) return 'ios';
      if (/Android/.test(navigator.userAgent)) return 'android';
      return 'desktop';
    },
  };
})();
