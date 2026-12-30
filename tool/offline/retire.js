'use strict';
// Emergency retirement only. Do not reload or navigate any open window.
// This worker owns no CacheStorage entries. Unregister only this root scope,
// leaving the Firebase and local-notification workers and their storage alone.
self.addEventListener('install', (event) => {
  event.waitUntil(self.skipWaiting());
});
self.addEventListener('activate', (event) => {
  event.waitUntil(self.registration.unregister());
});
