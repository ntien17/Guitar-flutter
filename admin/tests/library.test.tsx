// Isolated UI/contract tests; no hosted traffic or credentials.
import {it,expect,vi} from 'vitest';
import {render,screen,fireEvent,waitFor} from '@testing-library/react';
import {AdminApp} from '../src/App';
import {AuthProvider} from '../src/auth/AuthProvider';
import {SongContentPreview} from '../src/pages/Songs';
import {parseSong} from '../../shared/music.mjs';
import type {AuthPort} from '../src/lib/auth';

const id='11111111-1111-4111-8111-111111111111';
function open(path:string,failSave=false,failRead=false){
 const writes:any[]=[];
 const json=(v:unknown,status=200)=>new Response(JSON.stringify(v),{status,headers:{'Content-Type':'application/json'}});
 const fetcher=vi.fn<typeof fetch>(async(input,init)=>{
  const url=new URL(String(input)),method=init?.method??'GET';
  if(url.pathname.endsWith('/auth/me'))return json({data:{id,email:'admin@example.invalid',role:'admin',roleSource:'trusted_server',accountStatus:'active',adminEnabled:true}});
  if(url.pathname.endsWith('/dashboard'))return json({data:{lessons:{draft:0,published:0,archived:0},writes_enabled:true}});
  if(method!=='GET'){writes.push(JSON.parse(String(init?.body??'{}')));return json({error:{code:'LIBRARY_SCHEMA_UNAVAILABLE'}},503);}
  if(url.pathname.endsWith('/songs/'+id))return failRead?json({error:{code:'LIBRARY_SCHEMA_UNAVAILABLE'}},503):json({data:{id}});
  if(url.pathname.endsWith('/chords'))return json({data:[]});
  if(url.pathname.endsWith('/genres')||url.pathname.endsWith('/rhythms'))return json({data:[]});
  throw Error('Unexpected test request '+url.pathname+String(failSave));
 });
 const port:AuthPort={async getSession(){return{user_id:id,access_token:'mock-only'};},subscribe(){return()=>{};},async signIn(){},async signOut(){}};
 vi.stubGlobal('fetch',fetcher);window.location.hash='#'+path;
 render(<AuthProvider port={port} base="https://api.example.invalid"><AdminApp/></AuthProvider>);
 return {writes,fetcher};
}
it('Song preview transposes only chord tokens and renders markup as inert text',()=>{
 const raw='[Verse 1]\n[Am] Đàn <script>safe</script> [C/E] ngân';
 const doc=parseSong(raw);render(<SongContentPreview document={doc} semitones={2}/>);
 expect(screen.getByText('Bm')).toBeInTheDocument();expect(screen.getByText('D/F#')).toBeInTheDocument();
 expect(document.querySelector('script')).toBeNull();expect(screen.getByText(/Đàn <script>safe/)).toBeInTheDocument();expect(doc.chords).toEqual(['Am','C/E']);
});
it('Chord fretboard validates actual notes before enabling save',async()=>{
 open('/chords');await screen.findByRole('heading',{name:'Quản lý hợp âm'});
 await waitFor(()=>expect(screen.getByRole('button',{name:'Lưu hợp âm / thế bấm'})).toBeEnabled());
 fireEvent.change(screen.getByLabelText('Tên hợp âm'),{target:{value:'Cm'}});
 expect(screen.getByRole('button',{name:'Lưu hợp âm / thế bấm'})).toBeDisabled();
 fireEvent.change(screen.getByLabelText('Tên hợp âm'),{target:{value:'C'}});
 fireEvent.click(screen.getByRole('button',{name:'Dây 6 phím 1'}));
 expect(screen.getByRole('button',{name:'Lưu hợp âm / thế bấm'})).toBeDisabled();
});
it('Failed song detail load never exposes a blank editable overwrite form',async()=>{
 const f=open('/songs/'+id,false,true);
 await screen.findByText(/Stage 7|thư viện.*phê duyệt/i);
 expect(screen.queryByLabelText('Tên bài hát')).not.toBeInTheDocument();expect(f.writes).toHaveLength(0);
});
it('Failed save preserves song draft and publish confirmation can be cancelled',async()=>{
 const f=open('/songs/new',true);await screen.findByLabelText('Tên bài hát');
 await waitFor(()=>expect(screen.getByRole('button',{name:'Lưu bản bài hát'})).toBeEnabled());
 for(const [label,value]of [['Tên bài hát','Fixture'],['Slug','fixture'],['Ca sĩ','Test'],['Nội dung [Chord]','[Am] Tôi học đàn']])fireEvent.change(screen.getByLabelText(label!),{target:{value}});
 fireEvent.click(screen.getByRole('button',{name:'Lưu bản bài hát'}));
 await waitFor(()=>expect(f.writes).toHaveLength(1));
 expect(screen.getByLabelText('Nội dung [Chord]')).toHaveValue('[Am] Tôi học đàn');
 await waitFor(()=>expect(screen.getByRole('button',{name:'Lưu & xuất bản bài hát'})).toBeEnabled());
 fireEvent.click(screen.getByRole('button',{name:'Lưu & xuất bản bài hát'}));
 await screen.findByRole('dialog');fireEvent.click(screen.getByRole('button',{name:'Hủy'}));
 expect(screen.queryByRole('dialog')).not.toBeInTheDocument();expect(f.writes).toHaveLength(1);
});
it('UTF-8 import preserves Vietnamese/CRLF and rejects malformed bytes without erasing the draft',async()=>{
 open('/songs/new');await screen.findByLabelText('Nội dung [Chord]');
 await waitFor(()=>expect(screen.getByRole('button',{name:'Lưu bản bài hát'})).toBeEnabled());
 const raw='[Verse 1]\r\n[Am] Tôi học đàn  [C/E] từng nhịp.\r\n';
 const file=new File([], 'fixture.chordpro',{type:'text/plain'});
 Object.defineProperty(file,'arrayBuffer',{value:async()=>new TextEncoder().encode(raw).buffer});
 fireEvent.change(screen.getByLabelText('Import UTF-8 .txt / .cho / .chordpro'),{target:{files:[file]}});
 // A textarea normalizes line endings for presentation; parser/storage retain the imported raw string.
 await waitFor(()=>expect(screen.getByLabelText('Nội dung [Chord]')).toHaveValue(raw.replaceAll('\r\n','\n')));
 const bad=new File([], 'bad.cho',{type:'text/plain'});
 Object.defineProperty(bad,'arrayBuffer',{value:async()=>new Uint8Array([0xc3,0x28]).buffer});
 fireEvent.change(screen.getByLabelText('Import UTF-8 .txt / .cho / .chordpro'),{target:{files:[bad]}});
 await waitFor(()=>expect(screen.getByRole('alert')).toBeInTheDocument());
 expect(screen.getByLabelText('Nội dung [Chord]')).toHaveValue(raw.replaceAll('\r\n','\n'));
});
it('Auto-generates slug from title on new song while allowing manual edits',async()=>{
 open('/songs/new');
 const title=await screen.findByLabelText('Tên bài hát'),slug=screen.getByLabelText('Slug');
 fireEvent.change(title,{target:{value:'Nối Vòng Tay Lớn'}});
 expect(slug).toHaveValue('noi-vong-tay-lon');
 fireEvent.change(slug,{target:{value:'custom-slug-1'}});
 fireEvent.change(title,{target:{value:'Diễm Xưa'}});
 expect(slug).toHaveValue('custom-slug-1');
});
