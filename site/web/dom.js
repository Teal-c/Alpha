/** h('button.main', { onclick }, 'Texte') */
export function h(tag, props = {}, ...children) {
  const [name, ...classes] = tag.split('.')
  const element = document.createElement(name)
  if (classes.length) element.className = classes.join(' ')
  for (const [key, value] of Object.entries(props)) {
    if (value === undefined || value === null || value === false) continue
    if (key.startsWith('on')) element.addEventListener(key.slice(2), value)
    else if (key in element && key !== 'list' && key !== 'form') element[key] = value
    else element.setAttribute(key, value === true ? '' : value)
  }
  element.append(...children.flat().filter((child) => child !== null && child !== undefined && child !== false))
  return element
}

const PATHS = {
  sources: 'M4 6h16v10H4zM9 20h6M12 16v4',
  resume: 'M4 12a8 8 0 1 0 2.500-5.800M4 4v4h4M12 8v4l3 2',
  profiles: 'M9 11a3.500 3.500 0 1 0 0-7 3.500 3.500 0 0 0 0 7zM2.500 20c.7-3.700 3.200-5.500 6.500-5.500s5.800 1.800 6.500 5.500M16 4.400a3.500 3.500 0 0 1 0 6.200M18 14.900c1.900.8 3.100 2.500 3.500 5.100',
  open: 'M9 5l7 7-7 7',
  back: 'M15 5l-7 7 7 7',
  history: 'M5 4h14v16H5zM9 9h6M9 13h6M9 17h3',
  devices: 'M3 5h13v9H3zM7 18h5M18 9h3v10h-5v-3',
  account: 'M12 12a4 4 0 1 0 0-8 4 4 0 0 0 0 8zM4 20c1-4 4-6 8-6s7 2 8 6',
  plus: 'M12 5v14M5 12h14',
  admin: 'M12 3l7 3v5c0 4.500-2.800 8-7 10-4.200-2-7-5.500-7-10V6zM9 12l2 2 4-4',
}

export function icon(name) {
  const svg = document.createElementNS('http://www.w3.org/2000/svg', 'svg')
  svg.setAttribute('viewBox', '0 0 24 24')
  svg.setAttribute('class', 'icon')
  svg.setAttribute('aria-hidden', 'true')
  const path = document.createElementNS('http://www.w3.org/2000/svg', 'path')
  path.setAttribute('d', PATHS[name])
  svg.append(path)
  return svg
}

let timer
export function notice(text) {
  const box = document.getElementById('notice')
  box.textContent = text
  box.classList.add('shown')
  clearTimeout(timer)
  timer = setTimeout(() => box.classList.remove('shown'), 4000)
}

export function field(label, props, hint) {
  const input = h('input', { autocomplete: 'off', spellcheck: false, ...props })
  const box = h('label.field', {}, h('span', {}, label), input, hint && h('small', {}, hint))
  return { box, input }
}

/** One choice in a list. [choices] is [[value, label], ...]. */
export function selectField(label, choices, props) {
  const input = h('select', props, choices.map(([value, text]) => h('option', { value }, text)))
  return { box: h('label.field', {}, h('span', {}, label), input), input }
}

export function passwordField(label, props, hint) {
  const { box, input } = field(label, { type: 'password', ...props }, hint)
  const button = h('button.show', {
    type: 'button',
    onclick: () => {
      const hidden = input.type === 'password'
      input.type = hidden ? 'text' : 'password'
      button.textContent = hidden ? 'Masquer' : 'Afficher'
    },
  }, 'Afficher')
  const line = h('div.secret', {})
  input.replaceWith(line)
  line.append(input, button)
  return { box, input }
}

/** A form that says what goes on and what went wrong. */
export function form({ fields, action, busy, submit, cancel, danger }) {
  const error = h('p.error', { role: 'alert', hidden: true })
  const button = h(danger ? 'button.main.danger' : 'button.main', { type: 'submit' }, action)
  return h('form', {
    onsubmit: async (event) => {
      event.preventDefault()
      error.hidden = true
      button.disabled = true
      button.textContent = busy
      try {
        await submit()
      } catch (problem) {
        error.textContent = problem.message
        error.hidden = false
      }
      button.disabled = false
      button.textContent = action
    },
  }, fields, error, h('div.actions', {}, cancel && h('button', { type: 'button', onclick: cancel }, 'Annuler'), button))
}

/** One choice among a few. [choose] is told of each change. */
export function segments(label, choices, value, choose) {
  const buttons = choices.map(([text, one]) => h('button', { type: 'button', onclick: () => set(one) }, text))
  set(value)
  return h('div.choice', {}, h('span.label', {}, label), h('div.segments', { role: 'group', 'aria-label': label }, buttons))

  function set(next) {
    buttons.forEach((button, index) => button.setAttribute('aria-pressed', `${choices[index][1] === next}`))
    choose(next)
  }
}

/** A button that asks once more before acting. */
export function sureButton(label, question, act) {
  let asked = false
  const button = h('button.quiet', {
    type: 'button',
    onclick: async () => {
      if (!asked) {
        asked = true
        button.textContent = question
        button.classList.add('danger')
        return
      }
      button.disabled = true
      try {
        await act()
      } catch (problem) {
        notice(problem.message)
        button.disabled = false
      }
    },
    onblur: () => {
      asked = false
      button.textContent = label
      button.classList.remove('danger')
    },
  }, label)
  return button
}

/** Seconds as "1 h 05", "42 min" or "35 s". */
export function duration(seconds) {
  if (seconds < 60) return `${seconds} s`
  const [hours, minutes] = [Math.floor(seconds / 3600), Math.floor((seconds % 3600) / 60)]
  return hours ? `${hours} h ${String(minutes).padStart(2, '0')}` : `${minutes} min`
}

export function ago(time) {
  const minutes = Math.round((Date.now() - time) / 60_000)
  if (minutes < 2) return 'à l’instant'
  if (minutes < 60) return `il y a ${minutes} min`
  if (minutes < 48 * 60) return `il y a ${Math.round(minutes / 60)} h`
  return `le ${new Date(time).toLocaleDateString('fr-FR', { day: 'numeric', month: 'long' })}`
}
