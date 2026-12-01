// sitemap.xml e robots.txt gerados no servidor, com o domínio configurado.
import { addDays, spToday } from '@/lib/grade'
import { SITE } from '@/lib/site'
import { supabaseAdmin } from '@/integrations/supabase/supabase.server'

const STATIC: Array<[string, string, number]> = [
  ['/', 'daily', 1.0],
  ['/jogos', 'hourly', 0.9],
  ['/painel', 'daily', 0.8],
  ['/planos', 'weekly', 0.8],
  ['/bilhetes-prontos', 'daily', 0.7],
  ['/historico', 'daily', 0.7],
  ['/escanteios', 'daily', 0.6],
  ['/comparar', 'weekly', 0.5],
  ['/busca', 'weekly', 0.4],
  ['/sobre', 'monthly', 0.5],
  ['/jogo-responsavel', 'yearly', 0.3],
  ['/termos', 'yearly', 0.2],
  ['/privacidade', 'yearly', 0.2],
]

const base = () => SITE.url.replace(/\/$/, '')
const esc = (s: string) => s.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;')

export async function buildSitemap() {
  const url = base()
  const today = spToday()
  const entries: Array<{ loc: string; changefreq: string; priority: number; lastmod?: string }> = STATIC.map(([p, changefreq, priority]) => ({ loc: url + p, changefreq, priority }))
  try {
    const db = supabaseAdmin()
    const [{ data: fx }, { data: leagues }] = await Promise.all([
      db
        .from('fixtures')
        .select('id, grade_date, league_id, home_team_id, away_team_id, updated_at')
        .gte('grade_date', addDays(today, -14))
        .lte('grade_date', addDays(today, 3))
        .limit(3000),
      db.from('leagues').select('id').eq('enabled', true),
    ])
    const recent = (fx ?? []).filter((f) => (f.grade_date as string) >= addDays(today, -2))
    for (const f of recent) entries.push({ loc: `${url}/jogo/${f.id}`, changefreq: 'hourly', priority: 0.6, lastmod: (f.updated_at as string)?.slice(0, 10) })
    const leagueIds = new Set([...(leagues ?? []).map((l) => l.id as number), ...(fx ?? []).map((f) => f.league_id as number)])
    for (const id of leagueIds) entries.push({ loc: `${url}/campeonato/${id}`, changefreq: 'daily', priority: 0.5 })
    const teams = new Set((fx ?? []).flatMap((f) => [f.home_team_id as number, f.away_team_id as number]))
    for (const id of teams) entries.push({ loc: `${url}/time/${id}`, changefreq: 'daily', priority: 0.4 })
  } catch {
    // Banco indisponível: entrega só as páginas fixas.
  }
  const body = entries
    .slice(0, 50000)
    .map((e) => `  <url><loc>${esc(e.loc)}</loc>${e.lastmod ? `<lastmod>${e.lastmod}</lastmod>` : ''}<changefreq>${e.changefreq}</changefreq><priority>${e.priority.toFixed(1)}</priority></url>`)
    .join('\n')
  return `<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n${body}\n</urlset>\n`
}

export function buildRobots() {
  return [
    'User-agent: *',
    'Allow: /',
    'Disallow: /admin',
    'Disallow: /perfil',
    'Disallow: /meus-bilhetes',
    'Disallow: /favoritos',
    'Disallow: /bilhete',
    'Disallow: /reset-password',
    'Disallow: /auth',
    'Disallow: /api/',
    'Disallow: /_serverFn/',
    '',
    `Sitemap: ${base()}/sitemap.xml`,
    '',
  ].join('\n')
}
