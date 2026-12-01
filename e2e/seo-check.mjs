// Auditoria de SEO do HTML entregue pelo servidor (o que o Google lê):
// title até 60, description até 155, um único H1, hierarquia de títulos,
// imagens com alt, canonical, Open Graph e JSON-LD.
// Uso: node e2e/seo-check.mjs  (com o site rodando e jogos no banco)
import { createRequire } from 'node:module'
import { createClient } from '@supabase/supabase-js'

const { chromium } = createRequire(import.meta.url)('playwright')
const BASE = process.env.APP_URL ?? 'http://localhost:3000'
const admin = createClient(process.env.SUPABASE_URL, process.env.SUPABASE_SERVICE_ROLE_KEY, { auth: { persistSession: false } })
const today = new Intl.DateTimeFormat('en-CA', { timeZone: 'America/Sao_Paulo' }).format(new Date())
const { data: fx } = await admin.from('fixtures').select('id, home_team_id, league_id').eq('grade_date', today).order('id').limit(1)
const f = fx?.[0]
const PAGES = ['/', '/planos', '/jogos', '/painel', '/historico', '/comparar', '/sobre', '/escanteios', '/bilhetes-prontos', '/busca', '/auth', '/termos', '/privacidade', '/jogo-responsavel', '/meus-bilhetes', '/favoritos', ...(f ? [`/jogo/${f.id}`, `/time/${f.home_team_id}`, `/campeonato/${f.league_id}`] : [])]
const PRIVATE = new Set(['/meus-bilhetes', '/favoritos', '/auth'])

const browser = await chromium.launch()
const ctx = await browser.newContext({ javaScriptEnabled: false }) // só o HTML do servidor
const page = await ctx.newPage()
let problems = 0
for (const path of PAGES) {
  await page.goto(`${BASE}${path}`)
  const r = await page.evaluate(() => {
    const meta = (sel) => document.querySelector(sel)?.getAttribute('content') ?? null
    const headings = [...document.querySelectorAll('h1,h2,h3,h4,h5,h6')].map((h) => Number(h.tagName[1]))
    let skip = null
    for (let i = 1; i < headings.length; i++) if (headings[i] > headings[i - 1] + 1) { skip = `h${headings[i - 1]}→h${headings[i]}`; break }
    return {
      title: document.title,
      desc: meta('meta[name="description"]'),
      robots: meta('meta[name="robots"]'),
      canonical: document.querySelector('link[rel="canonical"]')?.getAttribute('href') ?? null,
      og: !!meta('meta[property="og:title"]') && !!meta('meta[property="og:image"]'),
      h1: document.querySelectorAll('h1').length,
      firstHeading: headings[0] ?? null,
      skip,
      noAlt: [...document.querySelectorAll('img')].filter((i) => !i.hasAttribute('alt')).map((i) => i.getAttribute('src')).slice(0, 3),
      jsonld: [...document.querySelectorAll('script[type="application/ld+json"]')].map((s) => { try { return JSON.parse(s.textContent)['@type'] } catch { return 'INVÁLIDO' } }),
    }
  })
  const issues = []
  if (!r.title || r.title.length > 60) issues.push(`title ${r.title?.length ?? 0}`)
  if (!r.desc || r.desc.length > 155 || r.desc.length < 70) issues.push(`description ${r.desc?.length ?? 0}`)
  if (r.h1 !== 1) issues.push(`${r.h1} h1`)
  if (r.firstHeading && r.firstHeading !== 1) issues.push(`primeiro título é h${r.firstHeading}`)
  if (r.skip) issues.push(`pula ${r.skip}`)
  if (r.noAlt.length) issues.push(`img sem alt: ${r.noAlt.join(', ')}`)
  if (!r.canonical) issues.push('sem canonical')
  if (!r.og) issues.push('sem Open Graph')
  if (PRIVATE.has(path) && !r.robots?.includes('noindex')) issues.push('privada sem noindex')
  if (r.jsonld.includes('INVÁLIDO')) issues.push('JSON-LD inválido')
  if (issues.length) problems++
  console.log(`${issues.length ? '✗' : '✓'} ${path.padEnd(22)} [${r.title?.length ?? 0}/${r.desc?.length ?? 0}] ${r.title}${r.jsonld.length ? `  {${r.jsonld.flat().join(',')}}` : ''}`)
  for (const i of issues) console.log('     -', i)
}
await browser.close()
console.log(`\n${PAGES.length - problems}/${PAGES.length} páginas sem problemas de SEO`)
process.exit(problems ? 1 : 0)
