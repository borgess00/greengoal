import { Link } from '@tanstack/react-router'
import { Mail, MessageCircle } from 'lucide-react'
import { Logo } from './logo'
import { PartnerBanner } from './partner-banner'
import { SITE } from '@/lib/site'

export function Footer() {
  return (
    <footer className="mt-20 bg-ink text-emerald-50">
      <PartnerBanner />
      <div className="container-page grid gap-10 py-12 md:grid-cols-[1.4fr_1fr_1fr_1fr]">
        <div className="space-y-4">
          <Logo light />
          <p className="max-w-sm text-sm leading-relaxed text-emerald-100/80">
            Estatísticas e análises de futebol para quem gosta de decidir com dados. Informação não é garantia de resultado.
          </p>
          <div className="flex items-center gap-3">
            <span className="grid size-10 place-items-center rounded-full border-2 border-white font-display text-sm font-bold">18+</span>
            <p className="text-xs leading-snug text-emerald-100/80">
              Conteúdo exclusivo para maiores de 18 anos.
              <br />
              Apostas envolvem risco de perda financeira.
            </p>
          </div>
        </div>
        <FooterCol
          title="Produto"
          links={[
            { to: '/painel', label: 'Painel' },
            { to: '/jogos', label: 'Partidas' },
            { to: '/bilhetes-prontos', label: 'Bilhetes prontos' },
            { to: '/meus-bilhetes', label: 'Meus bilhetes' },
            { to: '/historico', label: 'Histórico de acertos' },
            { to: '/comparar', label: 'Comparar times' },
            { to: '/escanteios', label: 'Radar de escanteios' },
            { to: '/planos', label: 'Planos' },
          ]}
        />
        <FooterCol
          title="Institucional"
          links={[
            { to: '/sobre', label: 'Sobre e perguntas frequentes' },
            { to: '/termos', label: 'Termos de uso' },
            { to: '/privacidade', label: 'Política de privacidade' },
            { to: '/jogo-responsavel', label: 'Jogo responsável' },
          ]}
        />
        <div>
          <h2 className="mb-3 font-display text-sm font-semibold tracking-wide text-white uppercase">Contato</h2>
          <a href={`mailto:${SITE.contactEmail}`} className="flex min-h-11 items-center gap-2 text-sm text-emerald-100/90 hover:text-white md:min-h-0">
            <Mail className="size-4" /> {SITE.contactEmail}
          </a>
          <a
            href={SITE.supportDiscord}
            target="_blank"
            rel="noopener noreferrer"
            className="mt-3 inline-flex min-h-11 items-center gap-2 rounded-full bg-[#5865F2] px-4 py-2 text-sm font-semibold text-white transition hover:bg-[#4752c4]"
          >
            <MessageCircle className="size-4" /> Suporte no Discord
          </a>
          {SITE.social.length > 0 && (
          <ul className="mt-4 flex flex-wrap gap-2">
            {SITE.social.map((s) => (
              <li key={s.name}>
                <a href={s.href} target="_blank" rel="noopener noreferrer" className="inline-block rounded-full border border-white/20 px-3 py-1 text-xs font-semibold hover:bg-white/10">
                  {s.name}
                </a>
              </li>
            ))}
          </ul>
          )}
        </div>
      </div>
      <div className="border-t border-white/10">
        <div className="container-page flex flex-col gap-2 py-5 text-xs text-emerald-100/70 sm:flex-row sm:items-center sm:justify-between">
          <p>
            © {new Date().getFullYear()} GreenGoal. Todos os direitos reservados. Desenvolvido pela <strong className="font-semibold text-emerald-50">{SITE.developer}</strong>.
          </p>
          <p>Não somos casa de apostas e não recebemos apostas. Jogue com responsabilidade.</p>
        </div>
      </div>
    </footer>
  )
}

function FooterCol({ title, links }: { title: string; links: Array<{ to: string; label: string }> }) {
  return (
    <div>
      <h2 className="mb-3 font-display text-sm font-semibold tracking-wide text-white uppercase">{title}</h2>
      <ul className="text-sm md:space-y-2">
        {links.map((l) => (
          <li key={l.to}>
            <Link to={l.to} className="inline-flex min-h-11 min-w-11 items-center text-emerald-100/85 transition hover:text-white md:min-h-0">
              {l.label}
            </Link>
          </li>
        ))}
      </ul>
    </div>
  )
}
