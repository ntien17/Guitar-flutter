// HTTP/UI mock boundaries; not hosted CRUD evidence.
import {it,expect,vi} from 'vitest';
import {render,screen,fireEvent,waitFor} from '@testing-library/react';
import {AdminApp} from '../src/App';
import {AuthProvider} from '../src/auth/AuthProvider';
import type {AuthPort} from '../src/lib/auth';
const id='11111111-1111-4111-8111-111111111111';
const chord={id,name:'C',positions:[-1,3,2,0,1,0],fingers:[0,3,2,0,1,0],base_fret:1,level:'basic'};
function open(extensions:boolean){
 const writes:any[]=[];const json=(data:unknown,status=200)=>new Response(JSON.stringify(data),{status,headers:{'Content-Type':'application/json'}});
 vi.stubGlobal('fetch',vi.fn<typeof fetch>(async(input,init)=>{
  const path=new URL(String(input)).pathname;
  if(path.endsWith('/auth/me'))return json({data:{id,role:'admin',roleSource:'trusted_server',accountStatus:'active',adminEnabled:true}});
  if(path.endsWith('/dashboard'))return json({data:{lessons:{draft:0,published:0,archived:0},writes_enabled:true}});
  if(init?.method&&init.method!=='GET'){writes.push({path,body:JSON.parse(String(init.body))});return json({error:{code:'LIBRARY_SCHEMA_UNAVAILABLE'},requestId:'test-request'},503);}
  if(path.endsWith('/chords'))return json({data:[chord]});
  return json({data:{...chord,extensions_available:extensions,voicings:[{id:extensions?id:'legacy:'+id,frets:chord.positions,fingers:chord.fingers,base_fret:1,difficulty:'basic',position:7,notes:'Keep these instructions',is_default:true}]}});
 }));
 const port:AuthPort={async getSession(){return{user_id:id,access_token:'mock-only'};},subscribe(){return()=>{};},async signIn(){},async signOut(){}};
 vi.spyOn(window,'confirm').mockReturnValue(true);window.location.hash='#/chords';render(<AuthProvider port={port} base="https://api.example.invalid"><AdminApp/></AuthProvider>);return writes;
}
it('Duplicate identity is explained; root/quality selection still requires a valid new diagram',async()=>{
 open(false);await screen.findByText(/Đã có C hoặc tên tương đương/);
 expect(screen.getByRole('button',{name:'Lưu hợp âm / thế bấm'})).toBeDisabled();
 fireEvent.change(screen.getByLabelText('Nốt gốc'),{target:{value:'2'}});
 expect(screen.getByLabelText('Tên hợp âm')).toHaveValue('D');expect(screen.getByRole('button',{name:'Lưu hợp âm / thế bấm'})).toBeDisabled();
 fireEvent.change(screen.getByLabelText('Nhóm hợp âm'),{target:{value:'m7'}});expect(screen.getByLabelText('Tên hợp âm')).toHaveValue('Dm7');
});
it('Missing schema is explicit and blocks only additional voicings',async()=>{
 open(false);await screen.findByRole('button',{name:'Mở hợp âm đã có'});fireEvent.click(screen.getByRole('button',{name:'Mở hợp âm đã có'}));
 await screen.findByText(/Chưa có schema\/RPC voicing/);
 expect(screen.getByRole('button',{name:'Thêm thế bấm thay thế'})).toBeDisabled();
 expect(screen.getByRole('button',{name:'Lưu hợp âm / thế bấm'})).toBeEnabled();
});
it('A valid new root/quality reaches POST chords with the allowlisted diagram payload',async()=>{
 const writes=open(false);await screen.findByText(/Đã có C hoặc tên tương đương/);
 fireEvent.change(screen.getByLabelText('Nốt gốc'),{target:{value:'2'}});
 const frets=[-1,-1,0,2,3,2],fingers=[0,0,0,1,3,2];
 for(let i=0;i<6;i++){
  fireEvent.change(screen.getByLabelText(`Phím dây ${6-i}`),{target:{value:String(frets[i])}});
  fireEvent.change(screen.getByLabelText(`Ngón dây ${6-i}`),{target:{value:String(fingers[i])}});
 }
 expect(screen.getByRole('button',{name:'Lưu hợp âm / thế bấm'})).toBeEnabled();fireEvent.click(screen.getByRole('button',{name:'Lưu hợp âm / thế bấm'}));
 await waitFor(()=>expect(writes).toHaveLength(1));expect(writes[0].path).toBe('/api/v1/admin/chords');expect(writes[0].body).toEqual({name:'D',level:'basic',positions:frets,fingers,base_fret:1});
});
it('Normalized edit retains position/notes, surfaces errors and new alternatives do not inherit default',async()=>{
 const writes=open(true);await screen.findByRole('button',{name:'Mở hợp âm đã có'});fireEvent.click(screen.getByRole('button',{name:'Mở hợp âm đã có'}));
 await screen.findByLabelText('Ghi chú thế bấm');expect(screen.getByLabelText('Ghi chú thế bấm')).toHaveValue('Keep these instructions');expect(screen.getByLabelText('Thứ tự thế bấm')).toHaveValue(7);
 fireEvent.click(screen.getByRole('button',{name:'Lưu hợp âm / thế bấm'}));await waitFor(()=>expect(writes).toHaveLength(1));expect(writes[0].body.notes).toBe('Keep these instructions');expect(writes[0].body.position).toBe(7);expect(writes[0].path).toContain('/voicings/');
 await screen.findByText(/Thư viện Stage 7 đang chờ/);expect(screen.getByLabelText('Ghi chú thế bấm')).toHaveValue('Keep these instructions');
 await waitFor(()=>expect(screen.getByRole('button',{name:'Thêm thế bấm thay thế'})).toBeEnabled());fireEvent.click(screen.getByRole('button',{name:'Thêm thế bấm thay thế'}));expect(screen.getByLabelText('Đặt làm mặc định (đồng bộ schema cũ)')).not.toBeChecked();
});
