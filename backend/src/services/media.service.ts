import { randomUUID } from 'node:crypto';
import sharp from 'sharp';
import type { SupabaseClient } from '@supabase/supabase-js';
import { ApiError } from '../lib/api-error.js';
import { stage3Error } from '../lib/stage3-error.js';
import { mediaColumns, type PageInput } from '../modules/lessons/lesson.schemas.js';

export const imageLimit = 10 * 1024 * 1024;
const bucket = 'lesson-images';
const types = {
  jpeg: { mime: 'image/jpeg', extension: 'jpg' },
  png: { mime: 'image/png', extension: 'png' },
  webp: { mime: 'image/webp', extension: 'webp' },
} as const;
function storageFailure(error: { status?: number | undefined; statusCode?: string | undefined }, download: boolean): ApiError {
  const status = Number(error.statusCode ?? error.status);
  if (status === 413) return new ApiError(413, 'IMAGE_TOO_LARGE', 'Image must be at most 10 MiB.');
  if (status === 415) return new ApiError(415, 'UNSUPPORTED_IMAGE_TYPE', 'Only JPEG, PNG or WebP is supported.');
  if (status === 401 || status === 403) return new ApiError(403, 'MEDIA_ACCESS_DENIED', 'Image access is not permitted.');
  if (download && status === 404) return new ApiError(404, 'MEDIA_NOT_FOUND', 'Image not found.');
  return new ApiError(503, download ? 'MEDIA_UNAVAILABLE' : 'MEDIA_UPLOAD_FAILED', 'Image storage is unavailable.');
}
export async function verifyImage(buffer: Buffer, declaredType: string) {
  if (buffer.length > imageLimit)
    throw new ApiError(413, 'IMAGE_TOO_LARGE', 'Image must be at most 10 MiB.');
  if (!buffer.length) throw new ApiError(422, 'INVALID_IMAGE', 'An image is required.');
  if (!Object.values(types).some(type => type.mime === declaredType))
    throw new ApiError(415, 'UNSUPPORTED_IMAGE_TYPE', 'Only JPEG, PNG or WebP is supported.');
  const signature = buffer.subarray(0, 8).equals(Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]))
    ? 'image/png'
    : buffer[0] === 255 && buffer[1] === 216 && buffer[2] === 255
      ? 'image/jpeg'
      : buffer.toString('ascii', 0, 4) === 'RIFF' && buffer.toString('ascii', 8, 12) === 'WEBP'
        ? 'image/webp'
        : null;
  if (!signature || signature !== declaredType)
    throw new ApiError(422, 'INVALID_IMAGE', 'Only JPEG, PNG or WebP image content is accepted.');
  try {
    const options = { limitInputPixels: 20_000_000, failOn: 'warning' as const, animated: false };
    const metadata = await sharp(buffer, options).metadata();
    if (!metadata.format || !(metadata.format in types) || (metadata.pages ?? 1) > 1)
      throw new Error('Unsupported image');
    const format = metadata.format as keyof typeof types;
    const type = types[format];
    if (declaredType !== type.mime) throw new Error('MIME mismatch');
    // Full decode + re-encode, strips embedded metadata; header sniff alone is insufficient.
    const data = await sharp(buffer, options).rotate().toFormat(format).toBuffer();
    if (data.length > imageLimit)
      throw new ApiError(413, 'IMAGE_TOO_LARGE', 'Decoded image must be at most 10 MiB.');
    return { data, ...type };
  } catch (error) {
    if (error instanceof ApiError) throw error;
    throw new ApiError(
      422,
      'INVALID_IMAGE',
      'Only valid non-animated JPEG, PNG or WebP images are accepted.',
    );
  }
}

export class MediaService {
  async list(client: SupabaseClient, input: PageInput) {
    const from = (input.page - 1) * input.page_size;
    const result = await client
      .from('media_assets')
      .select(mediaColumns, { count: 'exact' })
      .order('created_at', { ascending: false })
      .order('id')
      .range(from, from + input.page_size - 1);
    if (result.error) throw stage3Error(result.error);
    return {
      data: result.data ?? [],
      meta: { page: input.page, page_size: input.page_size, total: result.count ?? 0 },
    };
  }
  async get(client: SupabaseClient, id: string) {
    const { data, error } = await client
      .from('media_assets')
      .select(mediaColumns)
      .eq('id', id)
      .maybeSingle();
    if (error) throw stage3Error(error);
    if (!data || data.bucket_id !== bucket)
      throw new ApiError(404, 'MEDIA_NOT_FOUND', 'Image not found.');
    return data;
  }
  async download(client: SupabaseClient, id: string, admin: boolean) {
    const media = await this.get(client, id);
    if (!admin) {
      const { data, error } = await client
        .from('lessons')
        .select('id')
        .eq('cover_media_id', id)
        .eq('status', 'published')
        .limit(1);
      if (error) throw stage3Error(error);
      if (!data?.length) {
        const refs = await client.from('lesson_content_media').select('lesson_id').eq('media_id', id).limit(1);
        // Before Stage 5.1 approval the relation does not exist; keep legacy
        // cover-only behavior. Other failures must not silently grant access.
        if (refs.error && !['42P01', 'PGRST205'].includes(refs.error.code)) throw stage3Error(refs.error);
        const lessonId = refs.data?.[0]?.lesson_id;
        if (!lessonId) throw new ApiError(404, 'MEDIA_NOT_FOUND', 'Image not found.');
        const published = await client.from('lessons').select('id').eq('id', lessonId).eq('status', 'published').limit(1);
        if (published.error) throw stage3Error(published.error);
        if (!published.data?.length) throw new ApiError(404, 'MEDIA_NOT_FOUND', 'Image not found.');
      }
    }
    const { data, error } = await client.storage.from(bucket).download(media.object_path);
    if (error) throw storageFailure(error, true);
    if (!data)
      throw new ApiError(503, 'MEDIA_UNAVAILABLE', 'Image content is unavailable.');
    if (
      data.size > imageLimit ||
      !Object.values(types).some((type) => type.mime === media.mime_type)
    ) {
      throw new ApiError(503, 'MEDIA_UNAVAILABLE', 'Image content is unavailable.');
    }
    return { data: Buffer.from(await data.arrayBuffer()), mime: String(media.mime_type) };
  }
  async upload(
    client: SupabaseClient,
    userId: string,
    file: { buffer: Buffer; mimetype: string; originalname: string },
  ) {
    const image = await verifyImage(file.buffer, file.mimetype);
    const config = await client.storage.getBucket(bucket);
    if (config.error && String(config.error.statusCode) === '404')
      throw new ApiError(503, 'MEDIA_BUCKET_NOT_FOUND', 'The private lesson-images bucket has not been provisioned.');
    const allowed = config.data?.allowed_mime_types;
    if (
      config.error ||
      !config.data ||
      config.data.public !== false ||
      !config.data.file_size_limit ||
      config.data.file_size_limit > imageLimit ||
      image.data.length > config.data.file_size_limit ||
      !allowed ||
      allowed.length !== 3 ||
      !Object.values(types).every((type) => allowed.includes(type.mime))
    ) {
      throw new ApiError(
        503,
        'MEDIA_BUCKET_UNAVAILABLE',
        'The approved private image bucket is unavailable or misconfigured.',
      );
    }
    const id = randomUUID();
    const path = `lessons/${id}.${image.extension}`;
    const filename =
      file.originalname
        .split(/[\\/]/)
        .at(-1)
        ?.replace(/[\x00-\x1F\x7F]/g, '')
        .trim()
        .slice(0, 255) || `image.${image.extension}`;
    const uploaded = await client.storage
      .from(bucket)
      .upload(path, image.data, { contentType: image.mime, upsert: false, cacheControl: '0' });
    if (uploaded.error) throw storageFailure(uploaded.error, false);
    const row = {
      id,
      bucket_id: bucket,
      object_path: path,
      file_name: filename,
      mime_type: image.mime,
      size_bytes: image.data.length,
      created_by: userId,
    };
    const result = await client.from('media_assets').insert(row).select(mediaColumns).single();
    if (!result.error && result.data) return result.data;
    // On an uncertain commit, do not delete a possibly committed/referenced image.
    const existing = await client
      .from('media_assets')
      .select(mediaColumns)
      .eq('id', id)
      .maybeSingle();
    if (
      !existing.error &&
      existing.data?.object_path === path &&
      existing.data?.bucket_id === bucket
    )
      return existing.data;
    if (
      result.error &&
      ['23502', '23503', '23514', '42501'].includes(result.error.code) &&
      !existing.error &&
      !existing.data
    ) {
      const referenced = await client
        .from('media_assets')
        .select('id')
        .eq('bucket_id', bucket)
        .eq('object_path', path)
        .limit(1);
      if (!referenced.error && referenced.data?.length === 0) {
        const cleanup = await client.storage.from(bucket).remove([path]);
        if (!cleanup.error)
          throw new ApiError(
            503,
            'MEDIA_METADATA_FAILED',
            'Image metadata could not be saved; the new upload was removed.',
          );
      }
    }
    throw new ApiError(
      503,
      'MEDIA_RECONCILE_REQUIRED',
      'Upload needs server reconciliation. No uncertain object was deleted.',
    );
  }
  async remove(client: SupabaseClient, id: string) {
    const media = await this.get(client, id);
    // FK RESTRICT handles concurrent lesson attachment; never delete Storage first.
    const removed = await client
      .from('media_assets')
      .delete()
      .eq('id', id)
      .select('id')
      .maybeSingle();
    if (removed.error?.code === '23503')
      throw new ApiError(409, 'MEDIA_IN_USE', 'This image is still referenced by a lesson.');
    if (removed.error) throw stage3Error(removed.error);
    if (!removed.data) throw new ApiError(409, 'DATA_CONFLICT', 'Image changed concurrently.');
    const cleanup = await client.storage.from(bucket).remove([media.object_path]);
    if (cleanup.error)
      throw new ApiError(
        503,
        'MEDIA_CLEANUP_REQUIRED',
        'Image reference was removed; private Storage cleanup needs reconciliation.',
      );
  }
}
