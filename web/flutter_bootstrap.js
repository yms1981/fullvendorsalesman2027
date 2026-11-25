{{flutter_js}}
{{flutter_build_config}}

_flutter.loader.load({
  onEntrypointLoaded: async function (engineInitializer) {
    const appRunner = await engineInitializer.initializeEngine();
    await appRunner.runApp();
  },
});

// Service worker propio (Flutter ya no registra uno usable para PWA).
// Nota: flutter_bootstrap.js suele cargarse con `async` → el evento `load`
// ya pudo haber ocurrido; registrar de inmediato (o en el próximo tick).
if ('serviceWorker' in navigator) {
  var registerPwaSw = function () {
    navigator.serviceWorker
      .register('pwa-sw.js')
      .then(function (reg) {
        console.log('[PWA] service worker registrado', reg.scope);
      })
      .catch(function (err) {
        console.warn('[PWA] no se pudo registrar el service worker', err);
      });
  };
  if (document.readyState === 'complete') {
    registerPwaSw();
  } else {
    window.addEventListener('load', registerPwaSw);
  }
}
