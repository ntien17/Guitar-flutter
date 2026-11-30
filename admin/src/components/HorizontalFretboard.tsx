import {useEffect,useRef,useState} from 'react';
import {fretboardGeometry,guitarStrings} from '../../../shared/fretboard.mjs';
import {inferBarres,type Barre} from '../../../shared/music.mjs';
export interface FretboardDiagram{name:string;positions:number[];fingers:number[];base_fret:number;barres?:Barre[]}
export function HorizontalFretboard({diagram,start=diagram.base_fret,count=5,flipped=false,interactive=false,onPoint}:{diagram:FretboardDiagram;start?:number;count?:number;flipped?:boolean;interactive?:boolean;onPoint?:(index:number,fret:number)=>void}){
 const host=useRef<HTMLDivElement>(null),scroll=useRef<HTMLDivElement>(null);const [width,setWidth]=useState(360);
 const height=interactive?338:190,rail=interactive?156:88;
 useEffect(()=>{if(!host.current||typeof ResizeObserver==='undefined')return;const observer=new ResizeObserver(entries=>{const w=entries[0]?.contentRect.width;if(w)setWidth(w);});observer.observe(host.current);return()=>observer.disconnect();},[]);
 const boardWidth=interactive?Math.max(width-rail,count*52+32):Math.max(100,width-rail),g=fretboardGeometry(boardWidth,height,start,count,flipped);
 useEffect(()=>{if(scroll.current)scroll.current.scrollLeft=flipped?0:scroll.current.scrollWidth;},[flipped,start,count]);
 const barres=diagram.barres??inferBarres(diagram.positions,diagram.fingers);
 return <div ref={host} className="horizontal-fretboard" data-direction={flipped?'ascending':'descending'}>
  <div ref={scroll} className="fretboard-scroll" tabIndex={interactive?0:-1} aria-label="Cuộn vùng ngăn đàn">
   <svg viewBox={`0 0 ${boardWidth} ${height}`} width={boardWidth} height={height} role={interactive?'group':'img'} aria-label={`Sơ đồ hợp âm ${diagram.name}`}>
    {Array.from({length:count+1},(_,i)=><line key={'f'+i} x1={g.left+i*g.cell} x2={g.left+i*g.cell} y1={g.top} y2={g.bottom} stroke="var(--colors-text-secondary)" strokeWidth={start===1&&i===(flipped?0:count)?5:1.5}/>)}
    {guitarStrings.map((_,i)=><line key={'s'+i} data-string={6-i} x1={g.left} x2={g.right} y1={g.y(i)} y2={g.y(i)} stroke="var(--colors-text-secondary)" strokeWidth={2-i*.15}/>)}
    {Array.from({length:count},(_,i)=>start+i).map(f=><g key={'label'+f}><text x={g.x(f)} y={height-10} textAnchor="middle" fill="var(--colors-text-secondary)" fontSize="13">{f}</text>{[3,5,7,9,12].includes(f)&&<g opacity=".2">{(f===12?[1.5,3.5]:[2.5]).map(k=><circle key={k} cx={g.x(f)} cy={g.top+k*(g.bottom-g.top)/5} r="4" fill="var(--colors-primary)"/>)}</g>}</g>)}
    {barres.filter(b=>b.fret>=start&&b.fret<start+count).map((b,i)=><line key={'b'+i} data-testid="horizontal-barre" x1={g.x(b.fret)} x2={g.x(b.fret)} y1={g.y(6-b.from_string)} y2={g.y(6-b.to_string)} stroke="var(--colors-primary)" strokeWidth={interactive?20:13} strokeLinecap="round"/>)}
    {diagram.positions.map((f,i)=>f>=start&&f<start+count?<g key={'dot'+i} data-fret={f} data-string={6-i}><circle cx={g.x(f)} cy={g.y(i)} r={interactive?14:9} fill="var(--colors-primary)"/><text x={g.x(f)} y={g.y(i)+4} textAnchor="middle" fill="var(--colors-card-bg)" fontSize={interactive?14:11}>{diagram.fingers[i]||''}</text></g>:null)}
    {interactive&&Array.from({length:6},(_,i)=>Array.from({length:count},(_,k)=>start+k).map(f=><rect key={`${i}-${f}`} role="button" tabIndex={0} aria-label={`Dây ${6-i} phím ${f}`} aria-pressed={diagram.positions[i]===f} x={g.x(f)-g.cell/2} y={g.y(i)-24} width={g.cell} height={48} fill="transparent" className="fretboard-hit" onClick={()=>onPoint?.(i,f)} onKeyDown={e=>{if(e.key==='Enter'||e.key===' '){e.preventDefault();onPoint?.(i,f);}if(['ArrowLeft','ArrowRight','ArrowUp','ArrowDown'].includes(e.key)){e.preventDefault();const nextString=6-i+(e.key==='ArrowUp'?1:e.key==='ArrowDown'?-1:0),nextFret=f+(e.key==='ArrowLeft'?(flipped?-1:1):e.key==='ArrowRight'?(flipped?1:-1):0);host.current?.querySelector<SVGRectElement>(`[aria-label="Dây ${nextString} phím ${nextFret}"]`)?.focus();}}}/>))}
   </svg>
  </div>
  <div className="fretboard-rail" style={{width:rail,height}} aria-label="Dây đàn từ trên xuống">
   {guitarStrings.map((label,i)=><div key={label} className="fretboard-rail-row" style={{top:g.y(i)}}>{interactive?<><button type="button" aria-label={`Dây ${6-i} không đánh`} aria-pressed={diagram.positions[i]===-1} onClick={()=>onPoint?.(i,-1)}>X</button><button type="button" aria-label={`Dây ${6-i} buông`} aria-pressed={diagram.positions[i]===0} onClick={()=>onPoint?.(i,0)}>O</button></>:<span className={diagram.positions[i]===0?'open-string':''}>{diagram.positions[i]!<0?'X':diagram.positions[i]===0?'O':''}</span>}<strong data-string-label={6-i}>{label}</strong></div>)}
  </div>
 </div>;
}
