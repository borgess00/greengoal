/// <reference types="vite/client" />
import * as React from 'react'
import { createRootRouteWithContext, HeadContent, Outlet, Scripts, useRouterState } from '@tanstack/react-router'
import type { QueryClient } from '@tanstack/react-query'
import appCss from '@/styles.css?url'
import { Header } from '@/components/layout/header'
import { Footer } from '@/components/layout/footer'
import { BottomNav } from '@/components/layout/bottom-nav'
import { TopBar } from '@/components/layout/top-bar'
import { SlipDock } from '@/components/slips/slip-dock'
import { AgeGate } from '@/components/layout/age-gate'
import { Toaster } from '@/components/ui/sonner'
import { AuthProvider } from '@/hooks/use-auth'
import { DefaultError, NotFound } from '@/components/common/route-states'
import { seo } from '@/lib/seo'
import { SITE } from '@/lib/site'
import { THEME_SCRIPT } from '@/lib/theme'
import { registerServiceWorker } from '@/lib/pwa'
import { siteJsonLd } from '@/lib/structured-data'
import figtreeLatin from '@fontsource-variable/figtree/files/figtree-latin-wght-normal.woff2?url'
import outfitLatin from '@fontsource-variable/outfit/files/outfit-latin-wght-normal.woff2?url'

const SUPABASE_ORIGIN = (() => {
  try {
    return new URL(import.meta.env.VITE_SUPABASE_URL as string).origin
  } catch {
    return ''
  }
})()

export const Route = createRootRouteWithContext<{ queryClient: QueryClient }>()({
  head: () => {
    const base = seo({ title: `${SITE.name} | ${SITE.tagline}`, description: SITE.description })
    return {
      meta: [
        { charSet: 'utf-8' },
        { name: 'viewport', content: 'width=device-width, initial-scale=1, viewport-fit=cover' },
        { name: 'theme-color', content: '#064E3B' },
        { name: 'application-name', content: SITE.name },
        { name: 'apple-mobile-web-app-title', content: SITE.name },
        { name: 'apple-mobile-web-app-capable', content: 'yes' },
        { name: 'rating', content: 'adult' },
        { name: 'author', content: SITE.developer },
        ...base.meta,
      ],
      links: [
        ...(SUPABASE_ORIGIN ? [{ rel: 'preconnect', href: SUPABASE_ORIGIN, crossOrigin: 'anonymous' as const }] : []),
        // Fontes principais (texto e títulos) carregadas cedo, para o texto não "pular".
        { rel: 'preload', href: figtreeLatin, as: 'font', type: 'font/woff2', crossOrigin: 'anonymous' },
        { rel: 'preload', href: outfitLatin, as: 'font', type: 'font/woff2', crossOrigin: 'anonymous' },
        { rel: 'stylesheet', href: appCss },
        { rel: 'icon', href: '/favicon.ico', sizes: '48x48' },
        { rel: 'icon', type: 'image/png', sizes: '192x192', href: '/icon-192.png' },
        { rel: 'apple-touch-icon', href: '/apple-touch-icon.png' },
        { rel: 'manifest', href: '/manifest.webmanifest' },
      ],
      scripts: [{ type: 'application/ld+json', children: JSON.stringify(siteJsonLd()) }],
    }
  },
  shellComponent: RootDocument,
  component: RootLayout,
  notFoundComponent: NotFound,
  errorComponent: DefaultError,
})

function RootLayout() {
  // A página inicial é a vitrine; o resto é o app, com abas no topo no
  // computador e barra inferior no celular.
  const landing = useRouterState({ select: (s) => s.location.pathname === '/' })
  return (
    <AuthProvider>
      <a href="#conteudo" className="sr-only focus:not-sr-only focus:fixed focus:top-2 focus:left-2 focus:z-[200] focus:rounded-lg focus:bg-card focus:px-4 focus:py-2 focus:shadow">
        Pular para o conteúdo
      </a>
      {landing ? (
        <>
          <Header />
          <main id="conteudo" className="min-h-[70vh]">
            <Outlet />
          </main>
          <Footer />
        </>
      ) : (
        <>
          <Header app />
          <TopBar className="hidden lg:block" />
          <main id="conteudo" className="min-h-[70vh]">
            <Outlet />
          </main>
          <Footer />
        </>
      )}
      <SlipDock />
      <BottomNav />
      <AgeGate />
      <Toaster />
    </AuthProvider>
  )
}

function RootDocument({ children }: { children: React.ReactNode }) {
  React.useEffect(() => registerServiceWorker(), [])
  return (
    <html lang="pt-BR" className="dark" suppressHydrationWarning>
      <head>
        {/* Aplica o tema salvo antes da primeira pintura (evita piscar). */}
        <script dangerouslySetInnerHTML={{ __html: THEME_SCRIPT }} />
        <HeadContent />
      </head>
      <body>
        {children}
        <Scripts />
      </body>
    </html>
  )
}
