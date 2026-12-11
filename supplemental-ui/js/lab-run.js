// The theme's Run button types into the active tab's terminal through its DOM, which the browser
// refuses for the Workstation tab: it is another route, so another origin. Post the block to the
// workstation's own page instead (run.html in deploy/lab/workstation.yaml) and show the Workstation tab.
document.addEventListener('click', (e) => {
  const button = e.target.closest('.paste-button')
  const frame = button && parent.document.querySelector('iframe.main-content[title="Workstation"]')
  if (!frame) return // outside Showroom: the theme's own handler reports "Not executed!"
  e.stopImmediatePropagation()
  if (button.classList.contains('clicked')) return
  const tab = [...parent.document.querySelectorAll('.app-split-right__tabs [role=tab]')]
    .find((t) => t.textContent.trim() === 'Workstation')
  if (!frame.closest('.tabcontent.active')) tab?.click()
  frame.focus()
  const text = button.closest('.listingblock').querySelector('code').innerText.replace(/ +$/gm, '')
  frame.contentWindow.postMessage({ type: 'run', text }, new URL(frame.src).origin)
  button.classList.add('clicked') // shows the theme's "Executed!" toast, and ignores a double click
  setTimeout(() => button.classList.remove('clicked'), 1000)
}, true)
