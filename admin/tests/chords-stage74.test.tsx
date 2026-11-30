// UI HTTP fixtures only, not hosted acceptance.
import {it,expect,vi} from 'vitest';import {render,screen,fireEvent,within} from '@testing-library/react';
import {AdminApp} from '../src/App';import {AuthProvider} from '../src/auth/AuthProvider';import type {AuthPort} from '../src/lib/auth';
import {sharpNotes,chordQualities} from '../../shared/music.mjs';
const id='11111111-1111-4111-8111-111111111111',vid='22222222-2222-4222-8222-222222222222';
function open(alternative=false){
 const rows=sharpNotes.flatMap((root,r)=>Object.keys(chordQualities).map((q,i)=>({id:r===0&&q==='9'?id:`${r}-${i}`,name:root+q,level:'basic',positions:[],fingers:[],base_fret:1,voicing_count:0})));
 let deleted=false;const writes:string[]=[];const json=(data:unknown)=>new Response(JSON.stringify({data}),{headers:{'Content-Type':'application/json'}});
 vi.stubGlobal('fetch',vi.fn<typeof fetch>(async(input,init)=>{
  const path=new URL(String(input)).pathname;
  if(path.endsWith('/auth/me'))return json({id,role:'admin',roleSource:'trusted_server',accountStatus:'active',adminEnabled:true});
  if(path.endsWith('/dashboard'))return json({lessons:{draft:0,published:0,archived:0},writes_enabled:true});
  if(init?.method==='DELETE'){writes.push(path);deleted=true;return json({id:vid});}
  if(path.endsWith('/chords'))return json(rows);
  return json({extensions_available:true,voicings:alternative&&!deleted?[{id:vid,frets:[-1,3,2,3,3,0],fingers:[0,1,2,3,4,0],base_fret:1,difficulty:'basic',position:1,is_default:false,barres:[],notes:''}]:[]});
 }));
 const port:AuthPort={async getSession(){return{user_id:id,access_token:'fixture'};},subscribe(){return()=>{};},async signIn(){},async signOut(){}};
 vi.spyOn(window,'confirm').mockReturnValue(true);window.location.hash='#/chords';render(<AuthProvider port={port} base="https://api.example.invalid"><AdminApp/></AuthProvider>);return writes;
}
it('Loads 180 identities, filters enharmonic/root/quality, opens an empty editor without inventing a shape',async()=>{
 open();await screen.findByText('180 hợp âm từ API.');fireEvent.change(screen.getByLabelText('Tìm hợp âm'),{target:{value:'Dbmaj7'}});
 expect(screen.getByRole('button',{name:/C#maj7 · basic/})).toBeInTheDocument();
 fireEvent.change(screen.getByLabelText('Tìm hợp âm'),{target:{value:''}});fireEvent.change(screen.getByLabelText('Lọc nốt gốc'),{target:{value:'0'}});fireEvent.change(screen.getByLabelText('Lọc nhóm'),{target:{value:'9'}});
 fireEvent.click(screen.getByRole('button',{name:/C9 · basic/}));await screen.findByText(/Chưa có thế bấm được xác minh/);
 expect(screen.getByRole('button',{name:'Lưu hợp âm / thế bấm'})).toBeDisabled();expect(screen.getByLabelText('Phím dây 6')).toHaveValue(-1);
});
it('Deleting an alternative requires confirmation and reloads the selected chord',async()=>{
 const writes=open(true);await screen.findByText('180 hợp âm từ API.');fireEvent.change(screen.getByLabelText('Tìm hợp âm'),{target:{value:'C9'}});
 fireEvent.click(screen.getByRole('button',{name:/C9 · basic/}));fireEvent.click(await screen.findByRole('button',{name:'Ngăn 1 · Thay thế'}));
 fireEvent.click(screen.getByRole('button',{name:'Xóa thế bấm đang chọn'}));expect(writes).toHaveLength(0);
 fireEvent.click(within(screen.getByRole('dialog')).getByRole('button',{name:'Xác nhận'}));await screen.findByText(/Chưa có thế bấm được xác minh/);expect(writes).toEqual([`/api/v1/admin/chords/${id}/voicings/${vid}`]);
});
