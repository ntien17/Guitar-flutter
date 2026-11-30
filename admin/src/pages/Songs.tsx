import { useEffect,useRef,useState } from 'react';
import { Link,useBlocker,useNavigate,useParams } from 'react-router-dom';
import { useAuth } from '../auth/AuthProvider';
import { useDashboard,useToast } from '../components/AdminShell';
import { ErrorNotice,Loading } from '../components/common';
import { ConfirmDialog } from '../components/ConfirmDialog';
import { DiagramPreview } from '../components/LessonPreview';
import { ApiError } from '../lib/api';
import { parseSong,parseChord,transposeChord,normalizeSearch,type SongDocument } from '../../../shared/music.mjs';
import type { Page } from '../types';

const toSlug=(value:string)=>normalizeSearch(value).replace(/[^a-z0-9]+/g,'-').replace(/^-|-$/g,'').slice(0,200);
const isValidSongKey=(value:string)=>{const c=parseChord(value.trim());return c!==null&&c.bass===null&&['','m'].includes(c.quality);};

type Taxon={id:string;name:string;active:boolean};
interface SongForm {title:string;slug:string;composer:string;artist:string;genre_ids:string[];rhythm_id:string|null;original_key:string;arrangement_key:string;default_capo:number;difficulty:string;description:string;content_raw:string;source_url:string;attribution:string;content_rights_status:string;voicing_ids:string[]}
const blank:SongForm={title:'',slug:'',composer:'',artist:'',genre_ids:[],rhythm_id:null,original_key:'C',arrangement_key:'C',default_capo:0,difficulty:'basic',description:'',content_raw:'',source_url:'',attribution:'',content_rights_status:'unknown',voicing_ids:[]};
type Song=SongForm&{id:string;status:string;updated_at:string};

export function SongContentPreview({document,semitones=0}:{document:SongDocument;semitones?:number}){
  return <div className="song-content" aria-label="Xem trước lời và hợp âm">{document.lines.map((line,i)=><div key={i} className={line.kind==='section'?'song-section':'song-line'}>{line.tokens.map((t,j)=>{
    if(t.type==='text')return j>0&&line.tokens[j-1]?.type==='chord'?null:<span key={j}>{t.value}</span>;
    return <span className="song-syllable" key={j}><strong>{transposeChord(t.value,semitones)}</strong><span>{line.tokens[j+1]?.type==='text'?line.tokens[j+1]!.value:'\u00a0'}</span></span>;
  })}{line.tokens.length===0&&'\u00a0'}</div>)}</div>;
}

export function SongsPage(){
  const {api}=useAuth(),{stats}=useDashboard();
  const [data,setData]=useState<Page<Song>|null>(null),[q,setQ]=useState(''),[status,setStatus]=useState(''),[page,setPage]=useState(1),[error,setError]=useState<unknown>(null),[revision,setRevision]=useState(0);
  const [action,setAction]=useState<{song:Song;kind:string}|null>(null),[busy,setBusy]=useState(false);const lock=useRef(false);
  useEffect(()=>{let alive=true;const timer=setTimeout(()=>{setData(null);setError(null);api.request<Page<Song>>(`/api/v1/admin/songs?${new URLSearchParams({q,page:String(page),page_size:'12',...(status?{status}:{})})}`).then(v=>{if(alive)setData(v);}).catch(e=>{if(alive)setError(e);});},250);return()=>{alive=false;clearTimeout(timer);};},[api,q,status,page,revision]);
  async function changeStatus(){if(!action||lock.current)return;lock.current=true;setBusy(true);try{await api.request(`/api/v1/admin/songs/${action.song.id}/${action.kind}`,'POST');setAction(null);setRevision(v=>v+1);}catch(e){setError(e);}finally{lock.current=false;setBusy(false);}}
  return <>
    <div className="page-heading"><div><h1>Thư viện bài hát</h1><p>Bản nháp, quyền nội dung và bản phối được quản lý riêng.</p></div><Link className="button primary" to="/songs/new">Thêm bài hát</Link></div>
    <div className="toolbar"><label>Tìm bài hát<input type="search" maxLength={100} value={q} onChange={e=>{setQ(e.target.value);setPage(1);}}/></label><label>Trạng thái bài hát<select value={status} onChange={e=>{setStatus(e.target.value);setPage(1);}}><option value="">Tất cả</option>{['draft','published','archived'].map(s=><option key={s}>{s}</option>)}</select></label></div>
    {!!error&&<ErrorNotice error={error} retry={()=>setRevision(v=>v+1)}/>}
    {!data&&!error?<Loading/>:data&&!data.data.length?<div className="empty">Chưa có bài hát phù hợp.</div>:<div className="panel table-scroll"><table><thead><tr><th>Bài hát</th><th>Tone bản phối / Capo</th><th>Trạng thái</th><th>Thao tác</th></tr></thead><tbody>{data?.data.map(row=><tr key={row.id}><td><Link to={`/songs/${row.id}`}>{row.title}</Link><small>{row.artist} · {row.composer}</small></td><td>{row.arrangement_key} · {row.default_capo}</td><td><span className={`badge ${row.status}`}>{row.status}</span></td><td><Link to={`/songs/${row.id}`}>Sửa / Preview / Publish</Link><button disabled={busy||!stats?.writes_enabled} onClick={()=>setAction({song:row,kind:row.status==='archived'?'restore':'archive'})}>{row.status==='archived'?'Khôi phục':'Lưu trữ'}</button></td></tr>)}</tbody></table></div>}
    {data&&<div className="pagination"><span>{data.meta.total} bài · Trang {page}</span><div><button disabled={page<=1} onClick={()=>setPage(v=>v-1)}>Trước</button><button disabled={page*12>=data.meta.total} onClick={()=>setPage(v=>v+1)}>Sau</button></div></div>}
    {action&&<ConfirmDialog title="Thay đổi trạng thái bài hát?" busy={busy} onCancel={()=>setAction(null)} onConfirm={()=>{void changeStatus();}}><p>{action.song.title} → {action.kind==='archive'?'archived':'draft'}. Không xóa nội dung.</p>{!!error&&<ErrorNotice error={error}/>}</ConfirmDialog>}
    <TaxonomyManager/>
  </>;
}
function TaxonomyManager(){
  const {api}=useAuth(),{stats}=useDashboard();
  const [table,setTable]=useState('genres'),[rows,setRows]=useState<Taxon[]>([]),[id,setId]=useState(''),[name,setName]=useState(''),[active,setActive]=useState(true),[error,setError]=useState<unknown>(null),[busy,setBusy]=useState(false),[revision,setRevision]=useState(0);const lock=useRef(false);
  useEffect(()=>{let alive=true;api.request<{data:Taxon[]}>(`/api/v1/admin/${table}`).then(v=>{if(alive)setRows(v.data);}).catch(e=>{if(alive)setError(e);});return()=>{alive=false;};},[api,table,revision]);
  return <details className="panel form-panel"><summary>Quản lý thể loại & điệu đệm</summary><form onSubmit={async e=>{e.preventDefault();if(lock.current)return;lock.current=true;setBusy(true);setError(null);try{await api.request(`/api/v1/admin/${table}${id?'/'+id:''}`,id?'PATCH':'POST',{name,active});setRevision(v=>v+1);setName('');setId('');}catch(e){setError(e);}finally{lock.current=false;setBusy(false);}}}>
    <fieldset disabled={busy||!stats?.writes_enabled}><label>Danh mục<select value={table} onChange={e=>{setTable(e.target.value);setId('');setName('');setError(null);}}><option value="genres">Thể loại</option><option value="rhythms">Điệu đệm</option></select></label><label>Mục hiện có<select value={id} onChange={e=>{setId(e.target.value);const row=rows.find(v=>v.id===e.target.value);setName(row?.name??'');setActive(row?.active??true);}}><option value="">Tạo mới</option>{rows.map(r=><option key={r.id} value={r.id}>{r.name}</option>)}</select></label><label>Tên danh mục<input required maxLength={100} value={name} onChange={e=>setName(e.target.value)}/></label><label className="checkbox"><input type="checkbox" checked={active} onChange={e=>setActive(e.target.checked)}/>Đang dùng</label><button type="submit">Lưu danh mục</button></fieldset>{!!error&&<ErrorNotice error={error}/>}</form></details>;
}

export function SongEditor(){
  const {id}=useParams(),{api}=useAuth(),{stats}=useDashboard(),navigate=useNavigate(),toast=useToast();
  const [form,setForm]=useState<SongForm>(blank),[saved,setSaved]=useState<SongForm>(blank),[loading,setLoading]=useState(!!id),[busy,setBusy]=useState(false),[error,setError]=useState<unknown>(null),[status,setStatus]=useState('draft');
  const [genres,setGenres]=useState<Taxon[]>([]),[rhythms,setRhythms]=useState<Taxon[]>([]),[chords,setChords]=useState<any[]>([]),[voices,setVoices]=useState<{name:string;rows:any[]}|null>(null);
  const [publish,setPublish]=useState(false),[rights,setRights]=useState(false),[slugEdited,setSlugEdited]=useState(false),[attempted,setAttempted]=useState(false);const dirty=JSON.stringify(form)!==JSON.stringify(saved),lock=useRef(false),savedId=useRef(id),allowNav=useRef(false);
  const [loadError,setLoadError]=useState<unknown>(null),[loadRevision,setLoadRevision]=useState(0);
  const blocker=useBlocker(()=>!allowNav.current&&(dirty||busy)),document=parseSong(form.content_raw);
  const showErrors=dirty||attempted;
  const fieldErrors={
    title:!form.title.trim()?'Bắt buộc nhập tên bài hát.':'',
    slug:!form.slug.trim()?'Bắt buộc nhập slug.':!/^[a-z0-9]+(?:-[a-z0-9]+)*$/.test(form.slug)?'Slug chỉ gồm chữ thường không dấu (a-z), số (0-9) và dấu "-" ở giữa.':'',
    composer:'',
    artist:!form.artist.trim()?'Bắt buộc nhập tên ca sĩ.':'',
    original_key:!isValidSongKey(form.original_key)?'Tone phải là hợp âm trưởng/thứ hợp lệ (ví dụ: C, Am, F#m, Bb).':'',
    arrangement_key:!isValidSongKey(form.arrangement_key)?'Tone bản phối phải là hợp âm trưởng/thứ hợp lệ (ví dụ: C, Am, D).':'',
    source_url:form.source_url.trim()&&!/^https:\/\/\S+/.test(form.source_url.trim())?'Nguồn phải là URL bắt đầu bằng https://.':'',
    content_raw:!form.content_raw.trim()?'Bắt buộc nhập lời và hợp âm [Chord].':'',
  };
  useEffect(()=>{if(!dirty&&!busy)return;const warn=(e:BeforeUnloadEvent)=>{e.preventDefault();e.returnValue='';};window.addEventListener('beforeunload',warn);return()=>window.removeEventListener('beforeunload',warn);},[dirty,busy]);
  useEffect(()=>{let alive=true;savedId.current=id;setLoading(!!id);setError(null);setLoadError(null);
    if(!id){setForm(blank);setSaved(blank);setStatus('draft');setSlugEdited(false);}
    else api.request<{data:Song}>(`/api/v1/admin/songs/${id}`).then(({data})=>{if(alive){const next=Object.fromEntries(Object.entries(blank).map(([k,v])=>[k,data[k as keyof Song]??v])) as unknown as SongForm;setForm(next);setSaved(next);setStatus(data.status);setSlugEdited(true);}}).catch(e=>{if(alive)setLoadError(e);}).finally(()=>{if(alive)setLoading(false);});
    return()=>{alive=false;};},[api,id,loadRevision]);
  useEffect(()=>{let alive=true;Promise.all([api.request<{data:Taxon[]}>('/api/v1/admin/genres'),api.request<{data:Taxon[]}>('/api/v1/admin/rhythms'),api.request<{data:any[]}>('/api/v1/admin/chords')]).then(([g,r,c])=>{if(alive){setGenres(g.data);setRhythms(r.data);setChords(c.data);}}).catch(e=>{if(alive)setError(e);});return()=>{alive=false;};},[api]);
  function change<K extends keyof SongForm>(key:K,value:SongForm[K]){
    if(key==='slug'){setSlugEdited(String(value).trim().length>0);}
    if(key==='title'&&!id&&!slugEdited){setForm(v=>({...v,title:String(value),slug:toSlug(String(value))}));return;}
    setForm(v=>({...v,[key]:value}));
  }
  async function save(withPublish=false){
    if(lock.current||document.errors.length)return;lock.current=true;setBusy(true);setError(null);
    try{const response=await api.request<{data:Song}>(savedId.current?`/api/v1/admin/songs/${savedId.current}`:'/api/v1/admin/songs',savedId.current?'PATCH':'POST',form);savedId.current=response.data.id;setSaved(form);setStatus(response.data.status);
      if(withPublish){await api.request(`/api/v1/admin/songs/${savedId.current}/publish`,'POST',{rights_confirmed:true});setStatus('published');}
      setPublish(false);toast(withPublish?'Đã xuất bản bài hát.':'Đã lưu bản bài hát.','success');
      if(!id){allowNav.current=true;navigate(`/songs/${savedId.current}`,{replace:true});allowNav.current=false;}
    }catch(e){setError(e);}finally{lock.current=false;setBusy(false);}
  }
  async function showVoices(name:string){const key=parseChord(name)?.key,row=chords.find(c=>parseChord(c.name)?.key===key);if(!row){setVoices({name,rows:[]});return;}
    try{const result=await api.request<{data:{voicings:any[]}}>(`/api/v1/admin/chords/${row.id}`);setVoices({name,rows:result.data.voicings});}catch(e){setError(e);}}
  if(loading)return <Loading/>;
  if(loadError)return <ErrorNotice error={loadError} retry={()=>setLoadRevision(v=>v+1)}/>;
  return <>
    <div className="page-heading"><div><h1>{id?'Sửa bài hát':'Thêm bài hát'}</h1><span className={`badge ${status}`}>{status}</span></div><Link to="/songs" className="button">Danh sách bài hát</Link></div>
    {blocker.state==='blocked'&&<ConfirmDialog title="Rời trang khi chưa lưu?" busy={busy} onCancel={()=>blocker.reset()} onConfirm={()=>blocker.proceed()}><p>Nội dung soạn chưa lưu sẽ bị bỏ.</p></ConfirmDialog>}
    {!!error&&<ErrorNotice error={error}/>}
    <form onSubmit={e=>{e.preventDefault();setAttempted(true);if(!e.currentTarget.checkValidity()){e.currentTarget.reportValidity();return;}void save();}}><fieldset disabled={busy||!stats?.writes_enabled}>
      <div className="editor-grid"><section className="panel form-panel"><h2>Thông tin bài hát</h2>
        {(['title','slug','composer','artist'] as const).map((k,i)=><div key={k}><label><span className={k!=='composer'?'required-label':undefined}>{['Tên bài hát','Slug','Nhạc sĩ','Ca sĩ'][i]}</span><input value={form[k]} required={k!=='composer'} maxLength={200} pattern={k==='slug'?'[a-z0-9]+(-[a-z0-9]+)*':undefined} onChange={e=>change(k,e.target.value)}/></label>{showErrors&&fieldErrors[k]&&<span className="field-error">{fieldErrors[k]}</span>}</div>)}
        <label>Thể loại<select multiple value={form.genre_ids} onChange={e=>change('genre_ids',[...e.target.selectedOptions].map(o=>o.value))}>{genres.map(g=><option key={g.id} value={g.id}>{g.name}</option>)}</select></label>
        <label>Điệu đệm<select value={form.rhythm_id??''} onChange={e=>change('rhythm_id',e.target.value||null)}><option value="">Chưa chọn</option>{rhythms.map(r=><option key={r.id} value={r.id}>{r.name}</option>)}</select></label>
        <div className="two-columns">{(['original_key','arrangement_key'] as const).map((k,i)=><div key={k}><label><span className="required-label">{i?'Tone bản phối':'Tone bản thu gốc'}</span><input required value={form[k]} maxLength={5} onChange={e=>change(k,e.target.value)}/></label>{showErrors&&fieldErrors[k]&&<span className="field-error">{fieldErrors[k]}</span>}</div>)}</div>
        <label>Capo khuyến nghị<input type="number" min={0} max={12} value={form.default_capo} onChange={e=>change('default_capo',Number(e.target.value))}/></label>
        <label>Độ khó<select value={form.difficulty} onChange={e=>change('difficulty',e.target.value)}>{['basic','intermediate','advanced'].map(v=><option key={v}>{v}</option>)}</select></label>
        <label>Mô tả<textarea value={form.description} maxLength={4000} onChange={e=>change('description',e.target.value)}/></label>
        <label>Nguồn HTTPS<input type="url" value={form.source_url} onChange={e=>change('source_url',e.target.value)}/></label>
        {showErrors&&fieldErrors.source_url&&<span className="field-error">{fieldErrors.source_url}</span>}
        <label>Ghi công<textarea value={form.attribution} maxLength={2000} onChange={e=>change('attribution',e.target.value)}/></label>
        <label>Quyền sử dụng<select value={form.content_rights_status} onChange={e=>change('content_rights_status',e.target.value)}><option value="unknown">Chưa xác nhận</option><option value="original">Tự sáng tác</option><option value="licensed">Có giấy phép</option><option value="public_domain">Public domain</option><option value="permission">Được cho phép</option></select></label>
        {form.content_rights_status==='unknown'&&<span className="field-error">Cần chọn quyền sử dụng khác "Chưa xác nhận" nếu muốn xuất bản.</span>}
      </section><section className="panel form-panel"><h2>Lời & hợp âm</h2>
        <label>Import UTF-8 .txt / .cho / .chordpro<input type="file" accept=".txt,.cho,.chordpro" onChange={async e=>{const file=e.target.files?.[0];e.target.value='';if(!file)return;
          try{if(!/\.(txt|cho|chordpro)$/i.test(file.name)||file.size>200000)throw new ApiError('SONG_IMPORT_INVALID');const raw=new TextDecoder('utf-8',{fatal:true}).decode(await file.arrayBuffer());if(raw.length>100000)throw new ApiError('SONG_IMPORT_INVALID');if(form.content_raw&&!window.confirm('Thay nội dung đang soạn bằng file đã chọn?'))return;change('content_raw',raw);}catch{setError(new ApiError('SONG_IMPORT_INVALID'));}}}/></label>
        <label><span className="required-label">Nội dung [Chord]</span><textarea className="instructions" required rows={20} maxLength={100000} value={form.content_raw} onChange={e=>change('content_raw',e.target.value)}/></label>
        {showErrors&&fieldErrors.content_raw&&<span className="field-error">{fieldErrors.content_raw}</span>}
        <p>Giữ nguyên Unicode và xuống dòng. Dùng [Verse 1], [Chorus], [Bridge] để chia đoạn. Không tự nhập lời từ website.</p>
        {document.errors.length>0&&<ul role="alert">{document.errors.map(e=><li key={e.offset}>Dòng {e.line}, cột {e.column}: [{e.value}] chưa nhận diện.</li>)}</ul>}
        <div className="lesson-actions">{document.chords.map(name=><button type="button" key={name} onClick={()=>{void showVoices(name);}}>{name} · thế bấm</button>)}</div>
        {voices&&<section><h3>{voices.name}</h3>{voices.rows.length===0?<p>Chưa có thế bấm. Thêm hợp âm ở trang quản lý hợp âm; không tạo sơ đồ giả.</p>:voices.rows.map(v=><div key={v.id}><DiagramPreview diagram={{name:voices.name,positions:v.frets,fingers:v.fingers,base_fret:v.base_fret,barres:v.barres}}/>
          {!v.id.startsWith('legacy:')&&<label className="checkbox"><input type="radio" name="song-voicing" checked={form.voicing_ids.includes(v.id)} onChange={()=>change('voicing_ids',[...form.voicing_ids.filter(id=>!voices.rows.some(r=>r.id===id)),v.id])}/>Dùng voicing này cho bài</label>}</div>)}</section>}
      </section></div>
      <section className="panel form-panel"><h2>Preview bản phối {form.arrangement_key}</h2><SongContentPreview document={document}/></section>
      <div className="form-actions"><span role="status">{busy?'Đang lưu…':dirty?'Có thay đổi chưa lưu':'Đã tải / đã lưu'}</span><div><button type="submit" disabled={document.errors.length>0}>Lưu bản bài hát</button><button type="button" className="primary" disabled={document.errors.length>0||status==='archived'} onClick={e=>{if(e.currentTarget.form?.reportValidity()){setRights(false);setPublish(true);}}}>Lưu & xuất bản bài hát</button></div></div>
    </fieldset></form>
    {publish&&<ConfirmDialog title="Xác nhận quyền và xuất bản?" busy={busy} confirmDisabled={!rights||form.content_rights_status==='unknown'} onCancel={()=>setPublish(false)} onConfirm={()=>{if(rights&&form.content_rights_status!=='unknown')void save(true);}}><p>Chỉ xuất bản khi bạn có quyền dùng toàn bộ lời và bản phối này.</p><label className="checkbox"><input type="checkbox" checked={rights} disabled={busy} onChange={e=>setRights(e.target.checked)}/>Tôi xác nhận có quyền sử dụng nội dung</label>{form.content_rights_status==='unknown'&&<p>Chọn trạng thái quyền nội dung trước khi xuất bản.</p>}{!!error&&<ErrorNotice error={error}/>}</ConfirmDialog>}
  </>;
}
