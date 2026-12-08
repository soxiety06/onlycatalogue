import fs from 'node:fs';
import path from 'node:path';

const envPath = path.resolve('env.local.json');
const fileEnv = fs.existsSync(envPath)
  ? JSON.parse(fs.readFileSync(envPath, 'utf8'))
  : {};

const SUPABASE_URL = (
  process.env.SUPABASE_URL ||
  fileEnv.SUPABASE_URL ||
  'https://trecemrjkjdiewnjmyzt.supabase.co'
).replace(/\/+$/, '');

const rawServiceKey = (
  process.env.SUPABASE_SERVICE_ROLE_KEY ||
  fileEnv.SUPABASE_SERVICE_ROLE_KEY ||
  ''
).trim();

const validServiceKey =
  rawServiceKey && !rawServiceKey.includes('your_service_role_key')
    ? rawServiceKey
    : '';

const SUPABASE_KEY =
  validServiceKey ||
  (
    process.env.SUPABASE_ANON_KEY ||
    fileEnv.SUPABASE_ANON_KEY ||
    'sb_publishable_gNa-d2iPP5vty2og8n9iJA_--12s_kw'
  ).trim();

const R2_UPLOAD_SECRET = (
  process.env.R2_UPLOAD_SECRET ||
  fileEnv.R2_UPLOAD_SECRET ||
  ''
).trim();

const R2_API_BASE_URL = (
  process.env.R2_API_BASE_URL ||
  fileEnv.R2_API_BASE_URL ||
  'https://onlycatalogue.com'
).replace(/\/+$/, '');

if (!SUPABASE_URL || !SUPABASE_KEY || !R2_UPLOAD_SECRET) {
  console.error(
    'Missing required credentials. Ensure R2_UPLOAD_SECRET is set in env.local.json or $env:R2_UPLOAD_SECRET.'
  );
  process.exit(1);
}

// Legacy JWT keys (eyJ...) require both apikey + Authorization: Bearer;
// New sb_publishable_ / sb_secret_ keys only accept apikey.
const sbHeaders = {
  apikey: SUPABASE_KEY,
  ...(SUPABASE_KEY.startsWith('eyJ')
    ? { Authorization: `Bearer ${SUPABASE_KEY}` }
    : {}),
  'Content-Type': 'application/json',
};

function isSupabaseStorageUrl(url) {
  return typeof url === 'string' && url.includes('.supabase.co/storage/v1/object/');
}

function guessContentType(url, fallbackType = 'application/octet-stream') {
  const clean = url.split('?')[0].toLowerCase();
  if (clean.endsWith('.jpg') || clean.endsWith('.jpeg')) return 'image/jpeg';
  if (clean.endsWith('.png')) return 'image/png';
  if (clean.endsWith('.webp')) return 'image/webp';
  if (clean.endsWith('.gif')) return 'image/gif';
  if (clean.endsWith('.avif')) return 'image/avif';
  if (clean.endsWith('.mp4')) return 'video/mp4';
  if (clean.endsWith('.mov')) return 'video/quicktime';
  if (clean.endsWith('.webm')) return 'video/webm';
  return fallbackType;
}

function extractFilename(url, fallbackName) {
  try {
    const pathname = new URL(url).pathname;
    const base = decodeURIComponent(path.posix.basename(pathname));
    return base.replace(/[^a-zA-Z0-9._-]/g, '_') || fallbackName;
  } catch {
    return fallbackName;
  }
}

async function transferUrlToR2(sourceUrl, storageKey) {
  const downloadRes = await fetch(sourceUrl);
  if (!downloadRes.ok) {
    throw new Error(`Failed to download ${sourceUrl} (${downloadRes.status})`);
  }

  const arrayBuffer = await downloadRes.arrayBuffer();
  const bytes = Buffer.from(arrayBuffer);
  const contentType =
    downloadRes.headers.get('content-type') || guessContentType(sourceUrl);

  const uploadRes = await fetch(`${R2_API_BASE_URL}/api/r2/upload`, {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${R2_UPLOAD_SECRET}`,
      'Content-Type': contentType,
      'X-Storage-Key': storageKey,
    },
    body: bytes,
  });

  if (!uploadRes.ok) {
    const errText = await uploadRes.text();
    throw new Error(`R2 upload failed (${uploadRes.status}): ${errText}`);
  }

  const data = await uploadRes.json();
  if (!data.publicUrl) {
    throw new Error('R2 Worker response did not include publicUrl');
  }
  return data.publicUrl;
}

async function sbSelect(table, columns) {
  const res = await fetch(`${SUPABASE_URL}/rest/v1/${table}?select=${columns}`, {
    headers: sbHeaders,
  });
  if (!res.ok) {
    throw new Error(`Supabase select ${table} failed (${res.status}): ${await res.text()}`);
  }
  return res.json();
}

async function sbPatch(table, id, payload) {
  const res = await fetch(`${SUPABASE_URL}/rest/v1/${table}?id=eq.${encodeURIComponent(id)}`, {
    method: 'PATCH',
    headers: {
      ...sbHeaders,
      Prefer: 'return=minimal',
    },
    body: JSON.stringify(payload),
  });
  if (!res.ok) {
    throw new Error(`Supabase update ${table}/${id} failed (${res.status}): ${await res.text()}`);
  }
}

async function migrateCovers() {
  console.log('\n--- Scanning models table for Supabase cover URLs ---');
  const models = await sbSelect('models', 'id,handle,cover_front_url,cover_back_url');
  let updatedCount = 0;

  for (const model of models) {
    const updates = {};

    if (isSupabaseStorageUrl(model.cover_front_url)) {
      const fileName = extractFilename(model.cover_front_url, 'front.jpg');
      const key = `covers/${model.id}/migrated_${fileName}`;
      console.log(`Uploading front cover for @${model.handle || model.id} -> ${key}`);
      updates.cover_front_url = await transferUrlToR2(model.cover_front_url, key);
    }

    if (isSupabaseStorageUrl(model.cover_back_url)) {
      const fileName = extractFilename(model.cover_back_url, 'back.jpg');
      const key = `covers/${model.id}/migrated_${fileName}`;
      console.log(`Uploading back cover for @${model.handle || model.id} -> ${key}`);
      updates.cover_back_url = await transferUrlToR2(model.cover_back_url, key);
    }

    if (Object.keys(updates).length > 0) {
      await sbPatch('models', model.id, updates);
      updatedCount++;
    }
  }

  console.log(`Models updated: ${updatedCount}`);
}

async function migrateMediaItems() {
  console.log('\n--- Scanning media_items table for Supabase media URLs ---');
  const items = await sbSelect('media_items', 'id,model_id,media_type,media_url,thumbnail_url');
  let updatedCount = 0;

  for (const item of items) {
    const updates = {};
    const folder = item.media_type === 'video' ? 'videos' : 'photos';
    let migratedMainUrl = null;

    if (isSupabaseStorageUrl(item.media_url)) {
      const fileName = extractFilename(
        item.media_url,
        item.media_type === 'video' ? 'video.mp4' : 'photo.jpg'
      );
      const key = `media/${item.model_id}/${folder}/migrated_${fileName}`;
      console.log(`Uploading ${item.media_type} (${item.id}) -> ${key}`);
      migratedMainUrl = await transferUrlToR2(item.media_url, key);
      updates.media_url = migratedMainUrl;
    }

    if (isSupabaseStorageUrl(item.thumbnail_url)) {
      if (item.thumbnail_url === item.media_url && migratedMainUrl) {
        updates.thumbnail_url = migratedMainUrl;
      } else {
        const thumbName = extractFilename(item.thumbnail_url, 'thumb.jpg');
        const thumbKey = `media/${item.model_id}/${folder}/migrated_thumb_${thumbName}`;
        console.log(`Uploading thumbnail (${item.id}) -> ${thumbKey}`);
        updates.thumbnail_url = await transferUrlToR2(item.thumbnail_url, thumbKey);
      }
    }

    if (Object.keys(updates).length > 0) {
      await sbPatch('media_items', item.id, updates);
      updatedCount++;
    }
  }

  console.log(`Media items updated: ${updatedCount}`);
}

(async () => {
  try {
    await migrateCovers();
    await migrateMediaItems();
    console.log('\nMigration complete. All Supabase Storage URLs have been moved to Cloudflare R2.');
  } catch (err) {
    console.error('\nMigration halted:', err.message);
    process.exit(1);
  }
})();