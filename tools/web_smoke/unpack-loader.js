// Black Protocol: index.wasm and index.pck travel gzipped under their own names
// (tools/web_smoke/pack-web.mjs). The private host serves them as they are, so
// they are unpacked here, as they arrive, before the engine reads them. A file
// that arrives already plain goes through untouched.
(function () {
  if (!window.fetch || !window.DecompressionStream) return;
  var real = window.fetch.bind(window);
  function unpack(response) {
    if (!response.ok || !response.body) return response;
    var reader = response.body.getReader();
    var head = [];
    var held = 0;
    // The two bytes that say "gzip" may arrive in separate pieces.
    function peek() {
      return reader.read().then(function (part) {
        if (part.done) return;
        head.push(part.value);
        held += part.value.length;
        if (held < 2) return peek();
      });
    }
    return peek().then(function () {
      var start = [];
      head.forEach(function (chunk) {
        for (var i = 0; i < chunk.length && start.length < 2; i++) start.push(chunk[i]);
      });
      var body = new ReadableStream({
        pull: function (controller) {
          if (head.length) return controller.enqueue(head.shift());
          return reader.read().then(function (part) {
            if (part.done) controller.close();
            else controller.enqueue(part.value);
          });
        },
        cancel: function (reason) { return reader.cancel(reason); }
      });
      if (start[0] === 0x1f && start[1] === 0x8b) body = body.pipeThrough(new DecompressionStream('gzip'));
      // The engine compiles wasm as it streams, which needs the type kept.
      return new Response(body, {status: response.status,
        headers: {'Content-Type': response.headers.get('Content-Type') || 'application/octet-stream'}});
    });
  }
  window.fetch = function (input, init) {
    var url = String((input && input.url) || input);
    var answer = real(input, init);
    return /index\.(wasm|pck)(\?|#|$)/.test(url) ? answer.then(unpack) : answer;
  };
})();
