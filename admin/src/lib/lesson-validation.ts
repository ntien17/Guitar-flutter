import { ApiError } from './api';
import type { LessonWrite } from '../types';

// Match the existing Backend allowlist, without forwarding a fetched lesson DTO.
export function lessonPayload(form: LessonWrite): LessonWrite {
  const payload: LessonWrite = {
    title: form.title.trim(), topic: form.topic.trim(), level: form.level.trim(),
    description: form.description.trim(), content_markdown: form.content_markdown.trim(),
    duration_minutes: form.duration_minutes, order_index: form.order_index,
    cover_media_id: form.cover_media_id,
  };
  const fields: { path: string; code: string }[] = [];
  const uuid = (value: string) => /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(value);
  const text = (value: string, max: number, required = true) => (!required || value.trim().length > 0) && value.trim().length <= max;
  const integer = (value: number, min: number, max: number) => Number.isInteger(value) && value >= min && value <= max;
  // Early feedback only; Backend remains the authority, including media access.
  form.content?.blocks.forEach((block, index) => {
    const invalid = (name: string) => fields.push({ path: `body.content.blocks.${index}.data.${name}`, code: 'invalid_value' });
    if (!uuid(block.id)) fields.push({ path: `body.content.blocks.${index}.id`, code: 'invalid_value' });
    switch (block.type) {
      case 'text':
        if (!text(block.data.title, 150)) invalid('title');
        if (!text(block.data.text, 50000)) invalid('text');
        break;
      case 'image':
        if (!uuid(block.data.media_id)) invalid('media_id');
        if (!text(block.data.alt, 200) || !text(block.data.caption, 1000, false)) invalid('alt');
        break;
      case 'chord': {
        const d = block.data;
        if (!text(d.name, 30) || !text(d.instructions, 2000)) invalid('name');
        if (!integer(d.base_fret, 1, 20) || d.positions.length !== 6 || !d.positions.some(p => p >= 0) ||
          d.positions.some(p => !integer(p, -1, 24) || p > 0 && (p < d.base_fret || p > d.base_fret + 4))) invalid('positions');
        if (d.fingers.length !== 6 || d.fingers.some((finger, i) => !integer(finger, 0, 4) ||
          (d.positions[i]! <= 0 ? finger !== 0 : finger === 0))) invalid('fingers');
        break;
      }
      case 'quiz': {
        const d = block.data;
        if (!text(d.question, 2000) || !text(d.explanation, 2000, false)) invalid('question');
        if (d.options.length < 2 || d.options.length > 6 || d.options.some(o => !uuid(o.id) || !text(o.text, 500)) ||
          new Set(d.options.map(o => o.id)).size !== d.options.length ||
          new Set(d.options.map(o => o.text.trim().toLocaleLowerCase())).size !== d.options.length) invalid('options');
        if (!d.options.some(o => o.id === d.correct_option_id)) invalid('correct_option_id');
        break;
      }
      case 'practice': {
        const d = block.data;
        if (!text(d.title, 150) || !text(d.instructions, 2000)) invalid('title');
        if (!integer(d.duration_seconds, 5, 3600) || !integer(d.target_changes, 1, 1000)) invalid('duration_seconds');
        if (d.chords.length < 2 || d.chords.length > 12 || d.chords.some(c => !text(c, 30)) ||
          new Set(d.chords.map(c => c.trim())).size !== d.chords.length) invalid('chords');
      }
    }
  });
  if ((form.content?.blocks.filter(b => b.type === 'chord').length ?? 0) > 12) fields.push({ path: 'body.content.blocks', code: 'invalid_value' });
  if (form.content !== undefined) payload.content = form.content;
  // Backend derives the compatibility projection; do not duplicate a large
  // Markdown copy alongside the canonical document in the request.
  if (form.content) payload.content_markdown = '';
  if (form.content && (form.content.version !== 1 || form.content.blocks.length < 1 || form.content.blocks.length > 50 ||
      form.content.blocks.some((b,i) => b.order !== i) || new Set(form.content.blocks.map(b => b.id)).size !== form.content.blocks.length ||
      new TextEncoder().encode(JSON.stringify(form.content)).length > 65536))
    fields.push({ path: 'body.content', code: 'invalid_value' });
  for (const [key, max, required] of [['title', 200, true], ['topic', 100, true], ['level', 50, true], ['description', 2000, false], ['content_markdown', 50000, true]] as const) {
    if ((required && !payload[key] && !(key === 'content_markdown' && form.content)) || payload[key].length > max) fields.push({ path: `body.${key}`, code: 'invalid_value' });
  }
  for (const [key, min, max] of [['duration_minutes', 1, 600], ['order_index', 0, 1000000]] as const) {
    if (!Number.isInteger(payload[key]) || payload[key] < min || payload[key] > max) fields.push({ path: `body.${key}`, code: 'invalid_value' });
  }
  if (payload.cover_media_id !== null && !/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(payload.cover_media_id)) fields.push({ path: 'body.cover_media_id', code: 'invalid_value' });
  if (fields.length) throw new ApiError('VALIDATION_ERROR', 422, fields);
  return payload;
}
