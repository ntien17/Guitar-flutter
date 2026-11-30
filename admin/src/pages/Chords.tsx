import { useEffect,useRef,useState } from 'react';
import { useBlocker } from 'react-router-dom';
import { useAuth } from '../auth/AuthProvider';
import { useDashboard,useToast } from '../components/AdminShell';
import { ChordFretboardEditor } from '../components/ChordFretboardEditor';
import { DiagramPreview } from '../components/LessonPreview';
import { ErrorNotice,Loading } from '../components/common';
import { ConfirmDialog } from '../components/ConfirmDialog';
import {ChordReviewQueue} from '../components/ChordReviewQueue';
import { parseChord,validateVoicing,inferBarres,sharpNotes,flatNotes,chordQualities,type Barre } from '../../../shared/music.mjs';

interface Chord {id:string;name:string;level:string;positions:number[];fingers:number[];base_fret:number}
const blank={name:'C',level:'basic',positions:[-1,3,2,0,1,0],fingers:[0,3,2,0,1,0],base_fret:1};
export function ChordsPage(){
  const {api}=useAuth(),{stats}=useDashboard(),toast=useToast();
  const [rows,setRows]=useState<Chord[]|null>(null),[form,setForm]=useState(blank),[id,setId]=useState<string|null>(null),[voiceId,setVoiceId]=useState<string|null>(null);
  const [voices,setVoices]=useState<any[]>([]),[mode,setMode]=useState<'default'|'voicing'>('default'),[isDefault,setIsDefault]=useState(false);
  const [dirty,setDirty]=useState(false),[busy,setBusy]=useState(false),[error,setError]=useState<unknown>(null),[query,setQuery]=useState(''),[revision,setRevision]=useState(0);
  const [barres,setBarres]=useState<Barre[]>([]);
  const [rootFilter,setRootFilter]=useState(''),[qualityFilter,setQualityFilter]=useState('all');
  const [extensions,setExtensions]=useState<boolean|null>(null),[position,setPosition]=useState(0),[notes,setNotes]=useState('');
  const [deleteId,setDeleteId]=useState<string|null>(null);
  const [showReviews,setShowReviews]=useState(false);
  const lock=useRef(false),editGeneration=useRef(0),blocker=useBlocker(dirty||busy);
  useEffect(()=>()=>{editGeneration.current++;},[]);
  useEffect(()=>{if(!dirty)return;const warn=(e:BeforeUnloadEvent)=>{e.preventDefault();e.returnValue='';};window.addEventListener('beforeunload',warn);return()=>window.removeEventListener('beforeunload',warn);},[dirty]);
  useEffect(()=>{let alive=true;api.request<{data:Chord[]}>('/api/v1/admin/chords').then(v=>{if(alive)setRows(v.data);}).catch(e=>{if(alive)setError(e);});return()=>{alive=false;};},[api,revision]);
  const change=(next:typeof blank)=>{if(next.positions!==form.positions||next.fingers!==form.fingers)setBarres(inferBarres(next.positions,next.fingers));setForm(next);setDirty(true);};
  const validity=validateVoicing(form.name,{frets:form.positions,fingers:form.fingers,base_fret:form.base_fret,barres});
  const identity=parseChord(form.name),duplicate=rows?.find(row=>row.id!==id&&parseChord(row.name)?.key===identity?.key);
  async function edit(row:Chord){
    if(dirty&&!window.confirm('Bỏ thay đổi chưa lưu để mở hợp âm khác?'))return;
    const generation=++editGeneration.current;setVoices([]);setExtensions(null);setPosition(0);setNotes('');setIsDefault(false);
    const hasShape=validateVoicing(row.name,{frets:row.positions,fingers:row.fingers,base_fret:row.base_fret??1}).valid;
    setBarres(hasShape?inferBarres(row.positions,row.fingers):[]);setForm({name:row.name,level:row.level,positions:hasShape?[...row.positions]:[-1,-1,-1,-1,-1,-1],fingers:hasShape?[...row.fingers]:[0,0,0,0,0,0],base_fret:row.base_fret??1});setId(row.id);setVoiceId(null);setMode(hasShape?'default':'voicing');setDirty(false);setError(null);
    try{const v=await api.request<{data:{voicings:any[];extensions_available:boolean}}>(`/api/v1/admin/chords/${row.id}`);if(generation!==editGeneration.current)return;setExtensions(v.data.extensions_available);setVoices(v.data.voicings);const current=v.data.voicings.find(v=>v.is_default&&!v.id.startsWith('legacy:'));if(current){setMode('voicing');setVoiceId(current.id);setIsDefault(true);setPosition(current.position);setNotes(current.notes??'');setBarres(current.barres??inferBarres(current.frets,current.fingers));}}catch(e){if(generation===editGeneration.current){setVoices([]);setError(e);}}
  }
  async function removeVoicing(){
    if(lock.current||!id||!deleteId)return;lock.current=true;setBusy(true);setError(null);
    try{
      await api.request(`/api/v1/admin/chords/${id}/voicings/${deleteId}`,'DELETE');
      const detail=await api.request<{data:{voicings:any[]}}>(`/api/v1/admin/chords/${id}`);setVoices(detail.data.voicings);
      if(voiceId===deleteId){setVoiceId(null);setMode('voicing');setForm({...form,positions:[-1,-1,-1,-1,-1,-1],fingers:[0,0,0,0,0,0]});setBarres([]);setIsDefault(false);setDirty(false);}
      setDeleteId(null);setRevision(v=>v+1);toast('Đã xóa thế bấm thay thế.','success');
    }catch(e){setError(e);setDeleteId(null);}finally{lock.current=false;setBusy(false);}
  }
  async function save(publish=false){
    if(lock.current||!validity.valid||duplicate)return;lock.current=true;setBusy(true);setError(null);
    try{
      if(mode==='default'){
        const r=await api.request<{data:Chord}>(id?`/api/v1/admin/chords/${id}`:'/api/v1/admin/chords',id?'PATCH':'POST',form);setId(r.data.id);
        const detail=await api.request<{data:{voicings:any[];extensions_available:boolean}}>(`/api/v1/admin/chords/${r.data.id}`);setVoices(detail.data.voicings);setExtensions(detail.data.extensions_available);
      }else if(id){
        const result=await api.request<{data:{id:string}}>(`/api/v1/admin/chords/${id}/voicings${voiceId?'/'+voiceId:''}`,voiceId?'PATCH':'POST',{
          frets:form.positions,fingers:form.fingers,base_fret:form.base_fret,barres,difficulty:form.level,position,is_default:isDefault,notes,...(publish&&!voiceId?{publish:true}:{})});
        setVoiceId(result.data.id);
        const current=await api.request<{data:{voicings:any[]}}>(`/api/v1/admin/chords/${id}`);setVoices(current.data.voicings);
      }
      setDirty(false);setRevision(v=>v+1);toast(publish?'Đã lưu và xuất bản thế bấm.':'Đã lưu hợp âm/thế bấm.','success');
    }catch(e){setError(e);}finally{lock.current=false;setBusy(false);}
  }
  return <>
    <button disabled={busy} onClick={()=>{if(dirty&&!window.confirm('Bỏ thay đổi chưa lưu để chuyển chế độ?'))return;setDirty(false);setError(null);setShowReviews(v=>!v);}}>{showReviews?'Quay lại thư viện hợp âm':'Duyệt 188 thế bấm ứng viên'}</button>
    <div className="page-heading"><div><p className="eyebrow">GUITAR DICTIONARY</p><h1>Quản lý hợp âm</h1><p>Thế bấm phải đúng nốt, ngón và barre trước khi lưu.</p></div>
      <details><summary>Quản lý nâng cao</summary><button disabled={busy||showReviews} onClick={()=>{if(dirty&&!window.confirm('Bỏ thay đổi chưa lưu?'))return;editGeneration.current++;setForm(blank);setBarres(inferBarres(blank.positions,blank.fingers));setId(null);setMode('default');setVoiceId(null);setVoices([]);setExtensions(null);setPosition(0);setNotes('');setIsDefault(false);setDirty(false);}}>Hợp âm mới</button></details></div>
    {blocker.state==='blocked'&&<ConfirmDialog title="Rời trang khi chưa lưu?" busy={busy} onCancel={()=>blocker.reset()} onConfirm={()=>blocker.proceed()}><p>Thay đổi đang soạn sẽ bị bỏ.</p></ConfirmDialog>}
    {deleteId&&<ConfirmDialog title="Xóa thế bấm thay thế?" busy={busy} onCancel={()=>setDeleteId(null)} onConfirm={()=>{void removeVoicing();}}><p>Chỉ xóa thế bấm đã chọn. Hợp âm và thế bấm mặc định được giữ nguyên.</p></ConfirmDialog>}
    {!!error&&<ErrorNotice error={error} retry={()=>setRevision(v=>v+1)} />}
    {showReviews?<ChordReviewQueue onDirty={setDirty} onBusy={setBusy}/>:<div className="chord-management">
      <section className="panel form-panel"><label>Tìm hợp âm<input value={query} onChange={e=>setQuery(e.target.value)} /></label>
        <label>Lọc nốt gốc<select value={rootFilter} onChange={e=>setRootFilter(e.target.value)}><option value="">Mọi nốt</option>{sharpNotes.map((n,i)=><option key={n} value={i}>{n===flatNotes[i]?n:n+'/'+flatNotes[i]}</option>)}</select></label>
        <label>Lọc nhóm<select value={qualityFilter} onChange={e=>setQualityFilter(e.target.value)}><option value="all">Tất cả</option>{Object.keys(chordQualities).map(q=><option key={q} value={q}>{q||'Major'}</option>)}</select></label>
        {!rows?<Loading/>:rows.filter(r=>{const c=parseChord(r.name);return(rootFilter===''||c?.root===Number(rootFilter))&&(qualityFilter==='all'||c?.quality===qualityFilter)&&(r.name.toLowerCase().includes(query.toLowerCase())||c?.key===parseChord(query)?.key);}).map(r=><button className="chord-row" key={r.id} disabled={busy} onClick={()=>{void edit(r);}}>{r.name} · {r.level}<small>{id===r.id?`${voices.length} thế bấm hiển thị`:typeof (r as any).voicing_count==='number'?`${(r as any).voicing_count} voicing chuẩn hóa`:'Default cũ / số voicing chưa xác định'}</small></button>)}
        {rows&&<p role="status">{rows.length} hợp âm từ API.</p>}
        {rows?.length===0&&<p>Chưa có hợp âm. Chưa có dữ liệu mẫu nào được tự tạo.</p>}
      </section>
      <section className="panel form-panel"><h2>{id?'Chỉnh sửa':'Tạo hợp âm'} · {mode==='default'?'mặc định cũ':'voicing'}</h2>
        <form onSubmit={e=>{e.preventDefault();void save();}}><fieldset disabled={busy||!stats?.writes_enabled}>
          <label><span className="required-label">Tên hợp âm</span><input value={form.name} disabled={mode==='voicing'} required onChange={e=>change({...form,name:e.target.value})}/></label>
          {!identity&&<span className="field-error">Tên hợp âm chưa được hỗ trợ (ví dụ: C, Am, D7, F#m7, C/E).</span>}
          <div className="two-columns"><label>Nốt gốc<select disabled={mode==='voicing'} value={identity?.root??0} onChange={e=>change({...form,name:sharpNotes[Number(e.target.value)]+(identity?.quality??'')+(identity?.bass==null?'':'/'+sharpNotes[identity.bass])})}>{sharpNotes.map((n,i)=><option key={n} value={i}>{n===flatNotes[i]?n:n+'/'+flatNotes[i]}</option>)}</select></label>
          <label>Nhóm hợp âm<select disabled={mode==='voicing'} value={identity?.quality??''} onChange={e=>change({...form,name:sharpNotes[identity?.root??0]+e.target.value+(identity?.bass==null?'':'/'+sharpNotes[identity.bass])})}>{Object.keys(chordQualities).map(q=><option key={q} value={q}>{q||'Major'}</option>)}</select></label></div>
          {duplicate&&<p role="alert">Đã có {duplicate.name} hoặc tên tương đương. <button type="button" onClick={()=>{void edit(duplicate);}}>Mở hợp âm đã có</button></p>}
          <p>Đổi root/quality không tự tạo thế bấm: hãy nhập đúng phím và ngón bên dưới.</p>
          <p>Nốt cấu thành: {parseChord(form.name)?.notes.join(' · ')??'Tên chưa được hỗ trợ'}</p>
          <div className="two-columns">
          <label>Độ khó<select value={form.level} onChange={e=>change({...form,level:e.target.value})}>{['basic','intermediate','advanced'].map(v=><option key={v}>{v}</option>)}</select></label></div>
          <p>Dây 6 → 1: E A D G B e. Chọn X/O hoặc một phím; ngón lặp cùng phím tạo barre.</p>
          <ChordFretboardEditor disabled={busy||!stats?.writes_enabled} historyKey={`${id??'new'}:${voiceId??'legacy'}`} value={{...form,barres}} onChange={next=>{change({...form,positions:next.positions,fingers:next.fingers,base_fret:next.base_fret});setBarres(next.barres??inferBarres(next.positions,next.fingers));}}/>
          {validity.valid?<DiagramPreview diagram={{...form,barres}}/>:<ul role="alert">{validity.errors.map(v=><li key={v}>{v}</li>)}</ul>}
          {mode==='voicing'&&<><label>Thứ tự thế bấm<input type="number" min={0} max={100} value={position} onChange={e=>{setPosition(Number(e.target.value));setDirty(true);}}/></label><label>Ghi chú thế bấm<textarea maxLength={1000} value={notes} onChange={e=>{setNotes(e.target.value);setDirty(true);}}/></label><label className="checkbox"><input type="checkbox" checked={isDefault} onChange={e=>{setIsDefault(e.target.checked);setDirty(true);}}/>Đặt làm mặc định (đồng bộ schema cũ)</label></>}
          <button className="primary" disabled={!validity.valid||busy||!!duplicate} type="submit">{busy?'Đang lưu…':'Lưu hợp âm / thế bấm'}</button>
          {mode==='voicing'&&!voiceId&&id&&<button type="button" className="primary" disabled={!validity.valid||busy||!!duplicate} onClick={()=>{void save(true);}}>{busy?'Đang lưu…':'Lưu & xuất bản ngay'}</button>}
        </fieldset></form>
        {id&&<><h3>Các thế bấm</h3><button disabled={busy||extensions!==true||!stats?.writes_enabled} onClick={()=>{setMode('voicing');setVoiceId(null);setIsDefault(false);setPosition(voices.length);setNotes('');setBarres([]);setForm({...form,positions:[-1,-1,-1,-1,-1,-1],fingers:[0,0,0,0,0,0],base_fret:1});setDirty(true);}}>Thêm thế bấm thay thế</button>
          {mode==='voicing'&&!voiceId&&<p role="status">Đang tạo thế bấm thay thế mới cho {form.name}. Chọn các phím trên cần đàn rồi bấm Lưu hợp âm / thế bấm; sau đó vào Duyệt 188 thế bấm ứng viên để xuất bản lên Flutter.</p>}
          {extensions===true&&voices.length===0&&<p role="status">Chưa có thế bấm được xác minh. Vẽ và kiểm tra thế bấm trước khi lưu.</p>}
          {extensions===false&&<p role="status">Chưa có schema/RPC voicing trên Development. Vẫn có thể sửa thế bấm cũ; thêm nhiều thế bấm đang chờ phê duyệt.</p>}
          {voices.map(v=><button className="chord-row" key={v.id} disabled={busy} onClick={()=>{if(dirty&&!window.confirm('Bỏ thay đổi chưa lưu?'))return;setMode(v.id.startsWith('legacy:')?'default':'voicing');setVoiceId(v.id.startsWith('legacy:')?null:v.id);setForm({...form,positions:v.frets,fingers:v.fingers,base_fret:v.base_fret,level:v.difficulty});setIsDefault(v.is_default);setBarres(v.barres??inferBarres(v.frets,v.fingers));setPosition(v.position??0);setNotes(v.notes??'');setDirty(false);}}>Ngăn {v.base_fret} · {v.is_default?'Mặc định':'Thay thế'}</button>)}
          {voiceId&&!isDefault&&<button disabled={busy||dirty||!stats?.writes_enabled} onClick={()=>setDeleteId(voiceId)}>Xóa thế bấm đang chọn</button>}
          <p className="muted">Nhiều voicing cần schema Stage 7 được phê duyệt; lỗi schema không tạo dữ liệu thay thế.</p></>}
      </section>
    </div>}
  </>;
}
