
;(function fiestaaaOffline() {
  let waiting = false;
  const status = document.createElement('aside');
  status.setAttribute('role', 'status');
  status.lang = 'fr';
  status.style.cssText = 'position:fixed;top:0;left:0;right:0;z-index:2147483647;' +
    'padding:calc(.5rem + env(safe-area-inset-top)) 1rem .5rem;background:#271f49;' +
    'color:white;text-align:center;font:1rem/1.4 system-ui;pointer-events:none';

  function updateStatus() {
    status.textContent = !navigator.onLine
      ? 'Hors connexion · Données potentiellement obsolètes. Vérifiez vos modifications après reconnexion.'
      : waiting
        ? 'Mise à jour prête · Terminez vos modifications puis fermez tous les onglets Fiestaaa.'
        : '';
    if (status.textContent) document.body.append(status);
    else status.remove();
  }
  window.addEventListener('offline', updateStatus);
  window.addEventListener('online', updateStatus);
  updateStatus();

  if (!('serviceWorker' in navigator)) return;
  navigator.serviceWorker.register('/flutter_service_worker.js', {
    scope: '/', updateViaCache: 'none',
  }).then((registration) => {
    function watch() {
      const worker = registration.installing;
      const refresh = () => {
        waiting = !!(registration.active && registration.waiting);
        updateStatus();
      };
      worker?.addEventListener('statechange', refresh);
      refresh();
    }
    registration.addEventListener('updatefound', watch);
    watch();
  }).catch(() => {
    // Registration may be blocked. Online use must still work.
  });
})();
