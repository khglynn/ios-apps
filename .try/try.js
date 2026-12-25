const door = webkit.messageHandlers.kevinhg, said = document.getElementById('said'), heard = []
document.getElementById('where').textContent = location.href
const on = (id, what) => { document.getElementById(id).onclick = what }
addEventListener('kevinhg:heard', (e) => { heard.push(e.detail); said.textContent = 'heard ' + JSON.stringify(heard) })
on('talk', () => { heard.length = 0; said.textContent = 'asked to listen'; door.postMessage({ listen: true }) })
on('stop', () => door.postMessage({ listen: false }))
on('share', () => door.postMessage({ share: 'Six to two. A little dish soap is fine.' }))
on('made', async () => {
  said.textContent = 'asked'
  const answer = await fetch('https://eachie.ai/api/iphone', { method: 'POST', body: JSON.stringify({ question: 'soap?', sessionId: 'one' }) })
  const text = await answer.text()
  said.textContent = 'came back with ' + text.split('model_response').length + ' parts'
})
door.postMessage({ ready: true })
