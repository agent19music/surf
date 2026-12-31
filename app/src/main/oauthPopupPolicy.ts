/**
 * Pure policy for deciding whether a guest window.open request belongs to an
 * OAuth / SSO sign-in flow that must keep `window.opener` alive in a popup window.
 */

const OAUTH_POPUP_HOSTS = new Set([
  'accounts.google.com',
  'appleid.apple.com',
  'login.microsoftonline.com',
  'login.live.com',
  'challenges.cloudflare.com'
])

export function isOAuthPopupUrl(rawUrl: unknown): boolean {
  if (typeof rawUrl !== 'string' || !rawUrl) return false
  try {
    const parsed = new URL(rawUrl)
    if (parsed.protocol !== 'https:' || parsed.username || parsed.password) return false
    const host = parsed.hostname.toLowerCase()
    if (OAUTH_POPUP_HOSTS.has(host)) return true
    if (host === 'github.com' && parsed.pathname.startsWith('/login/oauth')) return true
    if (
      /\/(oauth2?|auth\/google|signin\/google|api\/auth\/signin|authorize\b|sso\/)/i.test(
        parsed.pathname
      )
    ) {
      return true
    }
    return false
  } catch {
    return false
  }
}

export function shouldOpenAuthPopupWindow(details: {
  url: string
  disposition: string
  frameName?: string
  features?: string
}): boolean {
  const frameName = details.frameName ?? ''
  const features = details.features ?? ''
  if (details.disposition === 'new-window') {
    if (frameName !== '' || features !== '') return true
    return isOAuthPopupUrl(details.url)
  }
  // window.open(oauthUrl, 'named_popup') without width/height arrives as foreground-tab
  // with a non-empty frameName (whereas <a target="_blank"> has frameName === '').
  if (
    details.disposition === 'foreground-tab' &&
    frameName !== '' &&
    frameName.toLowerCase() !== '_blank'
  ) {
    return isOAuthPopupUrl(details.url)
  }
  return false
}
