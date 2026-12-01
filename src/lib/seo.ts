import { SITE } from './site'

/** Metadados de título, descrição e compartilhamento para cada página. */
export function seo({ title, description, path = '/', noindex = false }: { title: string; description: string; path?: string; noindex?: boolean }) {
  const fullTitle = fitTitle(title)
  const url = SITE.url.replace(/\/$/, '') + path
  const image = SITE.url.replace(/\/$/, '') + '/og-image.png'
  return {
    meta: [
      { title: fullTitle },
      { name: 'description', content: description },
      { property: 'og:type', content: 'website' },
      { property: 'og:site_name', content: SITE.name },
      { property: 'og:locale', content: 'pt_BR' },
      { property: 'og:title', content: fullTitle },
      { property: 'og:description', content: description },
      { property: 'og:url', content: url },
      { property: 'og:image', content: image },
      { property: 'og:image:width', content: '1200' },
      { property: 'og:image:height', content: '630' },
      { property: 'og:image:alt', content: 'GreenGoal: estatísticas e análises de futebol' },
      { name: 'twitter:card', content: 'summary_large_image' },
      { name: 'twitter:title', content: fullTitle },
      { name: 'twitter:description', content: description },
      { name: 'twitter:image', content: image },
      ...(noindex ? [{ name: 'robots', content: 'noindex, nofollow' }] : []),
    ],
    links: [{ rel: 'canonical', href: url }],
  }
}

const MAX_TITLE = 60

/** Título com a marca no fim, sem passar de 60 caracteres (limite que o Google mostra). */
export function fitTitle(title: string) {
  if (title.includes(SITE.name)) return clip(title)
  const withBrand = `${title} · ${SITE.name}`
  return withBrand.length <= MAX_TITLE ? withBrand : clip(title)
}

function clip(t: string) {
  if (t.length <= MAX_TITLE) return t
  const cut = t.slice(0, MAX_TITLE - 1)
  return cut.slice(0, cut.lastIndexOf(' ')).replace(/[\s:,·-]+$/, '') + '…'
}
