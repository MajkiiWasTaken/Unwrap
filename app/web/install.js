// The application is online-first. Its service worker only provides a
// generic offline landing page, not cached account data or API responses.
if ('serviceWorker' in navigator) {
  window.addEventListener('load', () => {
    navigator.serviceWorker.register('/unwrap-sw.js').catch(() => {
      // The application works online even if service workers are disabled.
    });
  });
}
