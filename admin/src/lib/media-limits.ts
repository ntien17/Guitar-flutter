export const imageLimit = 10 * 1024 * 1024;
export const imageLimitLabel = '10 MiB';
export function imageFileError(file: Pick<File, 'size' | 'type'>): string | null {
  if (file.size > imageLimit) return 'IMAGE_TOO_LARGE';
  if (!['image/jpeg', 'image/png', 'image/webp'].includes(file.type)) return 'UNSUPPORTED_IMAGE_TYPE';
  if (file.size === 0) return 'INVALID_IMAGE';
  return null;
}
