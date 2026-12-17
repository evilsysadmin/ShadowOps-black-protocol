// Loaded before the engine.
(() => {
  // Cloudflare Pages refuses files over 25 MiB, so the engine ships gzipped and
  // is inflated here. The odd extension keeps servers from "helping".
  const realFetch = window.fetch.bind(window);
  window.fetch = async (input, init) => {
    const url = typeof input === 'string' ? input : input.url ?? String(input);
    if (!url.endsWith('.wasm')) return realFetch(input, init);
    const packed = await realFetch(url + '.gzbin', init);
    if (!packed.ok) return packed;
    const body = packed.body.pipeThrough(new DecompressionStream('gzip'));
    return new Response(body, { headers: { 'Content-Type': 'application/wasm' } });
  };

  // Phones: tell people to rotate, and go full screen on the first tap.
  if (!window.matchMedia('(pointer: coarse)').matches) return;
  addEventListener('DOMContentLoaded', () => {
    const note = document.createElement('div');
    note.id = 'rotate';
    note.textContent = 'Turn your phone sideways to play';
    document.body.appendChild(note);
  });
  addEventListener('touchend', () => {
    if (document.fullscreenElement) return;
    document.documentElement.requestFullscreen?.()
      .then(() => screen.orientation?.lock?.('landscape'))
      .catch(() => {});
  });
})();
