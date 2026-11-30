export type LessonStatus = 'draft' | 'published' | 'archived';
import type { LessonContent } from '../../shared/lesson-content';
export interface Lesson {
  id: string;
  title: string;
  topic: string;
  level: string;
  duration_minutes: number;
  order_index: number;
  thumbnail_url?: string | null;
  video_url?: string | null;
  content_markdown?: string;
  is_locked_by_default: boolean | null;
  created_at: string | null;
  description: string;
  status: LessonStatus;
  cover_media_id: string | null;
  content?: LessonContent | null;
}
export interface LessonWrite {
  content?: LessonContent | null;
  title: string;
  topic: string;
  level: string;
  duration_minutes: number;
  order_index: number;
  content_markdown: string;
  description: string;
  cover_media_id: string | null;
}
export interface MediaAsset {
  id: string;
  bucket_id: string;
  object_path: string;
  file_name: string;
  mime_type: string;
  size_bytes: number;
  created_at: string;
}
export interface Page<T> {
  data: T[];
  meta: { page: number; page_size: number; total: number };
}
export interface Viewer {
  id: string;
  email: string | null;
  role: 'user' | 'admin' | null;
  roleSource: string;
  accountStatus: string;
  adminEnabled: boolean;
}
export interface Dashboard {
  lessons: Record<LessonStatus, number>;
  writes_enabled: boolean;
}
export const statusLabel: Record<LessonStatus, string> = {
  draft: 'Bản nháp',
  published: 'Đã xuất bản',
  archived: 'Lưu trữ',
};
