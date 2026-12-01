// Limite de tentativas no servidor (contador atômico no banco).
// Se a função ainda não existir no banco (atualização pendente), não bloqueia.
import { getRequestHeader } from '@tanstack/react-start/server'
import { supabaseAdmin } from '@/integrations/supabase/supabase.server'
import { HttpError } from './access.server'

/** IP do visitante (Netlify / proxies). */
export function clientIp() {
  const h = (n: string) => {
    try {
      return getRequestHeader(n) ?? ''
    } catch {
      return ''
    }
  }
  return (h('x-nf-client-connection-ip') || h('x-forwarded-for').split(',')[0] || h('x-real-ip') || 'desconhecido').trim().slice(0, 64)
}

/**
 * Conta uma tentativa de `action` para `who` (id do usuário ou IP).
 * Passou do limite: erro 429 com mensagem simples.
 */
export async function rateLimit(action: string, who: string, max: number, windowSeconds: number) {
  const { data, error } = await supabaseAdmin().rpc('hit_rate_limit', { _key: `${action}:${who}`, _max: max, _window_seconds: windowSeconds })
  if (error) return // banco ainda sem a função: não bloqueia
  if (data === false) throw new HttpError(429, 'Muitas tentativas em pouco tempo. Espere um pouco e tente de novo.')
}
