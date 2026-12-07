export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    const ua = (request.headers.get('user-agent') || '').toLowerCase();

    // 1. Block Meta link-preview scrapers at the edge; allow Googlebot & Bingbot
    if (
      ua.includes('facebookexternalhit') ||
      ua.includes('facebot') ||
      ua.includes('meta-externalagent') ||
      ua.includes('meta-externalfetcher')
    ) {
      return new Response('Forbidden', { status: 403 });
    }

    // 2. Dynamic /sitemap.xml generated directly from Supabase active creators
    if (url.pathname === '/sitemap.xml') {
      const origin = `${url.protocol}//${url.host}`;
      const supabaseUrl = env.SUPABASE_URL;
      const supabaseAnonKey = env.SUPABASE_ANON_KEY;

      let creatorUrls = '';
      if (supabaseUrl && supabaseAnonKey) {
        try {
          const res = await fetch(
            `${supabaseUrl}/rest/v1/models?select=handle,id,updated_at&is_active=eq.true&order=is_featured.desc,updated_at.desc`,
            {
              headers: {
                apikey: supabaseAnonKey,
                Authorization: `Bearer ${supabaseAnonKey}`,
              },
            }
          );

          if (res.ok) {
            const models = await res.json();
            creatorUrls = models
              .map((m) => {
                const slug = encodeURIComponent(
                  (m.handle && m.handle.trim()) || m.id
                );
                const lastmod = m.updated_at
                  ? new Date(m.updated_at).toISOString().split('T')[0]
                  : new Date().toISOString().split('T')[0];

                return `
  <url>
    <loc>${origin}/creator/${slug}</loc>
    <lastmod>${lastmod}</lastmod>
    <changefreq>weekly</changefreq>
    <priority>0.85</priority>
  </url>
  <url>
    <loc>${origin}/creator/${slug}/photos</loc>
    <lastmod>${lastmod}</lastmod>
    <changefreq>weekly</changefreq>
    <priority>0.70</priority>
  </url>
  <url>
    <loc>${origin}/creator/${slug}/videos</loc>
    <lastmod>${lastmod}</lastmod>
    <changefreq>weekly</changefreq>
    <priority>0.70</priority>
  </url>`;
              })
              .join('');
          }
        } catch (_) {}
      }

      const today = new Date().toISOString().split('T')[0];
      const xml = `<?xml version="1.0" encoding="UTF-8"?>
<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">
  <url>
    <loc>${origin}/</loc>
    <lastmod>${today}</lastmod>
    <changefreq>daily</changefreq>
    <priority>1.0</priority>
  </url>${creatorUrls}
</urlset>`;

      return new Response(xml, {
        headers: {
          'Content-Type': 'application/xml; charset=utf-8',
          'Cache-Control': 'public, max-age=3600',
        },
      });
    }

    // 3. Serve static build assets; fallback to /index.html for SPA routes (/creator/:slug)
    const assetResponse = await env.ASSETS.fetch(request);
    if (assetResponse.status === 404 && !url.pathname.includes('.')) {
      return env.ASSETS.fetch(new Request(`${url.origin}/index.html`, request));
    }
    return assetResponse;
  },
};