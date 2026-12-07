const ORIGIN = "https://onlycatalogue.com";

function escapeHtml(str) {
  return String(str ?? "")
    .replace(/&/g, String.fromCharCode(38, 97, 109, 112, 59))
    .replace(/</g, String.fromCharCode(38, 108, 116, 59))
    .replace(/>/g, String.fromCharCode(38, 103, 116, 59))
    .replace(/"/g, String.fromCharCode(38, 113, 117, 111, 116, 59))
    .replace(/'/g, String.fromCharCode(38, 35, 51, 57, 59));
}

function compactText(raw, maxLen = 160) {
  const cleaned = String(raw ?? "")
    .replace(/\s+/g, " ")
    .trim();
  if (cleaned.length <= maxLen) return cleaned;
  return `${cleaned.slice(0, maxLen - 1).trimEnd()}…`;
}

async function fetchCreatorBySlug(env, rawSlug) {
  if (!env.SUPABASE_URL || !env.SUPABASE_ANON_KEY) return null;
  const cleanHandle = decodeURIComponent(rawSlug)
    .replace(/^@/, "")
    .trim();
  if (!cleanHandle) return null;

  const isUuid =
    /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(
      cleanHandle
    );

  const filter = isUuid
    ? `id=eq.${encodeURIComponent(cleanHandle)}`
    : `handle=ilike.${encodeURIComponent(cleanHandle)}`;

  const res = await fetch(
    `${env.SUPABASE_URL}/rest/v1/models?select=display_name,handle,bio,cover_front_url,rating_avg,rating_count&is_active=eq.true&${filter}&limit=1`,
    {
      headers: {
        apikey: env.SUPABASE_ANON_KEY,
        Authorization: `Bearer ${env.SUPABASE_ANON_KEY}`,
      },
    }
  );
  if (!res.ok) return null;
  const rows = await res.json();
  return Array.isArray(rows) && rows.length > 0 ? rows[0] : null;
}

class SeoRewriter {
  constructor(meta) {
    this.meta = meta;
    this.injectedHeadTags = false;
  }

  element(el) {
    const tag = el.tagName.toLowerCase();

    if (tag === "title") {
      el.setInnerContent(this.meta.title);
      return;
    }

    if (tag === "link" && el.getAttribute("rel") === "canonical") {
      el.setAttribute("href", this.meta.canonicalUrl);
      return;
    }

    if (tag === "meta") {
      const name = (el.getAttribute("name") || "").toLowerCase();
      const prop = (el.getAttribute("property") || "").toLowerCase();

      if (name === "description") {
        el.setAttribute("content", this.meta.description);
      } else if (prop === "og:title") {
        el.setAttribute("content", this.meta.title);
      } else if (prop === "og:description") {
        el.setAttribute("content", this.meta.description);
      } else if (prop === "og:url") {
        el.setAttribute("content", this.meta.canonicalUrl);
      } else if (prop === "og:image" && this.meta.imageUrl) {
        el.setAttribute("content", this.meta.imageUrl);
      } else if (prop === "og:type") {
        el.setAttribute("content", "profile");
      }
    }

    if (tag === "head" && !this.injectedHeadTags) {
      this.injectedHeadTags = true;
      const twitterImage = this.meta.imageUrl
        ? `<meta name="twitter:image" content="${escapeHtml(this.meta.imageUrl)}">`
        : "";
      const ogImageFallback = this.meta.imageUrl
        ? `<meta property="og:image" content="${escapeHtml(this.meta.imageUrl)}">`
        : "";

      el.append(
        `
  ${ogImageFallback}
  <meta name="twitter:card" content="summary_large_image">
  <meta name="twitter:title" content="${escapeHtml(this.meta.title)}">
  <meta name="twitter:description" content="${escapeHtml(this.meta.description)}">
  ${twitterImage}
  <script type="application/ld+json">${JSON.stringify(this.meta.jsonLd)}</script>`,
        { html: true }
      );
    }
  }
}

export default {
  async fetch(request, env, ctx) {
    const url = new URL(request.url);
    const origin = ORIGIN;

    // 1. Dynamic /sitemap.xml pulling all active creator slugs from Supabase (unchanged)
    if (url.pathname === "/sitemap.xml") {
      const today = new Date().toISOString().slice(0, 10);
      const urls = [
        {
          loc: `${origin}/`,
          lastmod: today,
          changefreq: "daily",
          priority: "1.0",
        },
      ];

      if (env.SUPABASE_URL && env.SUPABASE_ANON_KEY) {
        try {
          const res = await fetch(
            `${env.SUPABASE_URL}/rest/v1/models?select=handle,updated_at&is_active=eq.true&order=updated_at.desc`,
            {
              headers: {
                apikey: env.SUPABASE_ANON_KEY,
                Authorization: `Bearer ${env.SUPABASE_ANON_KEY}`,
              },
            }
          );

          if (res.ok) {
            const models = await res.json();
            for (const m of models) {
              const handle = (m.handle || "").trim();
              if (!handle) continue;
              const slug = encodeURIComponent(handle);
              const lastmod = m.updated_at
                ? new Date(m.updated_at).toISOString().slice(0, 10)
                : today;

              urls.push(
                {
                  loc: `${origin}/creator/${slug}`,
                  lastmod,
                  changefreq: "weekly",
                  priority: "0.9",
                },
                {
                  loc: `${origin}/creator/${slug}/photos`,
                  lastmod,
                  changefreq: "weekly",
                  priority: "0.8",
                },
                {
                  loc: `${origin}/creator/${slug}/videos`,
                  lastmod,
                  changefreq: "weekly",
                  priority: "0.8",
                }
              );
            }
          }
        } catch (err) {
          console.error("Sitemap Supabase fetch error:", err);
        }
      }

      const xml = `<?xml version="1.0" encoding="UTF-8"?>
<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">
${urls
  .map(
    (u) => `  <url>
    <loc>${u.loc}</loc>
    <lastmod>${u.lastmod}</lastmod>
    <changefreq>${u.changefreq}</changefreq>
    <priority>${u.priority}</priority>
  </url>`
  )
  .join("\n")}
</urlset>`;

      return new Response(xml, {
        status: 200,
        headers: {
          "Content-Type": "application/xml; charset=utf-8",
          "Cache-Control": "public, max-age=900",
        },
      });
    }

    // 2. Serve static Flutter Web assets & SPA fallback for client routes (unchanged)
    let response = await env.ASSETS.fetch(request);
    if (response.status === 404 && !url.pathname.includes(".")) {
      response = await env.ASSETS.fetch(new Request(`${origin}/index.html`, request));
    }

    // 3. Added: Inject creator-specific SEO tags for /creator/:slug(/photos|/videos)
    const creatorMatch = url.pathname.match(
      /^\/creator\/([^/]+?)(?:\/(photos|videos))?\/?$/i
    );
    const contentType = response.headers.get("content-type") || "";

    if (creatorMatch && contentType.includes("text/html")) {
      const rawSlug = creatorMatch[1];
      const subpage = (creatorMatch[2] || "").toLowerCase();

      try {
        const creator = await fetchCreatorBySlug(env, rawSlug);
        if (creator) {
          const name = creator.display_name || rawSlug;
          const handle = creator.handle || rawSlug;
          const safeSlug = encodeURIComponent(handle);
          const suffix = subpage ? `/${subpage}` : "";
          const canonicalUrl = `${origin}/creator/${safeSlug}${suffix}`;

          const sectionLabel =
            subpage === "photos"
              ? "Photo Gallery"
              : subpage === "videos"
              ? "Video Clips & Previews"
              : "Photos, Videos & VIP Profile";

          const title = `${name} (@${handle}) — ${sectionLabel} | Only Catalogue`;
          const description = compactText(
            creator.bio
              ? `${creator.bio} — Explore ${name} (@${handle}) ${sectionLabel.toLowerCase()} on Only Catalogue.`
              : `Browse ${name} (@${handle}) curated photo galleries, video previews, ratings, and exclusive VIP access on Only Catalogue.`,
            160
          );
          const imageUrl = (creator.cover_front_url || "").trim();

          const jsonLd = {
            "@context": "https://schema.org",
            "@type": "ProfilePage",
            url: canonicalUrl,
            mainEntity: {
              "@type": "Person",
              name,
              alternateName: `@${handle}`,
              description,
              ...(imageUrl ? { image: imageUrl } : {}),
              ...(Number(creator.rating_count) > 0
                ? {
                    aggregateRating: {
                      "@type": "AggregateRating",
                      ratingValue: Number(creator.rating_avg).toFixed(1),
                      reviewCount: Number(creator.rating_count),
                      bestRating: "5",
                      worstRating: "1",
                    },
                  }
                : {}),
            },
          };

          const meta = { title, description, canonicalUrl, imageUrl, jsonLd };
          return new HTMLRewriter()
            .on("head", new SeoRewriter(meta))
            .on("title", new SeoRewriter(meta))
            .on("link[rel='canonical']", new SeoRewriter(meta))
            .on("meta", new SeoRewriter(meta))
            .transform(response);
        }
      } catch (err) {
        console.error("Creator SEO injection error:", err);
      }
    }

    return response;
  },
};