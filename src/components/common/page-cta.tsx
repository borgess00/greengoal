import { Link } from '@tanstack/react-router'
import { Button } from '@/components/ui/button'
import { SITE } from '@/lib/site'

/** Chamada para ação no fim das páginas: suporte (institucionais) ou jogos do dia. */
export function PageCta({ kind }: { kind: 'suporte' | 'jogos' }) {
  if (kind === 'suporte') {
    return (
      <div className="mt-10 flex flex-col items-start gap-3 rounded-2xl border border-primary/30 bg-secondary p-5 sm:flex-row sm:items-center sm:justify-between">
        <p className="text-secondary-foreground">Ficou alguma dúvida? O suporte responde pelo Discord.</p>
        <Button asChild>
          <a href={SITE.supportDiscord} target="_blank" rel="noopener noreferrer">
            Falar com o suporte
          </a>
        </Button>
      </div>
    )
  }
  return (
    <div className="mt-10 flex flex-col items-start gap-3 rounded-2xl border border-primary/30 bg-secondary p-5 sm:flex-row sm:items-center sm:justify-between">
      <p className="text-secondary-foreground">Não achou o que procurava? Veja todos os jogos de hoje, por país e campeonato.</p>
      <Button asChild>
        <Link to="/jogos">Ver jogos de hoje</Link>
      </Button>
    </div>
  )
}
