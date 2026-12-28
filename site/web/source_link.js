/** Reads the full link that providers send: .../get.php?username=..&password=.. */
export function fromLink(text) {
  let url
  try {
    url = new URL(text.trim())
  } catch {
    return null
  }
  const username = url.searchParams.get('username')
  const password = url.searchParams.get('password')
  if (!username || !password || !/\/(get|player_api|xmltv)\.php$/.test(url.pathname)) return null
  return { location: url.origin, username, password }
}
