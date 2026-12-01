// Dados estruturados (JSON-LD) para o Google. O GreenGoal é um serviço online
// nacional, sem endereço físico, telefone ou horário de atendimento publicados:
// por isso Organization + WebSite, e não LocalBusiness (que exige endereço).
import { SITE } from './site'
import type { PlanRow } from './types'

export function siteJsonLd() {
  const url = SITE.url.replace(/\/$/, '')
  return {
    '@context': 'https://schema.org',
    '@graph': [
      {
        '@type': 'Organization',
        '@id': `${url}/#organizacao`,
        name: SITE.name,
        url,
        logo: `${url}/icon-512.png`,
        description: SITE.description,
        email: SITE.contactEmail,
        areaServed: { '@type': 'Country', name: 'Brasil' },
        knowsLanguage: 'pt-BR',
        sameAs: [SITE.supportDiscord, ...SITE.social.map((s) => s.href)],
        contactPoint: [{ '@type': 'ContactPoint', contactType: 'customer support', email: SITE.contactEmail, url: SITE.supportDiscord, availableLanguage: 'Portuguese', areaServed: 'BR' }],
      },
      {
        '@type': 'WebSite',
        '@id': `${url}/#site`,
        name: SITE.name,
        url,
        inLanguage: 'pt-BR',
        publisher: { '@id': `${url}/#organizacao` },
        potentialAction: { '@type': 'SearchAction', target: `${url}/busca?q={search_term_string}`, 'query-input': 'required name=search_term_string' },
      },
    ],
  }
}

/** Assinatura GreenGoal Pro com uma oferta por plano (preços reais do banco). */
export function plansJsonLd(plans: PlanRow[]) {
  const url = SITE.url.replace(/\/$/, '')
  return {
    '@context': 'https://schema.org',
    '@type': 'Product',
    name: 'GreenGoal Pro',
    description: 'Assinatura de estatísticas e análises de futebol: médias de 5 e 10 jogos, mercados por ângulo, análises das partidas e bilhetes do dia.',
    brand: { '@type': 'Brand', name: SITE.name },
    image: `${url}/og-image.png`,
    offers: plans.map((p) => ({
      '@type': 'Offer',
      name: `Plano ${p.name}`,
      price: (p.price_cents / 100).toFixed(2),
      priceCurrency: 'BRL',
      availability: 'https://schema.org/InStock',
      url: `${url}/planos?plano=${p.id}`,
      eligibleDuration: { '@type': 'QuantitativeValue', value: p.duration_days, unitCode: 'DAY' },
    })),
  }
}
