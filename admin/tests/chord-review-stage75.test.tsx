// Local HTTP/UI fixtures, not hosted publishing evidence.
import {it,expect,vi} from 'vitest';import {render,screen,fireEvent,within,waitFor} from '@testing-library/react';
import sourceManifest from '../../supabase/review/data/stage7_2_chord_frets12.proposed.json';
import {AdminApp} from '../src/App';import {AuthProvider} from '../src/auth/AuthProvider';import type {AuthPort} from '../src/lib/auth';import {parseChord} from '../../shared/music.mjs';
const admin='11111111-1111-4111-8111-111111111111';
function open({persistence=true,fail=false}={}){
 const manifest=structuredClone(sourceManifest);
 const candidates=manifest.identities.flatMap((c:any)=>c.voicings.map((v:any)=>({id:v.id,name:c.name,identity:parseChord(c.name),payload:{frets:v.frets,fingers:v.fingers,barres:v.barres,base_fret:v.base_fret,difficulty:v.difficulty,position:v.position,is_default:false,notes:v.notes},status:'NEEDS_REVIEW',version:0,human_review:'',audit:[],source:{voicing:v}})));
 const writes:any[]=[];const json=(data:unknown)=>new Response(JSON.stringify({data}),{headers:{'Content-Type':'application/json'}});
 vi.stubGlobal('fetch',vi.fn<typeof fetch>(async(input,init)=>{
  const path=new URL(String(input)).pathname;
  if(path.endsWith('/auth/me'))return json({id:admin,role:'admin',roleSource:'trusted_server',accountStatus:'active',adminEnabled:true});
  if(path.endsWith('/dashboard'))return json({lessons:{draft:0,published:0,archived:0},writes_enabled:true});
  if(path.endsWith('/reviews')&&(!init?.method||init.method==='GET'))return json({candidates,counts:Object.fromEntries(['NEEDS_REVIEW','APPROVED','REJECTED','PUBLISHED'].map(s=>[s,candidates.filter((c:any)=>c.status===s).length])),persistence_available:persistence});
  if(init?.method==='PATCH'){
   const body=JSON.parse(String(init.body));writes.push(body);
   if(fail)return new Response(JSON.stringify({error:{code:'REVIEW_VERSION_CONFLICT'},requestId:'fixture-conflict'}),{status:409,headers:{'Content-Type':'application/json'}});
   const row=candidates.find((c:any)=>c.id===path.split('/').at(-1));row.version++;row.status=({save:'NEEDS_REVIEW',approve:'APPROVED',reject:'REJECTED',publish:'PUBLISHED',unpublish:'APPROVED',default:'PUBLISHED'} as any)[body.action];if(body.payload)row.payload=body.payload;row.human_review=body.human_review;return json(row);
  }
  if(path.endsWith('/chords'))return json([]);
  return json({});
 }));
 const port:AuthPort={async getSession(){return{user_id:admin,access_token:'fixture-only'};},subscribe(){return()=>{};},async signIn(){},async signOut(){}};
 vi.spyOn(window,'confirm').mockReturnValue(true);window.location.hash='#/chords';const view=render(<AuthProvider port={port} base="https://api.example.invalid"><AdminApp/></AuthProvider>);return{writes,...view};
}
async function queue(){fireEvent.click(await screen.findByRole('button',{name:'Duyệt 188 thế bấm ứng viên'}));await screen.findByText(/188 ứng viên/);}
async function chooseC(){fireEvent.click(screen.getByRole('button',{name:/^C · ngăn 1.*NEEDS_REVIEW/}));}
async function confirm(){fireEvent.click(within(screen.getByRole('dialog')).getByRole('button',{name:'Xác nhận'}));await waitFor(()=>expect(screen.queryByRole('dialog')).not.toBeInTheDocument());}
it('Shows 188 pending candidates and filters; absent migration explicitly locks persistence/publishing',async()=>{
 const f=open({persistence:false});await queue();expect(f.container.querySelectorAll('.chord-review-list .chord-row')).toHaveLength(188);
 fireEvent.change(screen.getByLabelText('Nốt gốc ứng viên'),{target:{value:'0'}});fireEvent.change(screen.getByLabelText('Loại hợp âm ứng viên'),{target:{value:'maj7'}});
 expect(f.container.querySelectorAll('.chord-review-list .chord-row')).toHaveLength(1);
 fireEvent.click(screen.getByRole('button',{name:/^Cmaj7 ·/}));await screen.findByText(/Hàng chờ đang đọc từ manifest/);expect(screen.getByRole('button',{name:'Phê duyệt'})).toBeDisabled();expect(screen.getByRole('button',{name:'Xuất bản'})).toBeDisabled();expect(f.writes).toHaveLength(0);
});
it('Human confirmation → approve → publish → unpublish uses explicit versions and confirmations',async()=>{
 const f=open();await queue();await chooseC();expect(screen.getByRole('button',{name:'Phê duyệt'})).toBeDisabled();expect(screen.getByRole('button',{name:'Xuất bản'})).toBeDisabled();
 fireEvent.change(screen.getByLabelText('Ghi nhận kiểm tra thực tế / lý do từ chối'),{target:{value:'Physically played and reviewed finger placement'}});
 fireEvent.click(screen.getByLabelText(/Tôi đã kiểm tra khả năng bấm/));fireEvent.click(screen.getByRole('button',{name:'Phê duyệt'}));expect(f.writes).toHaveLength(0);await confirm();
 expect(f.writes[0]).toMatchObject({action:'approve',version:0,human_confirmed:true,set_default:false});await waitFor(()=>expect(screen.getByRole('button',{name:'Xuất bản'})).toBeEnabled());
 fireEvent.click(screen.getByRole('button',{name:'Xuất bản'}));await confirm();expect(f.writes[1]).toMatchObject({action:'publish',version:1,set_default:false});expect(screen.getByLabelText('Hướng dẫn đặt ngón')).toBeDisabled();
 fireEvent.click(screen.getByRole('button',{name:'Ẩn thế bấm'}));await confirm();expect(f.writes[2]).toMatchObject({action:'unpublish',version:2});
});
it('Failed save preserves corrected payload and does not silently approve or publish',async()=>{
 const f=open({fail:true});await queue();await chooseC();fireEvent.change(screen.getByLabelText('Hướng dẫn đặt ngón'),{target:{value:'Keep this edited physical instruction'}});
 fireEvent.click(screen.getByRole('button',{name:'Lưu bản sửa để duyệt lại'}));await screen.findByText(/Ứng viên đã được thay đổi ở phiên khác/);
 expect(screen.getByLabelText('Hướng dẫn đặt ngón')).toHaveValue('Keep this edited physical instruction');expect(f.writes[0].payload.notes).toBe('Keep this edited physical instruction');expect(f.writes[0].action).toBe('save');expect(screen.getByRole('button',{name:'Xuất bản'})).toBeDisabled();
});
it('Quick approve and publish works after physical confirmation even with a short note',async()=>{
 const f=open();await queue();await chooseC();
 fireEvent.change(screen.getByLabelText('Ghi nhận kiểm tra thực tế / lý do từ chối'),{target:{value:'ok'}});
 expect(screen.getByRole('button',{name:'Phê duyệt'})).toBeDisabled();
 fireEvent.click(screen.getByLabelText(/Tôi đã kiểm tra khả năng bấm/));
 expect(screen.getByRole('button',{name:'Phê duyệt'})).toBeEnabled();
 const quick=screen.getByRole('button',{name:'Duyệt nhanh & xuất bản'});
 expect(quick).toBeEnabled();
 fireEvent.click(quick);await confirm();
 expect(f.writes).toHaveLength(2);
 expect(f.writes[0]).toMatchObject({action:'approve',version:0,human_confirmed:true});
 expect(f.writes[1]).toMatchObject({action:'publish',version:1,human_confirmed:true});
});
