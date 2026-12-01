// Mensagens de erro que podem ir para a tela. Detalhes técnicos (banco,
// caminhos, variáveis, stack) ficam só no log do servidor.

export const GENERIC_ERROR = 'Algo deu errado. Tente de novo em instantes.'
export const INVALID_INPUT = 'Dados inválidos. Confira e tente de novo.'

const TECHNICAL = [
  /violates|duplicate key|relation "|column "|syntax error|PGRST\d|42P\d\d|23\d{3}/i, // Postgres / PostgREST
  /JWT|permission denied|row-level security|service_role/i,
  /ECONN|ETIMEDOUT|ENOTFOUND|getaddrinfo|fetch failed|socket hang up|certificate/i,
  /Cannot read propert|is not a function|is not defined|undefined|Unexpected token|SyntaxError|TypeError|ReferenceError/i,
  /\/home\/|\/var\/|\/opt\/|node_modules|\.ts:\d+|\.js:\d+|\n\s+at /i,
  /SUPABASE_|API_KEY|SECRET|PASSWORD|TOKEN|VAPID_|process\.env/i,
]

/** Texto técnico demais para mostrar ao usuário? */
export function isTechnical(message: string) {
  return message.length > 300 || TECHNICAL.some((r) => r.test(message))
}

/**
 * Converte qualquer erro em algo seguro para a tela.
 * Erros de validação viram "Dados inválidos"; técnicos viram a mensagem genérica.
 */
export function toSafeError(e: unknown): { message: string; technical: boolean } {
  if (e && typeof e === 'object' && 'issues' in e && Array.isArray((e as { issues: unknown }).issues)) return { message: INVALID_INPUT, technical: false }
  const message = e instanceof Error ? e.message : typeof e === 'string' ? e : ''
  if (!message) return { message: GENERIC_ERROR, technical: true }
  if (isTechnical(message)) return { message: GENERIC_ERROR, technical: true }
  return { message, technical: false }
}
