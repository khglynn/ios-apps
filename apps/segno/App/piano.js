// A digital piano for the page, under the name the web has for one (Web MIDI, developer.mozilla.org/docs/Web/API/Web_MIDI_API). So a page
// that plays with a piano plugged into a computer does it here unchanged. No browser on an iPhone has this. Piano.swift puts it in ahead of
// the page's own scripts, says which pianos are there, and passes on every key.
(() => {
  if (navigator.requestMIDIAccess) return
  /** `onstatechange` and the like, beside addEventListener */
  const answers = (one, event) => {
    let now = null
    Object.defineProperty(one, 'on' + event, { get: () => now, set(next) { if (now) one.removeEventListener(event, now); now = typeof next === 'function' ? next : null; if (now) one.addEventListener(event, now) } })
    return one
  }
  const inputs = new Map(), access = answers(Object.assign(new EventTarget(), { inputs, outputs: new Map(), sysexEnabled: false }), 'statechange')
  const changed = (port) => access.dispatchEvent(Object.assign(new Event('statechange'), { port }))
  let known; const asked = new Promise((go) => { known = go })

  addEventListener('pianos', ({ detail: { here } }) => {
    for (const [id, port] of inputs) if (!here.some((piano) => piano.id === id)) { inputs.delete(id); port.state = 'disconnected'; changed(port) }
    for (const { id, name } of here) if (!inputs.has(id)) {
      const port = answers(Object.assign(new EventTarget(), { id, name, manufacturer: '', version: '', type: 'input', state: 'connected', connection: 'open' }), 'midimessage')
      inputs.set(id, port); changed(port)
    }
    known()
  })
  addEventListener('piano-keys', ({ detail: { id, keys } }) => {
    for (const key of keys) inputs.get(id)?.dispatchEvent(Object.assign(new Event('midimessage'), { data: new Uint8Array(key) }))
  })

  navigator.requestMIDIAccess = async () => { await asked; return access }
  // Nothing to ask anybody: a piano somebody plugged into their own phone is theirs to play.
  const query = navigator.permissions?.query.bind(navigator.permissions)
  if (query) navigator.permissions.query = (what) => (what?.name === 'midi' ? Promise.resolve({ state: 'granted', onchange: null }) : query(what))
  webkit.messageHandlers.kevinhg.postMessage({ piano: 'who' })
})()
