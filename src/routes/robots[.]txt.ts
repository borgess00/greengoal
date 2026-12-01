import { createFileRoute } from '@tanstack/react-router'
import { buildRobots } from '@/server/sitemap.server'

export const Route = createFileRoute('/robots.txt')({
  server: {
    handlers: {
      GET: () => new Response(buildRobots(), { headers: { 'content-type': 'text/plain; charset=utf-8', 'cache-control': 'public, max-age=86400' } }),
    },
  },
})
