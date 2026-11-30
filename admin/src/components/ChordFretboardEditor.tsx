import {useEffect,useRef,useState} from 'react';
import {HorizontalFretboard,type FretboardDiagram} from './HorizontalFretboard';
import {inferBarres,type Barre} from '../../../shared/music.mjs';
export function ChordFretboardEditor({value,onChange,historyKey,disabled=false}:{value:FretboardDiagram;onChange:(v:FretboardDiagram)=>void;historyKey:string;disabled?:boolean}){
 const [flipped,setFlipped]=useState(false),[count,setCount]=useState(12),[start,setStart]=useState(1),[finger,setFinger]=useState(1);
 const [barreFret,setBarreFret]=useState(1),[from,setFrom]=useState(6),[to,setTo]=useState(1);
 const history=useRef<FretboardDiagram[]>([]),initial=useRef(value);const [revision,setRevision]=useState(0);
 useEffect(()=>{history.current=[];initial.current=structuredClone(value);setRevision(n=>n+1);},[historyKey]);
 function commit(next:FretboardDiagram){if(disabled)return;history.current.push(structuredClone(value));if(history.current.length>50)history.current.shift();onChange(next);setRevision(n=>n+1);}
 function point(index:number,fret:number){const positions=[...value.positions],fingers=[...value.fingers];positions[index]=fret>0&&positions[index]===fret?-1:fret;fingers[index]=positions[index]>0?finger:0;commit({...value,positions,fingers,barres:inferBarres(positions,fingers)});}
 function addBarre(){if(from<=to)return;const positions=[...value.positions],fingers=[...value.fingers];for(let i=6-from;i<=6-to;i++){if(i===6-from||i===6-to||positions[i]!<=barreFret){positions[i]=barreFret;fingers[i]=finger;}}commit({...value,positions,fingers,barres:inferBarres(positions,fingers)});}
 const barres=value.barres??inferBarres(value.positions,value.fingers),outside=value.positions.some(f=>f>12);
 return <section className="fretboard-workspace" aria-label="Horizontal fretboard editor">
  <div className="toolbar fretboard-toolbar"><button type="button" onClick={()=>setFlipped(v=>!v)}>Lật hướng</button><label>Vùng xem<select value={count} onChange={e=>{const n=Number(e.target.value);setCount(n);setStart(s=>Math.min(s,13-n));}}>{[4,5,6,12].map(n=><option key={n} value={n}>{n===12?'Toàn bộ 1–12':`${n} ngăn`}</option>)}</select></label>
   <button type="button" disabled={start<=1} onClick={()=>setStart(s=>Math.max(1,s-count))}>Vùng thấp hơn</button><span>Ngăn {start}–{start+count-1}</span><button type="button" disabled={start+count>12} onClick={()=>setStart(s=>Math.min(13-count,s+count))}>Vùng cao hơn</button>
   <label>Ngón đang chọn<select value={finger} onChange={e=>setFinger(Number(e.target.value))}>{[1,2,3,4].map(n=><option key={n}>{n}</option>)}</select></label>
   <label>Ngăn bắt đầu<input type="number" min={1} max={20} value={value.base_fret} onChange={e=>commit({...value,base_fret:Number(e.target.value)})}/></label>
   <button type="button" disabled={disabled||!history.current.length} onClick={()=>{if(disabled)return;const old=history.current.pop();if(old)onChange(old);setRevision(n=>n+1);}}>Undo</button><button type="button" disabled={disabled} onClick={()=>commit(structuredClone(initial.current))}>Reset thế bấm</button>
  </div>
  <p>Nhấn dây/ngăn để đặt ngón {finger}; nhấn lại để bỏ. Tab/Enter/Space để chọn, phím mũi tên để di chuyển. Nhãn dây và X/O luôn ở bên phải.</p>
  <HorizontalFretboard diagram={value} start={start} count={count} flipped={flipped} interactive onPoint={point}/>
  {outside&&<p role="status">Có dữ liệu cũ trên ngăn 12. Vùng 1–12 không thay đổi hay cắt dữ liệu đó; không lưu lại nếu chưa rà soát thế bấm.</p>}
  <details><summary>Nhập phím / ngón trực tiếp</summary><div className="chord-inputs">{value.positions.map((p,i)=><div key={i}><label>Phím dây {6-i}<input type="number" min={-1} max={Math.max(12,p)} value={p} onChange={e=>{const positions=value.positions.map((n,j)=>i===j?Number(e.target.value):n);commit({...value,positions,barres:inferBarres(positions,value.fingers)});}}/></label><label>Ngón dây {6-i}<input type="number" min={0} max={4} value={value.fingers[i]} onChange={e=>{const fingers=value.fingers.map((n,j)=>i===j?Number(e.target.value):n);commit({...value,fingers,barres:inferBarres(value.positions,fingers)});}}/></label></div>)}</div></details>
  <details><summary>Tạo / sửa barre</summary><div className="toolbar">
   <label>Ngăn barre<input type="number" min={1} max={12} value={barreFret} onChange={e=>setBarreFret(Math.max(1,Math.min(12,Number(e.target.value))))}/></label>
   <label>Từ dây<select value={from} onChange={e=>setFrom(Number(e.target.value))}>{[6,5,4,3,2].map(n=><option key={n}>{n}</option>)}</select></label><label>Đến dây<select value={to} onChange={e=>setTo(Number(e.target.value))}>{[1,2,3,4,5].map(n=><option key={n}>{n}</option>)}</select></label>
   <button type="button" disabled={from<=to} onClick={addBarre}>Áp dụng barre / ngón {finger}</button>
  </div>{barres.map((b:Barre,i:number)=><div className="lesson-actions" key={i}><span>Ngăn {b.fret} · dây {b.from_string}–{b.to_string} · ngón {b.finger}</span><button type="button" onClick={()=>{setBarreFret(b.fret);setFrom(b.from_string);setTo(b.to_string);setFinger(b.finger);}}>Sửa barre</button><button type="button" onClick={()=>commit({...value,barres:barres.filter((_,n)=>n!==i)})}>Xóa barre {i+1}</button></div>)}</details>
  <output className="sr-only" aria-live="polite">Lịch sử {revision}</output>
 </section>;
}
