// The front page. It stands without this script: only comforts here.
// Addresses of before, when the account was the front page.
const SPACE = ['sources', 'profils', 'reprendre', 'historique', 'appareils', 'compte', 'groupes']
if (SPACE.includes(location.hash.slice(1).split('/')[0])) location.replace(`/espace${location.hash}`)

else if (location.search) history.replaceState(null, '', `/${location.hash}`)

// The addresses to type are those of this site.
for (const place of document.querySelectorAll('[data-address]')) place.textContent = location[place.dataset.address]

// A drawing out of sight does not move.
const seen = new IntersectionObserver((entries) => {
  for (const { target, isIntersecting } of entries) target.classList.toggle('still', !isIntersecting)
})
document.querySelectorAll('.scene').forEach((scene) => seen.observe(scene))

for (const card of document.querySelectorAll('[data-system]')) {
  fetch(`/versions/${card.dataset.system}.json`)
    .then((response) => (response.ok ? response.json() : null))
    .then((sheet) => {
      if (!sheet) return
      const { version, size } = JSON.parse(sheet.payload)
      card.querySelector('.version').textContent = `Version ${version}, ${Math.round(size / 1e6)} Mo`
    })
    .catch(() => {})
}
