const ORIGIN = "https://onlycatalogue.com";

const TIER1_COUNTRIES = new Set([
  "US", "CA", "GB", "AU", "NZ", "DE", "FR", "NL", "SE", "NO", "DK", "CH",
]);

const R2_CORS_HEADERS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Access-Control-Allow-Headers": "Content-Type, Authorization, X-Storage-Key",
};

const LIVE_CAMS_CORS_HEADERS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Methods": "GET, OPTIONS",
  "Access-Control-Allow-Headers": "Content-Type",
};

const VIDEO_EXT_RE =
  /\.(mp4|m4v|mov|webm|mkv|avi|wmv|flv|3gp|3g2|ogv|ogg|mpeg|mpg|mpe|ts|m2ts|mts|vob|f4v|m3u8)$/i;

function detectIsVideo(contentType, fileName, forceMediaType) {
  if (forceMediaType === "video") return true;
  if (forceMediaType === "photo") return false;
  const ct = (contentType || "").toLowerCase();
  if (
    ct.startsWith("video/") ||
    ct.includes("mpegurl") ||
    ct.includes("x-matroska") ||
    ct.includes("x-msvideo") ||
    ct.includes("quicktime")
  ) {
    return true;
  }
  return VIDEO_EXT_RE.test(fileName || "");
}

function inferContentTypeFromName(fileName, isVideo) {
  const lower = (fileName || "").toLowerCase();
  if (lower.endsWith(".mp4") || lower.endsWith(".m4v")) return "video/mp4";
  if (lower.endsWith(".mov")) return "video/quicktime";
  if (lower.endsWith(".webm")) return "video/webm";
  if (lower.endsWith(".mkv")) return "video/x-matroska";
  if (lower.endsWith(".avi")) return "video/x-msvideo";
  if (lower.endsWith(".wmv")) return "video/x-ms-wmv";
  if (lower.endsWith(".flv")) return "video/x-flv";
  if (lower.endsWith(".3gp")) return "video/3gpp";
  if (lower.endsWith(".ogv") || lower.endsWith(".ogg")) return "video/ogg";
  if (lower.endsWith(".ts") || lower.endsWith(".m2ts") || lower.endsWith(".mts")) {
    return "video/mp2t";
  }
  if (lower.endsWith(".m3u8")) return "application/vnd.apple.mpegurl";
  if (lower.endsWith(".png")) return "image/png";
  if (lower.endsWith(".webp")) return "image/webp";
  if (lower.endsWith(".gif")) return "image/gif";
  if (lower.endsWith(".avif")) return "image/avif";
  if (lower.endsWith(".jpg") || lower.endsWith(".jpeg")) return "image/jpeg";
  return isVideo ? "video/mp4" : "image/jpeg";
}

function r2JsonResponse(data, status = 200) {
  return new Response(JSON.stringify(data), {
    status,
    headers: {
      "Content-Type": "application/json",
      ...R2_CORS_HEADERS,
    },
  });
}

function isR2Authorized(request, env) {
  const authHeader = request.headers.get("Authorization") || "";
  const token = authHeader.startsWith("Bearer ")
    ? authHeader.slice(7).trim()
    : "";
  return Boolean(env.R2_UPLOAD_SECRET) && token === env.R2_UPLOAD_SECRET;
}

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

function extractGoogleDriveTarget(rawUrl) {
  const trimmed = (rawUrl || "").trim();

  // Check folder link first: /drive/folders/FOLDER_ID or /folders/FOLDER_ID
  const folderMatch = trimmed.match(/\/folders\/([a-zA-Z0-9_-]{10,})/);
  if (folderMatch && folderMatch[1]) {
    return { type: "folder", id: folderMatch[1] };
  }

  // Check file link: /file/d/FILE_ID, ?id=FILE_ID, or /d/FILE_ID
  const filePatterns = [
    /\/file\/d\/([a-zA-Z0-9_-]{10,})/,
    /[?&]id=([a-zA-Z0-9_-]{10,})/,
    /\/d\/([a-zA-Z0-9_-]{10,})/,
  ];
  for (const pattern of filePatterns) {
    const match = trimmed.match(pattern);
    if (match && match[1]) {
      return { type: "file", id: match[1] };
    }
  }

  return null;
}

async function listPublicGoogleDriveFolder(folderId, apiKey) {
  // 1. Preferred: Official Google Drive v3 API if GOOGLE_DRIVE_API_KEY is configured
  if (apiKey) {
    const query = encodeURIComponent(
      `'${folderId}' in parents and trashed = false and (mimeType contains 'image/' or mimeType contains 'video/')`
    );
    const fields = encodeURIComponent("files(id,name,mimeType)");
    const apiUrl = `https://www.googleapis.com/drive/v3/files?q=${query}&fields=${fields}&pageSize=100&supportsAllDrives=true&includeItemsFromAllDrives=true&key=${encodeURIComponent(apiKey)}`;
    const res = await fetch(apiUrl);
    if (res.ok) {
      const data = await res.json();
      return (data.files || []).map((f) => ({
        id: f.id,
        name: f.name || f.id,
        mimeType: f.mimeType || "",
      }));
    }
  }

  // 2. Fallback: Parse public folder HTML (works without API key for public folders)
  const folderUrl = `https://drive.google.com/drive/folders/${encodeURIComponent(folderId)}?usp=sharing`;
  const res = await fetch(folderUrl, {
    headers: {
      "User-Agent":
        "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36",
    },
  });

  if (!res.ok) {
    throw new Error(
      `Cannot access Google Drive folder (HTTP ${res.status}). Ensure sharing is set to "Anyone with the link".`
    );
  }

  const html = await res.text();
  const discovered = new Map();

  const entryRegex =
    /\["([a-zA-Z0-9_-]{25,45})",\["[^"]*"\],"([^"\\]+(?:\.[a-zA-Z0-9]{2,5}))","((?:image|video)\/[^"]+)"/g;
  let match;
  while ((match = entryRegex.exec(html)) !== null) {
    const [, id, name, mimeType] = match;
    if (id !== folderId && !discovered.has(id)) {
      discovered.set(id, { id, name, mimeType });
    }
  }

  if (discovered.size === 0) {
    const idRegex = /data-id="([a-zA-Z0-9_-]{25,45})"/g;
    while ((match = idRegex.exec(html)) !== null) {
      const id = match[1];
      if (id !== folderId && !discovered.has(id)) {
        discovered.set(id, { id, name: id, mimeType: "" });
      }
    }
  }

  if (discovered.size === 0) {
    throw new Error(
      'No public photos or videos found in this Google Drive folder. Verify the folder is shared as "Anyone with the link", or add GOOGLE_DRIVE_API_KEY to your Worker secrets.'
    );
  }

  return Array.from(discovered.values());
}

async function fetchPublicGoogleDriveFile(fileId) {
  const baseDownloadUrl = `https://drive.usercontent.google.com/download?id=${encodeURIComponent(fileId)}&export=download&confirm=t`;
  let res = await fetch(baseDownloadUrl, {
    redirect: "follow",
    headers: {
      "User-Agent": "Mozilla/5.0 (compatible; OnlyCatalogueImporter/1.0)",
    },
  });

  const contentType = (res.headers.get("content-type") || "").toLowerCase();

  if (contentType.includes("text/html")) {
    const html = await res.text();
    const confirmMatch =
      html.match(/confirm=([0-9A-Za-z_-]+)/) ||
      html.match(/name="confirm"\s+value="([^"]+)"/);
    const uuidMatch = html.match(/name="uuid"\s+value="([^"]+)"/);

    if (confirmMatch) {
      let retryUrl = `https://drive.usercontent.google.com/download?id=${encodeURIComponent(fileId)}&export=download&confirm=${encodeURIComponent(confirmMatch[1])}`;
      if (uuidMatch) {
        retryUrl += `&uuid=${encodeURIComponent(uuidMatch[1])}`;
      }
      res = await fetch(retryUrl, {
        redirect: "follow",
        headers: {
          "User-Agent": "Mozilla/5.0 (compatible; OnlyCatalogueImporter/1.0)",
        },
      });
    } else {
      throw new Error(
        `File ${fileId} is private or requires login ("Anyone with the link" required).`
      );
    }
  }

  if (!res.ok) {
    throw new Error(
      `Google Drive download failed for ${fileId} (HTTP ${res.status})`
    );
  }

  const finalType = (
    res.headers.get("content-type") || "application/octet-stream"
  ).toLowerCase();
  if (finalType.includes("text/html")) {
    throw new Error(`File ${fileId} is not publicly accessible.`);
  }

  const disposition = res.headers.get("content-disposition") || "";
  const utf8Name = disposition.match(/filename\*=UTF-8''([^;]+)/i);
  const plainName = disposition.match(/filename="?([^";]+)"?/i);
  const rawName = utf8Name
    ? decodeURIComponent(utf8Name[1])
    : plainName
      ? plainName[1]
      : `${fileId}`;

  return {
    response: res,
    contentType: finalType,
    fileName: rawName.replace(/[^a-zA-Z0-9._-]/g, "_"),
  };
}

async function storeStreamToR2({
  env,
  body,
  contentType,
  fileName,
  modelId,
  forceMediaType,
}) {
  if (!env.MEDIA_BUCKET) {
    throw new Error("MEDIA_BUCKET R2 binding is not configured.");
  }

  const isVideo = detectIsVideo(contentType, fileName, forceMediaType);
  const mediaType = isVideo ? "video" : "photo";
  const folder = isVideo ? "videos" : "photos";
  const safeName = fileName.includes(".")
    ? fileName
    : `${fileName}.${isVideo ? "mp4" : "jpg"}`;
  const storageKey = `media/${modelId}/${folder}/${Date.now()}_${Math.random().toString(36).slice(2, 7)}_${safeName}`;

  const resolvedContentType =
    contentType &&
    contentType !== "application/octet-stream" &&
    contentType !== "binary/octet-stream"
      ? contentType
      : inferContentTypeFromName(safeName, isVideo);

  await env.MEDIA_BUCKET.put(storageKey, body, {
    httpMetadata: {
      contentType: resolvedContentType,
      cacheControl: "public, max-age=31536000, immutable",
    },
  });

  const publicBase = (
    env.R2_PUBLIC_BASE_URL ||
    "https://pub-1ddfad77bfb24669b12fc88735b5f0a.r2.dev"
  ).replace(/\/+$/, "");

  return {
    key: storageKey,
    publicUrl: `${publicBase}/${storageKey}`,
    mediaType,
    fileName: safeName,
  };
}

function normalizeChaturbateRooms(rawRooms, activeWm, track) {
  return (Array.isArray(rawRooms) ? rawRooms : []).map((r) => {
    const username = (r.username || "").trim();
    const rawChatUrl = (r.chat_room_url || "").trim();
    const fallbackUrl = username
      ? `https://chaturbate.com/${encodeURIComponent(username)}/?wm=${encodeURIComponent(activeWm)}&track=${encodeURIComponent(track || "onlycatalogue")}`
      : "";

    return {
      username,
      displayName: (r.display_name || username).toString(),
      age: r.age || null,
      gender: (r.gender || "f").toString(),
      isHd: Boolean(r.is_hd),
      numUsers: Number(r.num_users || 0),
      roomSubject: (r.room_subject || "").toString(),
      tags: Array.isArray(r.tags) ? r.tags.slice(0, 6) : [],
      imageUrl: (
        r.image_url ||
        r.image_url_360x270 ||
        r.image_url_240x180 ||
        ""
      ).toString(),
      chatRoomUrl: rawChatUrl || fallbackUrl,
      location: (r.location || "").toString(),
      secondsOnline: Number(r.seconds_online || 0),
    };
  });
}

async function fetchChaturbateBatch({
  activeWm,
  clientIp,
  gender,
  tag,
  track,
  limit,
}) {
  const cbUrl = new URL(
    "https://chaturbate.com/api/public/affiliates/onlinerooms/"
  );
  cbUrl.searchParams.set("wm", activeWm);
  cbUrl.searchParams.set("limit", String(limit));
  if (track) {
    cbUrl.searchParams.set("track", track);
  }
  if (gender && gender !== "all") {
    cbUrl.searchParams.set("gender", gender);
  }
  if (tag) {
    cbUrl.searchParams.set("tag", tag);
  }
  if (clientIp && clientIp !== "request_ip") {
    cbUrl.searchParams.set("client_ip", clientIp);
  }

  const cbRes = await fetch(cbUrl.toString(), {
    headers: {
      "User-Agent": "OnlyCatalogueLiveDirectory/1.0",
      Accept: "application/json",
    },
  });

  if (!cbRes.ok) {
    throw new Error(`Chaturbate API returned HTTP ${cbRes.status}`);
  }

  const payload = await cbRes.json();
  if (Array.isArray(payload)) return payload;
  if (Array.isArray(payload?.results)) return payload.results;
  return [];
}

export default {
  async fetch(request, env, ctx) {
    const url = new URL(request.url);
    const origin = ORIGIN;

    // 1. Handle R2 CORS Preflight
    if (request.method === "OPTIONS" && url.pathname.startsWith("/api/r2/")) {
      return new Response(null, { status: 204, headers: R2_CORS_HEADERS });
    }

    if (request.method === "OPTIONS" && url.pathname === "/api/live-cams") {
      return new Response(null, {
        status: 204,
        headers: LIVE_CAMS_CORS_HEADERS,
      });
    }

    // 2. Upload Binary Media to R2 (POST /api/r2/upload)
    if (url.pathname === "/api/r2/upload" && request.method === "POST") {
      if (!isR2Authorized(request, env)) {
        return r2JsonResponse({ error: "Unauthorized" }, 401);
      }

      if (!env.MEDIA_BUCKET) {
        return r2JsonResponse(
          { error: "MEDIA_BUCKET R2 binding is not configured." },
          500
        );
      }

      const rawKey = request.headers.get("X-Storage-Key") || "";
      const storageKey = rawKey.replace(/^\/+/, "").replace(/\.\./g, "");
      if (!storageKey) {
        return r2JsonResponse({ error: "Missing X-Storage-Key header" }, 400);
      }

      const rawContentType =
        request.headers.get("Content-Type") || "application/octet-stream";
      const isVideo = detectIsVideo(rawContentType, storageKey, null);
      const contentType =
        rawContentType === "application/octet-stream"
          ? inferContentTypeFromName(storageKey, isVideo)
          : rawContentType;

      await env.MEDIA_BUCKET.put(storageKey, request.body, {
        httpMetadata: {
          contentType,
          cacheControl: "public, max-age=31536000, immutable",
        },
      });

      const baseUrl = (
        env.R2_PUBLIC_BASE_URL ||
        "https://pub-1ddfad77bfb24669b12fc88735b5f0a.r2.dev"
      ).replace(/\/+$/, "");

      return r2JsonResponse({
        key: storageKey,
        publicUrl: `${baseUrl}/${storageKey}`,
      });
    }

    // 3. Direct URL Import to R2 (POST /api/r2/import-url)
    if (url.pathname === "/api/r2/import-url" && request.method === "POST") {
      if (!isR2Authorized(request, env)) {
        return r2JsonResponse({ error: "Unauthorized" }, 401);
      }

      try {
        const { sourceUrl, modelId, forceMediaType } = await request.json();
        const parsed = new URL(sourceUrl);
        if (parsed.protocol !== "http:" && parsed.protocol !== "https:") {
          throw new Error("Only HTTP/HTTPS URLs are supported.");
        }

        const res = await fetch(parsed.toString(), {
          redirect: "follow",
          headers: {
            "User-Agent": "Mozilla/5.0 (compatible; OnlyCatalogueImporter/1.0)",
          },
        });
        if (!res.ok) {
          throw new Error(`Remote server returned HTTP ${res.status}`);
        }

        const contentType = (
          res.headers.get("content-type") || "application/octet-stream"
        ).toLowerCase();
        if (contentType.includes("text/html")) {
          throw new Error(
            "URL returned an HTML webpage instead of a direct photo/video file."
          );
        }

        const pathBase = decodeURIComponent(
          parsed.pathname.split("/").filter(Boolean).pop() || `url_${Date.now()}`
        ).replace(/[^a-zA-Z0-9._-]/g, "_");

        const stored = await storeStreamToR2({
          env,
          body: res.body,
          contentType,
          fileName: pathBase,
          modelId,
          forceMediaType,
        });

        return r2JsonResponse({ items: [stored], errors: [] });
      } catch (err) {
        return r2JsonResponse(
          { error: err.message || "URL import failed" },
          400
        );
      }
    }

    // 4. Google Drive File OR Folder Import to R2 (POST /api/r2/import-gdrive)
    if (url.pathname === "/api/r2/import-gdrive" && request.method === "POST") {
      if (!isR2Authorized(request, env)) {
        return r2JsonResponse({ error: "Unauthorized" }, 401);
      }

      try {
        const { driveUrl, modelId, forceMediaType } = await request.json();
        const target = extractGoogleDriveTarget(driveUrl);
        if (!target) {
          return r2JsonResponse(
            { error: `Invalid Google Drive file or folder link: ${driveUrl}` },
            400
          );
        }

        if (target.type === "file") {
          const { response, contentType, fileName } =
            await fetchPublicGoogleDriveFile(target.id);
          const stored = await storeStreamToR2({
            env,
            body: response.body,
            contentType,
            fileName,
            modelId,
            forceMediaType,
          });
          return r2JsonResponse({ items: [stored], errors: [] });
        }

        // target.type === "folder"
        const folderFiles = await listPublicGoogleDriveFolder(
          target.id,
          env.GOOGLE_DRIVE_API_KEY
        );
        const items = [];
        const errors = [];

        for (const f of folderFiles) {
          try {
            const { response, contentType, fileName } =
              await fetchPublicGoogleDriveFile(f.id);
            const stored = await storeStreamToR2({
              env,
              body: response.body,
              contentType: f.mimeType || contentType,
              fileName: f.name || fileName,
              modelId,
              forceMediaType,
            });
            items.push(stored);
          } catch (fileErr) {
            errors.push(`${f.name || f.id}: ${fileErr.message}`);
          }
        }

        if (items.length === 0) {
          return r2JsonResponse(
            {
              error:
                errors[0] ||
                "No photos or videos could be imported from that Google Drive folder.",
            },
            400
          );
        }

        return r2JsonResponse({ items, errors });
      } catch (err) {
        return r2JsonResponse(
          { error: err.message || "Google Drive import failed" },
          400
        );
      }
    }

    // 5. Delete Media Objects from R2 (POST /api/r2/delete)
    if (url.pathname === "/api/r2/delete" && request.method === "POST") {
      if (!isR2Authorized(request, env)) {
        return r2JsonResponse({ error: "Unauthorized" }, 401);
      }

      if (!env.MEDIA_BUCKET) {
        return r2JsonResponse(
          { error: "MEDIA_BUCKET R2 binding is not configured." },
          500
        );
      }

      const body = await request.json().catch(() => null);
      const keys = Array.isArray(body?.keys)
        ? body.keys
            .map((k) => String(k).replace(/^\/+/, "").replace(/\.\./g, ""))
            .filter(Boolean)
        : [];

      if (keys.length > 0) {
        await env.MEDIA_BUCKET.delete(keys);
      }

      return r2JsonResponse({ deleted: keys.length });
    }

    // 5.5. Chaturbate Affiliate Live Rooms Feed (GET /api/live-cams)
    if (url.pathname === "/api/live-cams" && request.method === "GET") {
      const country = (request.cf?.country || "US").toUpperCase();
      const clientIp =
        request.headers.get("CF-Connecting-IP") ||
        request.headers.get("X-Forwarded-For")?.split(",")[0]?.trim() ||
        "";

      const gender = (url.searchParams.get("gender") || "f").toLowerCase();
      const tag = (url.searchParams.get("tag") || "").trim().toLowerCase();
      const track = (url.searchParams.get("track") || "onlycatalogue_home")
        .replace(/[^a-zA-Z0-9_-]/g, "")
        .slice(0, 40);
      const limit = Math.min(
        Math.max(parseInt(url.searchParams.get("limit") || "24", 10) || 24, 1),
        60
      );

      const revShareWm = (env.CHATURBATE_WM_CODE || "rAYdK").trim();
      const ppsWm = (env.CHATURBATE_PPS_WM_CODE || "").trim();
      const activeWm =
        !TIER1_COUNTRIES.has(country) && ppsWm ? ppsWm : revShareWm;

      const cacheKeyUrl = new URL(request.url);
      cacheKeyUrl.searchParams.set("_cc", country);
      cacheKeyUrl.searchParams.set("_wm", activeWm);
      const cacheKey = new Request(cacheKeyUrl.toString(), { method: "GET" });
      const cache = caches.default;
      const cached = await cache.match(cacheKey);
      if (cached) {
        return cached;
      }

      try {
        let rawRooms = await fetchChaturbateBatch({
          activeWm,
          clientIp,
          gender,
          tag,
          track,
          limit,
        });

        // If a tag filter returns 0 rooms, fall back to unfiltered gender rooms so grid stays populated
        if (rawRooms.length === 0 && tag) {
          rawRooms = await fetchChaturbateBatch({
            activeWm,
            clientIp,
            gender,
            tag: "",
            track,
            limit,
          });
        }

        const rooms = normalizeChaturbateRooms(rawRooms, activeWm, track);

        const response = new Response(
          JSON.stringify({
            country,
            count: rooms.length,
            rooms,
          }),
          {
            status: 200,
            headers: {
              "Content-Type": "application/json",
              "Cache-Control": "public, max-age=60",
              ...LIVE_CAMS_CORS_HEADERS,
            },
          }
        );

        ctx.waitUntil(cache.put(cacheKey, response.clone()));
        return response;
      } catch (err) {
        return new Response(
          JSON.stringify({
            rooms: [],
            error: err.message || "Unable to fetch live rooms.",
          }),
          {
            status: 502,
            headers: {
              "Content-Type": "application/json",
              ...LIVE_CAMS_CORS_HEADERS,
            },
          }
        );
      }
    }

    // 6. Dynamic /sitemap.xml pulling all active creator slugs from Supabase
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

    // 7. Serve static Flutter Web assets & SPA fallback for client routes
    let response = await env.ASSETS.fetch(request);
    if (response.status === 404 && !url.pathname.includes(".")) {
      response = await env.ASSETS.fetch(
        new Request(`${origin}/index.html`, request)
      );
    }

    // 8. Inject creator-specific SEO tags for /creator/:slug(/photos|/videos)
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