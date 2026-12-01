import { describe, expect, it } from 'vitest'
import { GENERIC_ERROR, INVALID_INPUT, toSafeError } from './safe-error'

describe('toSafeError', () => {
  it('mantém mensagens escritas para o usuário', () => {
    expect(toSafeError(new Error('Informe o CPF ou CNPJ para emitir a cobrança.')).message).toBe('Informe o CPF ou CNPJ para emitir a cobrança.')
    expect(toSafeError(new Error('Limite de 50 times favoritos atingido.')).message).toBe('Limite de 50 times favoritos atingido.')
  })
  it('esconde detalhes técnicos', () => {
    for (const m of [
      'duplicate key value violates unique constraint "payments_pkey"',
      'relation "public.user_slips" does not exist',
      "Cannot read properties of undefined (reading 'id')",
      'connect ECONNREFUSED 127.0.0.1:5432',
      'Error at /home/user/greengoal/src/server/x.ts:10:3',
      'SUPABASE_SERVICE_ROLE_KEY ausente',
    ]) {
      expect(toSafeError(new Error(m))).toEqual({ message: GENERIC_ERROR, technical: true })
    }
  })
  it('validação vira "dados inválidos"', () => {
    expect(toSafeError({ issues: [{ path: ['id'] }] }).message).toBe(INVALID_INPUT)
  })
})
