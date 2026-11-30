import { useState } from 'react';
import fixture from '../../test/fixtures/lesson_content.v1.json';
import { it, expect, vi } from 'vitest';
import { render, screen, waitFor } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { LessonContentEditor, ContentBlocksPreview } from '../src/components/LessonContentEditor';
import { ErrorNotice } from '../src/components/common';
import { ApiError } from '../src/lib/api';
import { lessonPayload } from '../src/lib/lesson-validation';
import { AuthProvider } from '../src/auth/AuthProvider';
import { AdminApp } from '../src/App';
import type { AuthPort } from '../src/lib/auth';
import type { LessonContent } from '../../shared/lesson-content';
import type { MediaAsset } from '../src/types';

// Images are tested separately. Editor tests have no Storage or Supabase traffic.
vi.mock('../src/components/common', async original => ({
  ...await original<typeof import('../src/components/common')>(),
  PrivateImage: ({ id }: { id: string | null }) => <span data-testid="private-image">{id}</span>,
}));
const doc = () => structuredClone(fixture) as LessonContent;
const media: MediaAsset[] = [{ id: '88888888-8888-4888-8888-888888888888', file_name: 'guitar.png', bucket_id: 'lesson-images', object_path: 'lessons/test.png', mime_type: 'image/png', size_bytes: 100, created_at: '' }];
function Harness({ initial }: { initial?: LessonContent }) {
  const [value, setValue] = useState<LessonContent | null | undefined>(initial);
  return <><LessonContentEditor value={value} legacy={'## Old lesson\nOriginal instructions preserved.'} media={media} onChange={setValue} />
    <output data-testid="document">{JSON.stringify(value)}</output></>;
}
const current = () => JSON.parse(screen.getByTestId('document').textContent!) as LessonContent;

it('Converts legacy source without loss, adds every block type and preserves stable IDs while reordering/deleting', async () => {
  render(<Harness />); const user = userEvent.setup();
  await user.click(screen.getByRole('button', { name: 'Soạn bằng block' }));
  expect(current().blocks[0]?.type).toBe('text');
  expect(screen.getByLabelText('Văn bản block 1')).toHaveValue('## Old lesson\nOriginal instructions preserved.');
  const firstId = current().blocks[0]!.id;
  for (const type of ['image','chord','quiz','practice']) {
    await user.selectOptions(screen.getByLabelText('Loại block'), type);
    await user.click(screen.getByRole('button', { name: '+ Thêm block' }));
  }
  expect(current().blocks.map(b => b.type)).toEqual(['text','image','chord','quiz','practice']);
  await user.selectOptions(screen.getByLabelText('Ảnh block 2'), media[0]!.id);
  expect(screen.getByTestId('private-image')).toHaveTextContent(media[0]!.id);
  await user.type(screen.getByLabelText('Câu hỏi block 4'), 'Chọn dây bass');
  await user.type(screen.getByLabelText('Đáp án 1 block 4'), 'Dây 5');
  await user.type(screen.getByLabelText('Đáp án 2 block 4'), 'Dây 6');
  const quiz = current().blocks[3];
  if (quiz?.type !== 'quiz') throw Error('Expected quiz');
  await user.selectOptions(screen.getByLabelText('Đáp án đúng block 4'), quiz.data.options[1]!.id);
  const edited = current().blocks[3];
  expect(edited?.type === 'quiz' && edited.data.correct_option_id).toBe(quiz.data.options[1]!.id);
  await user.click(screen.getByRole('button', { name: 'Đưa block 1 xuống' }));
  expect(current().blocks[1]?.id).toBe(firstId);
  expect(current().blocks.map(b => b.order)).toEqual([0,1,2,3,4]);
  vi.spyOn(window, 'confirm').mockReturnValue(true);
  await user.click(screen.getByRole('button', { name: 'Xóa block 2' }));
  expect(current().blocks.some(b => b.id === firstId)).toBe(false);
  expect(current().blocks.map(b => b.order)).toEqual([0,1,2,3]);
});
it('Previews all block types safely; labels correct answer as Admin-only', () => {
  render(<ContentBlocksPreview content={doc()} />);
  expect(screen.getByText('Tư thế tập')).toBeInTheDocument();
  expect(screen.getByText(/Đáp án đúng \(Admin\)/)).toBeInTheDocument();
  expect(screen.getByText('Chuyển C và G')).toBeInTheDocument();
  expect(screen.getByRole('img', { name: 'Sơ đồ hợp âm C' })).toBeInTheDocument();
  expect(screen.getByTestId('private-image')).toHaveTextContent(media[0]!.id);
});
it('Content validation errors identify the block and do not expose raw server text', () => {
  render(<ErrorNotice error={new ApiError('LESSON_CONTENT_INVALID', 422, [{ path: 'body.content.blocks.3.data.correct_option_id', code: 'custom' }])} />);
  expect(screen.getByText(/Block 4 · Đáp án đúng/)).toBeInTheDocument();
});
it('Client preserves content in allowlist payload and rejects empty/oversized block documents', () => {
  const form = { title:'Lesson', topic:'Chords', level:'basic', duration_minutes:10, order_index:0, description:'', content_markdown:'', cover_media_id:null, content:doc() };
  expect(lessonPayload(form).content).toEqual(doc());
  expect(() => lessonPayload({ ...form, content:{version:1,blocks:[]} })).toThrow(ApiError);
  const huge=doc(); if (huge.blocks[0]?.type === 'text') huge.blocks[0].data.text='đ'.repeat(40000);
  expect(() => lessonPayload({ ...form, content:huge })).toThrow(ApiError);
});

it('Client rejects duplicate quiz answers, foreign correct choice and invalid chord fingers before save/publish', () => {
  const form = { title:'Lesson', topic:'Chords', level:'basic', duration_minutes:10, order_index:0, description:'', content_markdown:'', cover_media_id:null };
  const duplicate = doc(); const quiz = duplicate.blocks.find(b => b.type === 'quiz')!;
  if (quiz.type !== 'quiz') throw Error('quiz');
  quiz.data.options[1]!.text = quiz.data.options[0]!.text;
  expect(() => lessonPayload({ ...form, content: duplicate })).toThrow(ApiError);
  const wrong = doc(); const wrongQuiz = wrong.blocks.find(b => b.type === 'quiz')!;
  if (wrongQuiz.type !== 'quiz') throw Error('quiz');
  wrongQuiz.data.correct_option_id = media[0]!.id;
  expect(() => lessonPayload({ ...form, content: wrong })).toThrow(ApiError);
  const badChord = doc(); const chord = badChord.blocks.find(b => b.type === 'chord')!;
  if (chord.type !== 'chord') throw Error('chord');
  chord.data.fingers[1] = 0;
  expect(() => lessonPayload({ ...form, content: badChord })).toThrow(ApiError);
});
it('Pending migration returns an actionable UI error without claiming a successful save', async () => {
  const uid='11111111-1111-4111-8111-111111111111';
  const port: AuthPort = { async getSession(){return{user_id:uid,access_token:'mock-only'};},subscribe(){return()=>{};},async signIn(){},async signOut(){} };
  const json=(data:unknown,status=200)=>new Response(JSON.stringify(data),{status,headers:{'Content-Type':'application/json'}});
  const writes:unknown[]=[];
  vi.stubGlobal('fetch',vi.fn<typeof fetch>(async(input,init)=>{
    const path=new URL(String(input)).pathname;
    if(path.endsWith('/auth/me'))return json({data:{id:uid,email:'test@example.invalid',role:'admin',roleSource:'trusted_server',accountStatus:'active',adminEnabled:true}});
    if(path.endsWith('/dashboard'))return json({data:{lessons:{draft:0,published:0,archived:0},writes_enabled:true}});
    if(path.endsWith('/media'))return json({data:media,meta:{page:1,page_size:50,total:1}});
    if(path.endsWith('/lessons')&&init?.method==='POST'){writes.push(JSON.parse(String(init.body)));return json({error:{code:'LESSON_CONTENT_SCHEMA_UNAVAILABLE'}},503);}
    throw Error('Unexpected mocked route');
  }));
  window.location.hash='#/lessons/new';
  render(<AuthProvider port={port} base="https://api.example.invalid"><AdminApp /></AuthProvider>);
  const user=userEvent.setup();
  await screen.findByLabelText('Tiêu đề');
  await waitFor(()=>expect(screen.getByRole('button',{name:'Soạn bằng block'})).toBeEnabled());
  await user.type(screen.getByLabelText('Tiêu đề'),'Lesson blocks');
  await user.type(screen.getByLabelText('Chủ đề'),'Chords');
  await user.click(screen.getByRole('button',{name:'Soạn bằng block'}));
  await user.type(screen.getByLabelText('Văn bản block 1'),'Practice slowly.');
  await user.click(screen.getByRole('button',{name:'Lưu bản nháp'}));
  await waitFor(()=>expect(writes.length).toBe(1));
  expect(writes[0]).toHaveProperty('content.version',1);
  expect(writes[0]).not.toHaveProperty('role');
  await screen.findAllByText(/Nội dung block đang chờ phê duyệt migration/);
  expect(screen.queryByText('Đã lưu bài học.')).not.toBeInTheDocument();
});
