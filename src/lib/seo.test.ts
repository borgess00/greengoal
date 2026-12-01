import { describe, expect, it } from 'vitest'
import { fitTitle } from './seo'

describe('fitTitle', () => {
  it('coloca a marca quando cabe', () => {
    expect(fitTitle('Planos do GreenGoal Pro')).toBe('Planos do GreenGoal Pro')
    expect(fitTitle('Comparar times')).toBe('Comparar times · GreenGoal')
  })
  it('nunca passa de 60 caracteres', () => {
    const t = fitTitle('Wolverhampton Wanderers x Brighton & Hove Albion: estatísticas e análise')
    expect(t.length).toBeLessThanOrEqual(60)
    expect(t.endsWith('…')).toBe(true)
    expect(fitTitle('Palmeiras x Flamengo: estatísticas e análise')).toBe('Palmeiras x Flamengo: estatísticas e análise · GreenGoal')
  })
})
