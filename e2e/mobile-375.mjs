// Auditoria de celular em 375px: rolagem horizontal, texto de corpo pequeno
// e áreas de toque menores que 44x44. Rodar depois dos outros testes
// (precisa de jogos no banco). Uso: node e2e/mobile-375.mjs [--detalhes]
import { createRequire } from 'node:module'
import { createClient } from '@supabase/supabase-js'
import fs from 'node:fs'

const { chromium } = createRequire(import.meta.url)('playwright')
const BASE = process.env.APP_URL ?? 'http://localhost:3000'
const SHOTS = process.env.SHOTS_DIR ?? 'e2e/screenshots'
const DETAIL = process.argv.includes('--detalhes')
fs.mkdirSync(SHOTS, { recursive: true })
const admin = createClient(process.env.SUPABASE_URL, process.env.SUPABASE_SERVICE_ROLE_KEY, { auth: { persistSession: false } })
const today = new Intl.DateTimeFormat('en-CA', { timeZone: 'America/Sao_Paulo' }).format(new Date())
const { data: fx } = await admin.from('fixtures').select('id, home_team_id, league_id').eq('grade_date', today).order('id').limit(1)
const f = fx?.[0]
const email = `celular+${Date.now()}@example.com`
const { data: u } = await admin.auth.admin.createUser({ email, password: 'Senha12345', email_confirm: true, user_metadata: { full_name: 'Teste Celular' } })
await admin.rpc('demo_checkout', { _user_id: u.user.id, _plan_id: 'monthly', _method: 'pix' })

const PUBLIC = ['/', '/planos', '/jogos', '/painel', '/historico', '/comparar', '/sobre', '/escanteios', '/bilhetes-prontos', '/busca?q=pal', '/auth', '/termos', '/privacidade', '/jogo-responsavel', ...(f ? [`/jogo/${f.id}`, `/time/${f.home_team_id}`, `/campeonato/${f.league_id}`] : [])]
const PRIVATE = ['/painel', '/meus-bilhetes', '/favoritos', '/bilhetes-prontos', '/perfil', '/perfil?aba=notificacoes', ...(f ? [`/jogo/${f.id}`] : [])]

const browser = await chromium.launch()
async function ctx(login) {
  const c = await browser.newContext({ viewport: { width: 375, height: 812 }, locale: 'pt-BR', timezoneId: 'America/Sao_Paulo', isMobile: true, hasTouch: true })
  await c.addInitScript(() => localStorage.setItem('greengoal:age-confirmed', 'yes'))
  const p = await c.newPage()
  if (login) {
    await p.goto(`${BASE}/auth`)
    await p.waitForLoadState('networkidle')
    await p.getByLabel('E-mail').first().fill(email)
    await p.locator('#login-password').fill('Senha12345')
    await p.getByRole('button', { name: 'Entrar', exact: true }).click()
    await p.waitForURL((x) => !x.pathname.startsWith('/auth'))
  }
  return p
}

const report = []
async function audit(p, path, who) {
  await p.goto(`${BASE}${path}`)
  await p.waitForLoadState('networkidle')
  await p.waitForTimeout(600)
  const r = await p.evaluate(() => {
    const vw = document.documentElement.clientWidth
    const visible = (el) => {
      const b = el.getBoundingClientRect()
      const s = getComputedStyle(el)
      return b.width > 0 && b.height > 0 && s.visibility !== 'hidden' && s.display !== 'none' && Number(s.opacity) > 0.05
    }
    const label = (el) => (el.getAttribute('aria-label') || el.textContent || el.getAttribute('placeholder') || el.tagName).trim().replace(/\s+/g, ' ').slice(0, 40)
    // Rolagem horizontal: elementos que passam da largura da tela (fora de áreas com rolagem própria).
    const overflow = []
    for (const el of document.querySelectorAll('body *')) {
      if (!visible(el)) continue
      const b = el.getBoundingClientRect()
      if (b.right > vw + 1 || b.left < -1) {
        let a = el.parentElement, clipped = false
        while (a && a !== document.body) {
          const s = getComputedStyle(a)
          if (/(auto|scroll|hidden|clip)/.test(s.overflowX)) { clipped = true; break }
          a = a.parentElement
        }
        if (!clipped && !el.closest('[aria-hidden="true"]')) overflow.push(`${el.tagName.toLowerCase()}.${String(el.className).split(' ').slice(0, 3).join('.')} (${Math.round(b.left)}..${Math.round(b.right)})`)
      }
    }
    // Texto de corpo: parágrafos e itens de lista com frase de verdade.
    const small = []
    for (const el of document.querySelectorAll('main p, main li')) {
      if (!visible(el)) continue
      const t = el.textContent.trim()
      if (t.length < 60) continue
      const fs = parseFloat(getComputedStyle(el).fontSize)
      if (fs < 16) small.push(`${fs}px: ${t.slice(0, 50)}`)
    }
    // Áreas de toque.
    const tiny = []
    for (const el of document.querySelectorAll('a[href], button, input:not([type=hidden]), select, textarea, [role=switch], [role=tab], [role=radio], [role=checkbox]')) {
      if (!visible(el)) continue
      if (el.closest('p') && el.tagName === 'A') continue // link dentro de frase
      if (el.classList.contains('sr-only') || el.matches('.sr-only *')) continue // atalho de teclado (pular para o conteúdo)
      if (el.classList.contains('tap') || el.getAttribute('role') === 'switch') {
        const a = getComputedStyle(el, '::after')
        if (a.content !== 'none' && a.position === 'absolute' && parseFloat(a.width) >= 44 && parseFloat(a.height) >= 44) continue
      }
      const b = el.getBoundingClientRect()
      if (b.width < 44 || b.height < 44) tiny.push(`${Math.round(b.width)}x${Math.round(b.height)} ${el.tagName.toLowerCase()} "${label(el)}"`)
    }
    return { scrollW: document.documentElement.scrollWidth, vw, overflow: [...new Set(overflow)].slice(0, 8), small, tiny: [...new Set(tiny)] }
  })
  report.push({ path, who, ...r })
  const name = `375-${who}-${path.replace(/[^a-z0-9]+/gi, '_').replace(/^_|_$/g, '') || 'inicio'}`
  await p.screenshot({ path: `${SHOTS}/${name}.png`, fullPage: true })
}

const anon = await ctx(false)
for (const path of PUBLIC) await audit(anon, path, 'visitante')
const pro = await ctx(true)
for (const path of PRIVATE) await audit(pro, path, 'assinante')
await browser.close()

let fail = 0
for (const r of report) {
  const hscroll = r.scrollW > r.vw
  if (hscroll) fail++
  console.log(`${hscroll ? '✗' : '✓'} ${r.who.padEnd(9)} ${r.path.padEnd(28)} rolagem:${hscroll ? `SIM (${r.scrollW}px)` : 'não'}  texto<16px:${r.small.length}  toque<44:${r.tiny.length}`)
  if (DETAIL) {
    for (const o of r.overflow) console.log('     ↔', o)
    for (const s of r.small.slice(0, 6)) console.log('     A', s)
    for (const t of r.tiny.slice(0, 15)) console.log('     ☐', t)
  }
}
console.log(`\n${report.length - fail}/${report.length} páginas sem rolagem horizontal em 375px`)
process.exit(fail ? 1 : 0)
