// Configuração global do servidor (TanStack Start):
// 1) cabeçalhos de segurança em todas as respostas (páginas, funções e APIs);
// 2) filtro de erros das funções de servidor: o usuário vê uma mensagem simples
//    e o detalhe técnico fica só no log do servidor.
import { createMiddleware, createStart } from '@tanstack/react-start'
import { isNotFound, isRedirect } from '@tanstack/react-router'
import { toSafeError } from '@/lib/safe-error'

function supabaseOrigin() {
  const raw = (typeof process !== 'undefined' && (process.env.SUPABASE_URL || process.env.VITE_SUPABASE_URL)) || (import.meta.env.VITE_SUPABASE_URL as string | undefined)
  try {
    return raw ? new URL(raw).origin : ''
  } catch {
    return ''
  }
}

/** Política de conteúdo: só o próprio site, o Supabase e imagens HTTPS (escudos). */
export function contentSecurityPolicy(https: boolean) {
  const sb = supabaseOrigin()
  const sbWs = sb.replace(/^http/, 'ws')
  return [
    "default-src 'self'",
    // O TanStack Start injeta scripts inline de hidratação; o do tema também é inline.
    "script-src 'self' 'unsafe-inline'",
    "style-src 'self' 'unsafe-inline'",
    "img-src 'self' data: blob: https:" + (https ? '' : ' http:'),
    "font-src 'self' data:",
    `connect-src 'self' ${sb} ${sbWs} https://*.supabase.co wss://*.supabase.co`.replace(/\s+/g, ' ').trim(),
    "worker-src 'self'",
    "manifest-src 'self'",
    "frame-ancestors 'none'",
    "base-uri 'self'",
    "form-action 'self'",
    "object-src 'none'",
    ...(https ? ['upgrade-insecure-requests'] : []),
  ].join('; ')
}

const securityHeaders = createMiddleware().server(async ({ next, request }) => {
  const result = await next()
  const https = new URL(request.url).protocol === 'https:' || request.headers.get('x-forwarded-proto') === 'https'
  try {
    const h = result.response.headers
    h.set('Content-Security-Policy', contentSecurityPolicy(https))
    h.set('X-Frame-Options', 'DENY')
    h.set('X-Content-Type-Options', 'nosniff')
    h.set('Referrer-Policy', 'strict-origin-when-cross-origin')
    h.set('Permissions-Policy', 'camera=(), microphone=(), geolocation=(), payment=(), usb=()')
    h.set('Cross-Origin-Opener-Policy', 'same-origin')
    if (https) h.set('Strict-Transport-Security', 'max-age=31536000; includeSubDomains')
  } catch {
    // Resposta com cabeçalhos imutáveis (raro): segue sem alterar.
  }
  return result
})

const errorShield = createMiddleware({ type: 'function' }).server(async ({ next }) => {
  try {
    return await next()
  } catch (e) {
    if (isRedirect(e) || isNotFound(e) || e instanceof Response) throw e
    const safe = toSafeError(e)
    if (safe.technical) console.error('[server-fn]', e instanceof Error ? (e.stack ?? e.message) : e)
    const out = new Error(safe.message) as Error & { status?: number }
    const status = (e as { status?: number } | null)?.status
    if (typeof status === 'number') out.status = status
    throw out
  }
})

export const startInstance = createStart(() => ({
  requestMiddleware: [securityHeaders],
  functionMiddleware: [errorShield],
}))
