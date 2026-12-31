/** Pure helpers for aligning User-Agent Client Hints with navigator.userAgentData. */

/*
 * Client Hints (`Sec-CH-UA*`) must match what `navigator.userAgentData` reports in the page.
 * Electron populates `navigator.userAgentData` (Chromium brands, platform) but omits
 * `Sec-CH-UA*` headers when the session User-Agent is overridden. Anti-bot and sign-in
 * checks compare the two, so these headers are built from the same Chromium + GREASE
 * algorithm (components/embedder_support/user_agent_utils.cc), never spoofing "Google Chrome".
 */

const GREASE_CHARS = [' ', '(', ':', '-', '.', '/', ')', ';', '=', '?', '_']
const GREASE_VERSIONS = ['8', '99', '24']

export type ClientHintBrand = { brand: string; version: string }

export const chromiumBrands = (chromeVersion: string): ClientHintBrand[] => {
  const major = Number.parseInt(chromeVersion.split('.')[0] || '', 10)
  if (!Number.isFinite(major) || major <= 0) return []
  const grease = {
    brand: `Not${GREASE_CHARS[major % GREASE_CHARS.length]}A${GREASE_CHARS[(major + 1) % GREASE_CHARS.length]}Brand`,
    version: GREASE_VERSIONS[major % GREASE_VERSIONS.length]
  }
  const chromium = { brand: 'Chromium', version: String(major) }
  return major % 2 === 0 ? [grease, chromium] : [chromium, grease]
}

export const clientHintPlatform = (platform: string = process.platform): string =>
  platform === 'win32'
    ? 'Windows'
    : platform === 'darwin'
      ? 'macOS'
      : platform === 'linux'
        ? 'Linux'
        : ''

const sfString = (value: string) => `"${value.replace(/[\\"]/g, (c) => `\\${c}`)}"`

export const chromiumClientHintHeaders = (
  chromeVersion: string = process.versions?.chrome || '',
  platform: string = process.platform
): Record<string, string> => {
  const brands = chromiumBrands(chromeVersion)
  const os = clientHintPlatform(platform)
  if (!brands.length || !os) return {}
  return {
    'Sec-CH-UA': brands.map((b) => `${sfString(b.brand)};v=${sfString(b.version)}`).join(', '),
    'Sec-CH-UA-Mobile': '?0',
    'Sec-CH-UA-Platform': sfString(os)
  }
}

export const sendsClientHints = (targetUrl: string): boolean => {
  try {
    const parsed = new URL(targetUrl)
    return (
      parsed.protocol === 'https:' ||
      parsed.protocol === 'wss:' ||
      (parsed.protocol === 'http:' &&
        ['localhost', '127.0.0.1', '[::1]'].includes(parsed.hostname))
    )
  } catch {
    return false
  }
}

/**
 * Replaces any existing `Sec-CH-UA*` headers with Chromium's own low-entropy Client Hints
 * for secure origins so request headers agree with `navigator.userAgentData`.
 */
export const withChromiumClientHints = (
  headers: Record<string, string | string[]>,
  targetUrl: string,
  chromeVersion: string = process.versions?.chrome || '',
  platform: string = process.platform
): Record<string, string | string[]> => {
  const next: Record<string, string | string[]> = {}
  for (const [key, value] of Object.entries(headers)) {
    if (!key.toLowerCase().startsWith('sec-ch-ua')) next[key] = value
  }
  if (!sendsClientHints(targetUrl)) return next
  return { ...next, ...chromiumClientHintHeaders(chromeVersion, platform) }
}
