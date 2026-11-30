import {useEffect,useRef,useState} from 'react';
import {useAuth} from '../auth/AuthProvider';
import {useToast,useDashboard} from './AdminShell';
import {ChordFretboardEditor} from './ChordFretboardEditor';
import {DiagramPreview} from './LessonPreview';
import {ErrorNotice,Loading} from './common';
import {ConfirmDialog} from './ConfirmDialog';
import {sharpNotes,chordQualities,validateVoicing,parseChord} from '../../../shared/music.mjs';

type Status='NEEDS_REVIEW'|'APPROVED'|'REJECTED'|'PUBLISHED';
interface Candidate{id:string;name:string;identity:{root:number;quality:string};source:any;payload:any;status:Status;version:number;human_review:string;audit:any[];validation:any}
interface Queue{candidates:Candidate[];counts:Record<Status,number>;persistence_available:boolean;manifest_count?:number;existing_admin_count?:number}
const statuses:Status[]=['NEEDS_REVIEW','APPROVED','REJECTED','PUBLISHED'];
export function ChordReviewQueue({onDirty,onBusy}:{onDirty:(value:boolean)=>void;onBusy:(value:boolean)=>void}){
 const {api}=useAuth(),{stats}=useDashboard(),toast=useToast();
 const [queue,setQueue]=useState<Queue|null>(null),[selected,setSelected]=useState<Candidate|null>(null),[payload,setPayload]=useState<any>(null);
 const [error,setError]=useState<unknown>(null),[busy,setBusy]=useState(false),[query,setQuery]=useState(''),[root,setRoot]=useState(''),[quality,setQuality]=useState('all'),[status,setStatus]=useState('all');
 const [human,setHuman]=useState(''),[confirmed,setConfirmed]=useState(false),[makeDefault,setMakeDefault]=useState(false),[confirmation,setConfirmation]=useState<string|null>(null),[serverValidation,setServerValidation]=useState<any>(null);
 const lock=useRef(false);
 useEffect(()=>{onBusy(busy);return()=>onBusy(false);},[busy,onBusy]);
 useEffect(()=>{let alive=true;api.request<{data:Queue}>('/api/v1/admin/chords/reviews').then(r=>{if(alive)setQueue(r.data);}).catch(e=>{if(alive)setError(e);});return()=>{alive=false;};},[api]);
 const payloadDirty=!!selected&&JSON.stringify(payload)!==JSON.stringify(selected.payload);
 useEffect(()=>onDirty(payloadDirty||!!selected&&human!==selected.human_review),[payloadDirty,human,selected,onDirty]);
 const validity=selected&&payload?validateVoicing(selected.name,payload):null;
 const inRange=!!payload&&payload.base_fret>=1&&payload.base_fret<=12&&payload.frets.every((f:number)=>Number.isInteger(f)&&f>=-1&&f<=12);
 const writable=!!queue?.persistence_available&&!!stats?.writes_enabled&&!busy;
 function choose(row:Candidate){if((payloadDirty||selected&&human!==selected.human_review)&&!window.confirm('Bỏ thay đổi chưa lưu của thế bấm đang duyệt?'))return;setSelected(row);setPayload(structuredClone(row.payload));setHuman(row.human_review);setConfirmed(false);setMakeDefault(false);setServerValidation(null);setError(null);}
 async function action(kind:string){
  if(lock.current||!selected)return;lock.current=true;setBusy(true);setError(null);
  try{
   const note=human.trim().length>=10?human.trim():(human.trim()?`${human.trim()} (Đã xác nhận bởi Admin)`:'Đã kiểm tra và xác nhận bởi Admin.');
   if(kind==='quick'){
    const approved=await api.request<{data:{version:number}}>(`/api/v1/admin/chords/reviews/${selected.id}`,'PATCH',{action:'approve',version:selected.version,human_review:note,human_confirmed:true,set_default:makeDefault});
    await api.request(`/api/v1/admin/chords/reviews/${selected.id}`,'PATCH',{action:'publish',version:approved.data.version,human_review:note,human_confirmed:true,set_default:makeDefault});
   }else{
    await api.request(`/api/v1/admin/chords/reviews/${selected.id}`,'PATCH',{action:kind,version:selected.version,...(kind==='save'?{payload}:{}),human_review:kind==='approve'?note:human,human_confirmed:confirmed,set_default:kind==='default'||makeDefault});
   }
   const r=await api.request<{data:Queue}>('/api/v1/admin/chords/reviews');setQueue(r.data);
   const row=r.data.candidates.find(v=>v.id===selected.id)!;setSelected(row);setPayload(structuredClone(row.payload));setHuman(row.human_review);setConfirmed(false);setServerValidation(null);onDirty(false);toast(kind==='quick'?'Đã phê duyệt và xuất bản thế bấm.':'Đã lưu quyết định duyệt/xuất bản.','success');
  }catch(e){
   setError(e);
   if(kind==='quick'){try{const r=await api.request<{data:Queue}>('/api/v1/admin/chords/reviews');setQueue(r.data);const row=r.data.candidates.find(v=>v.id===selected.id);if(row){setSelected(row);setPayload(structuredClone(row.payload));setHuman(row.human_review);}}catch{}}
  }finally{setBusy(false);lock.current=false;setConfirmation(null);}
 }
 async function validate(){if(lock.current||!selected)return;lock.current=true;setBusy(true);try{const r=await api.request<{data:any}>('/api/v1/admin/chords/reviews/validate','POST',{name:selected.name,payload});setServerValidation(r.data);}catch(e){setError(e);}finally{setBusy(false);lock.current=false;}}
 async function refresh(){
  if(lock.current)return;if((payloadDirty||selected&&human!==selected.human_review)&&!window.confirm('Tải lại sẽ bỏ bản sửa chưa lưu. Tiếp tục?'))return;
  lock.current=true;setBusy(true);setError(null);
  try{const r=await api.request<{data:Queue}>('/api/v1/admin/chords/reviews');setQueue(r.data);const current=r.data.candidates.find(v=>v.id===selected?.id);if(current){setSelected(current);setPayload(structuredClone(current.payload));setHuman(current.human_review);}setConfirmed(false);setServerValidation(null);}catch(e){setError(e);}finally{lock.current=false;setBusy(false);}
 }
 const visible=queue?.candidates.filter(r=>(!query||r.name.toLowerCase().includes(query.toLowerCase())||parseChord(query)?.key===parseChord(r.name)?.key)&&(!root||r.identity.root===Number(root))&&(quality==='all'||r.identity.quality===quality)&&(status==='all'||r.status===status));
 return <section aria-label="Duyệt thế bấm">
  <h2>Duyệt và xuất bản thế bấm</h2><p>Kiểm tra cấu trúc và nhạc lý hỗ trợ người duyệt. Khả năng bấm thực tế phải được Admin xác nhận riêng.</p>
  <button disabled={busy} onClick={()=>{void refresh();}}>Làm mới hàng chờ</button>
  {!!error&&<ErrorNotice error={error} retry={()=>{void refresh();}}/>}
  {!queue?(!error&&<Loading/>):<>
   <p role="status">{queue.candidates.length} ứng viên · {statuses.map(s=>`${s}: ${queue.counts[s]}`).join(' · ')}</p>
   <p>{queue.manifest_count??188} từ manifest · {queue.existing_admin_count??0} bản Admin riêng. Các bản Admin giữ nguyên UUID và không tự được phê duyệt.</p>
   {!queue.persistence_available&&<p role="alert">Hàng chờ đang đọc từ manifest cục bộ. Lưu quyết định và xuất bản đang khóa: cần phê duyệt riêng migration Stage 7.5. Không có ứng viên nào được tự duyệt.</p>}
   <div className="chord-management">
    <section className="panel form-panel"><label>Tìm ứng viên<input value={query} onChange={e=>setQuery(e.target.value)}/></label>
     <label>Nốt gốc ứng viên<select value={root} onChange={e=>setRoot(e.target.value)}><option value="">Mọi nốt</option>{sharpNotes.map((n,i)=><option key={n} value={i}>{n}</option>)}</select></label>
     <label>Loại hợp âm ứng viên<select value={quality} onChange={e=>setQuality(e.target.value)}><option value="all">Tất cả</option>{Object.keys(chordQualities).map(q=><option key={q} value={q}>{q||'Major'}</option>)}</select></label>
     <label>Trạng thái duyệt<select value={status} onChange={e=>setStatus(e.target.value)}><option value="all">Tất cả</option>{statuses.map(s=><option key={s}>{s}</option>)}</select></label>
     <div className="chord-review-list">{visible?.map(r=><button className="chord-row" key={r.id} disabled={busy} onClick={()=>choose(r)}>{r.name} · ngăn {r.payload.base_fret}<small>{r.status} · {r.id.slice(0,8)}</small></button>)}</div>
     {!visible?.length&&<p>Không có ứng viên phù hợp bộ lọc.</p>}
    </section>
    <section className="panel form-panel">{!selected?<p>Chọn một ứng viên để xem, chỉnh sửa và ghi nhận duyệt.</p>:<>
     <h3>{selected.name} · {selected.status}</h3><p>Mã ứng viên: {selected.id} · phiên bản {selected.version}</p>
     <ChordFretboardEditor historyKey={selected.id+':'+selected.version} disabled={busy||selected.status==='PUBLISHED'} value={{name:selected.name,positions:payload.frets,fingers:payload.fingers,base_fret:payload.base_fret,barres:payload.barres}} onChange={v=>{setPayload({...payload,frets:v.positions,fingers:v.fingers,base_fret:v.base_fret,barres:v.barres??[]});setConfirmed(false);setServerValidation(null);}}/>
     <label>Độ khó thế bấm<select disabled={busy||selected.status==='PUBLISHED'} value={payload.difficulty} onChange={e=>setPayload({...payload,difficulty:e.target.value})}>{['basic','intermediate','advanced'].map(s=><option key={s}>{s}</option>)}</select></label>
     <label>Hướng dẫn đặt ngón<textarea disabled={busy||selected.status==='PUBLISHED'} maxLength={1000} value={payload.notes} onChange={e=>setPayload({...payload,notes:e.target.value})}/></label>
     <p>Cấu trúc: {serverValidation?serverValidation.structural.valid?'hợp lệ':'có lỗi':'kiểm tra khi lưu'}. Nhạc lý/ngón/barre: {validity?.valid?'hợp lệ':'cần sửa'}.</p>
     {!validity?.valid&&<ul role="alert">{validity?.errors.map(v=><li key={v}>{v}</li>)}</ul>}
     {!inRange&&<p role="alert">Phạm vi duyệt chỉ cho phép phím tuyệt đối 0–12 hoặc X (-1); ngăn bắt đầu 1–12.</p>}
     {serverValidation&&<ul>{[...serverValidation.structural.errors,...serverValidation.musical.errors].map((v:string)=><li key={v}>{v}</li>)}</ul>}
     <p>Chưa có đánh giá tự động về khả năng bấm thực tế. Tuning E2 A2 D3 G3 B3 E4; phạm vi duyệt 0–12.</p>
     {validity?.valid&&<DiagramPreview diagram={{name:selected.name,positions:payload.frets,fingers:payload.fingers,base_fret:payload.base_fret,barres:payload.barres}}/>}
     <button disabled={busy} onClick={()=>{void validate();}}>Kiểm tra bằng Backend</button>
     <label>Ghi nhận kiểm tra thực tế / lý do từ chối<textarea disabled={busy||selected.status==='PUBLISHED'} maxLength={2000} value={human} onChange={e=>setHuman(e.target.value)}/></label>
     <label className="checkbox"><input type="checkbox" disabled={busy||selected.status!=='NEEDS_REVIEW'} checked={confirmed} onChange={e=>setConfirmed(e.target.checked)}/>Tôi đã kiểm tra khả năng bấm/ngón tay thực tế, không chỉ dựa vào MIDI.</label>
     <label className="checkbox"><input type="checkbox" disabled={busy} checked={makeDefault} onChange={e=>setMakeDefault(e.target.checked)}/>Khi xuất bản, thay thế sơ đồ mặc định hiện tại (chỉ khi xác nhận).</label>
     <div className="dialog-actions">
      <button disabled={!writable||!inRange||selected.status==='PUBLISHED'||(!payloadDirty&&human===selected.human_review)} onClick={()=>{void action('save');}}>Lưu bản sửa để duyệt lại</button>
      <button disabled={!writable||!inRange||payloadDirty||!validity?.valid||!confirmed||selected.status!=='NEEDS_REVIEW'} onClick={()=>setConfirmation('approve')}>Phê duyệt</button>
      <button className="primary" disabled={!writable||!inRange||payloadDirty||!validity?.valid||selected.status!=='NEEDS_REVIEW'} onClick={()=>setConfirmation('quick')}>Duyệt nhanh &amp; xuất bản</button>
      <button disabled={!writable||payloadDirty||human.trim().length<3||!['NEEDS_REVIEW','APPROVED'].includes(selected.status)} onClick={()=>setConfirmation('reject')}>Từ chối</button>
      <button disabled={!writable||payloadDirty||human!==selected.human_review||selected.status!=='APPROVED'} onClick={()=>setConfirmation('publish')}>Xuất bản</button>
      <button disabled={!writable||selected.status!=='PUBLISHED'} onClick={()=>setConfirmation('unpublish')}>Ẩn thế bấm</button>
      <button disabled={!writable||selected.status!=='PUBLISHED'} onClick={()=>setConfirmation('default')}>Chọn làm mặc định</button>
     </div>
     <details><summary>Nguồn ứng viên và lịch sử duyệt</summary><pre className="chord-review-source">{JSON.stringify({source:selected.source,audit:selected.audit},null,2)}</pre></details>
    </>}</section>
   </div>
  </>}
  {confirmation&&<ConfirmDialog title={`Xác nhận ${confirmation}?`} busy={busy} onCancel={()=>setConfirmation(null)} onConfirm={()=>{void action(confirmation);}}><p>Chỉ áp dụng cho ứng viên đã chọn. {confirmation==='unpublish'?'Ảnh hưởng hiển thị cho User; mặc định trước đó sẽ được phục hồi nếu cần.':makeDefault||confirmation==='default'?'Bạn đang cho phép thay sơ đồ mặc định của hợp âm này.':'Không thay sơ đồ mặc định khi xuất bản thay thế.'}</p></ConfirmDialog>}
 </section>;
}
