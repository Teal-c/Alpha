const MESSAGES = {
  identifiants_refuses: 'Adresse ou mot de passe incorrect.',
  compte_existant: 'Un compte existe déjà avec cette adresse.',
  email_invalide: 'Cette adresse e-mail n’est pas valide.',
  trop_d_essais: 'Trop d’échecs : connexion bloquée pendant 15 minutes.',
  reserve_admin: 'Cette page est réservée à l’administrateur.',
  compte_plein: 'Votre compte contient trop d’éléments.',
}

export class ApiError extends Error {
  constructor(status, code) {
    super(MESSAGES[code] ?? 'Le service ne répond pas. Réessayez dans un instant.')
    this.status = status
    this.code = code
  }
}

async function call(path, options) {
  let response
  try {
    response = await fetch(path, options)
  } catch {
    throw new ApiError(0, 'injoignable')
  }
  const body = await response.json().catch(() => ({}))
  if (!response.ok) throw new ApiError(response.status, body.error)
  return body
}

export const get = (path) => call(path, {})
export const post = (path, value = {}) =>
  call(path, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify(value),
  })
