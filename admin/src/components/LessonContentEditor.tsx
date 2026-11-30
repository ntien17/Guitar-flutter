import { useState } from 'react';
import type { ContentBlock, LessonContent } from '../../../shared/lesson-content';
import type { MediaAsset } from '../types';
import { PrivateImage } from './common';
import { DiagramPreview } from './LessonPreview';

const names: Record<ContentBlock['type'], string> = { text: 'Văn bản', image: 'Hình ảnh', chord: 'Hợp âm', quiz: 'Trắc nghiệm', practice: 'Luyện tập' };
const uuid = () => crypto.randomUUID();
function block(type: ContentBlock['type'], order: number): ContentBlock {
  const base = { id: uuid(), order };
  switch (type) {
    case 'text': return { ...base, type, data: { title: '', text: '' } };
    case 'image': return { ...base, type, data: { media_id: '', alt: '', caption: '' } };
    case 'chord': return { ...base, type, data: { name: 'C', positions: [-1,3,2,0,1,0], fingers: [0,3,2,0,1,0], base_fret: 1, instructions: '' } };
    case 'quiz': { const first = uuid(); return { ...base, type, data: { question: '', options: [{ id: first, text: '' }, { id: uuid(), text: '' }], correct_option_id: first, explanation: '' } }; }
    case 'practice': return { ...base, type, data: { title: '', duration_seconds: 60, chords: ['C', 'G'], target_changes: 10, instructions: '' } };
  }
}
export function LessonContentEditor({ value, legacy, media, onChange }: {
  value: LessonContent | null | undefined; legacy: string; media: MediaAsset[]; onChange(value: LessonContent | null): void;
}) {
  const [kind, setKind] = useState<ContentBlock['type']>('text');
  const update = (next: ContentBlock[]) => onChange({ version: 1, blocks: next.map((b, order) => ({ ...b, order })) });
  const edit = (next: ContentBlock) => update(value!.blocks.map(b => b.id === next.id ? next : b));
  if (!value) return <section className="panel form-panel content-mode">
    <h2>Nội dung tương tác</h2><p>Soạn theo block văn bản, ảnh, hợp âm, trắc nghiệm và luyện tập. Markdown cũ được giữ trong block văn bản đầu tiên khi chuyển sang editor.</p>
    <button type="button" onClick={() => {
      const first = block('text', 0);
      if (first.type === 'text') { first.data.title = 'Hướng dẫn'; first.data.text = legacy; }
      onChange({ version: 1, blocks: [first] });
    }}>Soạn bằng block</button>
  </section>;
  return <section className="content-editor" aria-label="Nội dung tương tác">
    <p className="notice">Thứ tự dưới đây là thứ tự học trên Flutter. Preview dành cho Admin có thể hiển thị đáp án; Student API vẫn do Backend lọc.</p>
    <div className="section-heading"><div><h2>Nội dung theo block</h2><p className="muted small">{value.blocks.length}/50 block · tối đa 64 KiB · đáp án chỉ hiển thị cho Admin</p></div>
      <button type="button" onClick={() => { if (window.confirm('Bỏ nội dung block và dùng lại nội dung Markdown đang có?')) onChange(null); }}>Dùng Markdown</button></div>
    {value.blocks.length === 0 && <p className="notice">Thêm ít nhất một block trước khi lưu.</p>}
    {value.blocks.map((b, i) => <section className="panel form-panel content-block" key={b.id} aria-label={`Block ${i + 1}: ${names[b.type]}`}>
      <div className="block-heading"><h3>{i + 1}. {names[b.type]}</h3><div className="lesson-actions">
        <button type="button" aria-label={`Đưa block ${i + 1} lên`} disabled={i === 0} onClick={() => { const next = [...value.blocks]; [next[i-1], next[i]] = [next[i]!, next[i-1]!]; update(next); }}>↑</button>
        <button type="button" aria-label={`Đưa block ${i + 1} xuống`} disabled={i === value.blocks.length - 1} onClick={() => { const next = [...value.blocks]; [next[i], next[i+1]] = [next[i+1]!, next[i]!]; update(next); }}>↓</button>
        <button type="button" onClick={() => { if (window.confirm(`Xóa block ${i + 1}? Thay đổi chỉ được lưu khi lưu bài học.`)) update(value.blocks.filter(item => item.id !== b.id)); }}>Xóa block {i + 1}</button>
      </div></div>
      {b.type === 'text' && <>
        <label>Tiêu đề block {i + 1}<input required maxLength={150} value={b.data.title} onChange={e => edit({ ...b, data: { ...b.data, title: e.target.value } })} /></label>
        <label>Văn bản block {i + 1}<textarea required rows={6} maxLength={50000} value={b.data.text} onChange={e => edit({ ...b, data: { ...b.data, text: e.target.value } })} /></label>
      </>}
      {b.type === 'image' && <>
        <label>Ảnh block {i + 1}<select required value={b.data.media_id} onChange={e => edit({ ...b, data: { ...b.data, media_id: e.target.value } })}>
          <option value="">Chọn từ Media Library</option>
          {b.data.media_id && !media.some(m => m.id === b.data.media_id) && <option value={b.data.media_id}>Ảnh đã chọn</option>}
          {media.map(m => <option key={m.id} value={m.id}>{m.file_name}</option>)}
        </select></label>
        <label>Mô tả ảnh block {i + 1}<input required maxLength={200} value={b.data.alt} onChange={e => edit({ ...b, data: { ...b.data, alt: e.target.value } })} /></label>
        <label>Chú thích block {i + 1}<textarea maxLength={1000} value={b.data.caption} onChange={e => edit({ ...b, data: { ...b.data, caption: e.target.value } })} /></label>
        {b.data.media_id && <PrivateImage id={b.data.media_id} alt={b.data.alt} />}
      </>}
      {b.type === 'chord' && <>
        <div className="two-columns"><label>Tên hợp âm block {i + 1}<input required maxLength={30} value={b.data.name} onChange={e => edit({ ...b, data: { ...b.data, name: e.target.value } })} /></label>
          <label>Ngăn gốc block {i + 1}<input required type="number" min={1} max={20} value={b.data.base_fret} onChange={e => edit({ ...b, data: { ...b.data, base_fret: Number(e.target.value) } })} /></label></div>
        <p className="small muted">Dây 6 → 1: phím -1 là không gảy, 0 là dây buông. Dây buông/không gảy dùng ngón 0; phím bấm dùng ngón 1–4.</p>
        <div className="chord-inputs">{b.data.positions.map((p, j) => <div key={j}>
          <label>Phím dây {6-j} block {i + 1}<input required type="number" min={-1} max={24} value={p} onChange={e => edit({ ...b, data: { ...b.data, positions: b.data.positions.map((n,k) => k === j ? Number(e.target.value) : n) } })} /></label>
          <label>Ngón dây {6-j} block {i + 1}<input required type="number" min={0} max={4} value={b.data.fingers[j]} onChange={e => edit({ ...b, data: { ...b.data, fingers: b.data.fingers.map((n,k) => k === j ? Number(e.target.value) : n) } })} /></label>
        </div>)}</div>
        <label>Hướng dẫn đặt ngón block {i + 1}<textarea required maxLength={2000} value={b.data.instructions} onChange={e => edit({ ...b, data: { ...b.data, instructions: e.target.value } })} /></label>
        <DiagramPreview diagram={b.data} />
      </>}
      {b.type === 'quiz' && <>
        <label>Câu hỏi block {i + 1}<textarea required maxLength={2000} value={b.data.question} onChange={e => edit({ ...b, data: { ...b.data, question: e.target.value } })} /></label>
        {b.data.options.map((o, j) => <div className="quiz-option" key={o.id}>
          <label>Đáp án {j + 1} block {i + 1}<input required maxLength={500} value={o.text} onChange={e => edit({ ...b, data: { ...b.data, options: b.data.options.map(item => item.id === o.id ? { ...item, text: e.target.value } : item) } })} /></label>
          <button type="button" disabled={b.data.options.length <= 2} onClick={() => { const options = b.data.options.filter(item => item.id !== o.id); edit({ ...b, data: { ...b.data, options, correct_option_id: b.data.correct_option_id === o.id ? options[0]!.id : b.data.correct_option_id } }); }}>Bỏ đáp án {j + 1}</button>
        </div>)}
        <button type="button" disabled={b.data.options.length >= 6} onClick={() => edit({ ...b, data: { ...b.data, options: [...b.data.options, { id: uuid(), text: '' }] } })}>Thêm đáp án</button>
        <label>Đáp án đúng block {i + 1}<select value={b.data.correct_option_id} onChange={e => edit({ ...b, data: { ...b.data, correct_option_id: e.target.value } })}>{b.data.options.map((o,j) => <option key={o.id} value={o.id}>{j+1}. {o.text || 'Chưa nhập đáp án'}</option>)}</select></label>
        <label>Giải thích block {i + 1}<textarea maxLength={2000} value={b.data.explanation} onChange={e => edit({ ...b, data: { ...b.data, explanation: e.target.value } })} /></label>
      </>}
      {b.type === 'practice' && <>
        <label>Tên bài luyện block {i + 1}<input required maxLength={150} value={b.data.title} onChange={e => edit({ ...b, data: { ...b.data, title: e.target.value } })} /></label>
        <div className="two-columns"><label>Thời gian (giây) block {i + 1}<input required type="number" min={5} max={3600} value={b.data.duration_seconds} onChange={e => edit({ ...b, data: { ...b.data, duration_seconds: Number(e.target.value) } })} /></label>
          <label>Mục tiêu lần chuyển block {i + 1}<input required type="number" min={1} max={1000} value={b.data.target_changes} onChange={e => edit({ ...b, data: { ...b.data, target_changes: Number(e.target.value) } })} /></label></div>
        <label>Hợp âm block {i + 1}<input required value={b.data.chords.join(',')} onChange={e => edit({ ...b, data: { ...b.data, chords: e.target.value.split(',') } })} /><small>2–12 hợp âm khác nhau, ngăn cách bằng dấu phẩy (C,G,Am).</small></label>
        <label>Hướng dẫn luyện block {i + 1}<textarea required maxLength={2000} value={b.data.instructions} onChange={e => edit({ ...b, data: { ...b.data, instructions: e.target.value } })} /></label>
      </>}
    </section>)}
    <div className="toolbar"><label>Loại block<select value={kind} onChange={e => setKind(e.target.value as ContentBlock['type'])}>{Object.entries(names).map(([key,name]) => <option key={key} value={key}>{name}</option>)}</select></label>
      <button type="button" disabled={value.blocks.length >= 50} onClick={() => update([...value.blocks, block(kind, value.blocks.length)])}>+ Thêm block</button></div>
  </section>;
}
export function ContentBlocksPreview({ content }: { content: LessonContent }) {
  return <div aria-label="Xem trước các block">{content.blocks.map(b => <section className="block-preview" key={b.id}>
    <span className="badge">{b.order + 1}. {names[b.type]}</span>
    {b.type === 'text' && <><h3>{b.data.title}</h3><p className="preserve-text">{b.data.text}</p></>}
    {b.type === 'image' && <figure><PrivateImage id={b.data.media_id || null} alt={b.data.alt} /><figcaption>{b.data.caption}</figcaption></figure>}
    {b.type === 'chord' && <><DiagramPreview diagram={b.data} /><p>{b.data.instructions}</p></>}
    {b.type === 'quiz' && <><h3>{b.data.question}</h3><ol>{b.data.options.map(o => <li key={o.id}>{o.text}{o.id === b.data.correct_option_id ? ' ✓ Đáp án đúng (Admin)' : ''}</li>)}</ol><p>{b.data.explanation}</p></>}
    {b.type === 'practice' && <><h3>{b.data.title}</h3><p>{b.data.duration_seconds} giây · {b.data.chords.join(' → ')} · mục tiêu {b.data.target_changes} lần</p><p>{b.data.instructions}</p></>}
  </section>)}</div>;
}
