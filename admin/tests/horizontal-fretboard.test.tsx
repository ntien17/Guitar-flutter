import {useState} from 'react';
import {it,expect,vi} from 'vitest';
import {render,screen,fireEvent,within,waitFor} from '@testing-library/react';
import {fretboardGeometry} from '../../shared/fretboard.mjs';
import {ChordFretboardEditor} from '../src/components/ChordFretboardEditor';
import {HorizontalFretboard,type FretboardDiagram} from '../src/components/HorizontalFretboard';
import {DiagramPreview} from '../src/components/LessonPreview';
import {AdminApp} from '../src/App';
import {AuthProvider} from '../src/auth/AuthProvider';
import type {AuthPort} from '../src/lib/auth';
const initial:FretboardDiagram={name:'C',positions:[-1,3,2,0,1,0],fingers:[0,3,2,0,1,0],barres:[],base_fret:1};
function Editor({disabled=false}:{disabled?:boolean}){const [value,setValue]=useState(initial);return <><ChordFretboardEditor disabled={disabled} value={value} historyKey="fixture" onChange={setValue}/><output data-testid="physical-data">{JSON.stringify(value)}</output></>;}
const physical=()=>JSON.parse(screen.getByTestId('physical-data').textContent!);
it('Physical hit mapping is horizontal, reversible, and keeps string 6 above string 1',()=>{
 for(const flipped of [false,true]){const g=fretboardGeometry(656,338,1,12,flipped);expect(g.y(0)).toBeLessThan(g.y(5));expect(g.x(1)<g.x(12)).toBe(flipped);for(let i=0;i<6;i++)for(let f=1;f<=12;f++)expect(g.hit(g.x(f),g.y(i))).toEqual({string:6-i,fret:f});}
});
it('Full 1–12 editor flips only display, labels stay in the fixed right rail; click/touch/keyboard share physical coordinates',()=>{
 render(<Editor/>);expect(screen.getByRole('button',{name:'Dây 6 phím 12'})).toBeInTheDocument();
 const labels=Array.from(document.querySelectorAll('[data-string-label]')).map(n=>n.textContent);expect(labels).toEqual(['E (6)','A (5)','D (4)','G (3)','B (2)','e (1)']);
 const before=physical();const dot=document.querySelector('[data-fret="1"][data-string="2"] circle')!;const x=Number(dot.getAttribute('cx'));
 fireEvent.click(screen.getByRole('button',{name:'Lật hướng'}));expect(physical()).toEqual(before);expect(Number(document.querySelector('[data-fret="1"][data-string="2"] circle')!.getAttribute('cx'))).toBeLessThan(x);
 fireEvent.click(screen.getByRole('button',{name:'Lật hướng'}));expect(physical()).toEqual(before);
 fireEvent.change(screen.getByLabelText('Ngón đang chọn'),{target:{value:'4'}});fireEvent.click(screen.getByRole('button',{name:'Dây 6 phím 7'}));expect(physical().positions[0]).toBe(7);expect(physical().fingers[0]).toBe(4);
 fireEvent.keyDown(screen.getByRole('button',{name:'Dây 6 phím 7'}),{key:'Enter'});expect(physical().positions[0]).toBe(-1);
 fireEvent.click(screen.getByRole('button',{name:'Dây 6 buông'}));expect(physical().positions[0]).toBe(0);expect(physical().fingers[0]).toBe(0);
 fireEvent.click(screen.getByRole('button',{name:'Undo'}));expect(physical().positions[0]).toBe(-1);
 fireEvent.click(screen.getByRole('button',{name:'Reset thế bấm'}));expect(physical()).toEqual(before);
 fireEvent.change(screen.getByLabelText('Ngăn bắt đầu'),{target:{value:'3'}});expect(physical().base_fret).toBe(3);fireEvent.click(screen.getByRole('button',{name:'Undo'}));expect(physical().base_fret).toBe(1);
});
it('SVG controls cannot mutate a disabled/saving editor',()=>{render(<Editor disabled/>);const before=physical();fireEvent.click(screen.getByRole('button',{name:'Dây 6 phím 7'}));expect(physical()).toEqual(before);});
it('Barre controls set physical fret/finger endpoints and support edit/remove; view window does not mutate data',()=>{
 render(<Editor/>);fireEvent.click(screen.getByText('Tạo / sửa barre'));
 fireEvent.change(screen.getByLabelText('Ngăn barre'),{target:{value:'1'}});fireEvent.click(screen.getByRole('button',{name:'Áp dụng barre / ngón 1'}));
 expect(physical().barres).toEqual([{fret:1,from_string:6,to_string:1,finger:1}]);expect(document.querySelector('[data-testid="horizontal-barre"]')).toBeInTheDocument();
 fireEvent.click(screen.getByRole('button',{name:'Sửa barre'}));expect(screen.getByLabelText('Ngăn barre')).toHaveValue(1);
 const before=physical();fireEvent.change(screen.getByLabelText('Vùng xem'),{target:{value:'4'}});fireEvent.click(screen.getByRole('button',{name:'Vùng cao hơn'}));expect(physical()).toEqual(before);
 fireEvent.click(screen.getByRole('button',{name:'Xóa barre 1'}));expect(physical().barres).toEqual([]);
});
it('Compact preview renders the same absolute frets and pinned labels after flipping',()=>{
 render(<DiagramPreview diagram={initial}/>);const diagram=screen.getByRole('img',{name:'Sơ đồ hợp âm C'});
 expect(Array.from(diagram.querySelectorAll('[data-fret]')).map(n=>[n.getAttribute('data-string'),n.getAttribute('data-fret')])).toEqual([['5','3'],['4','2'],['2','1']]);
 expect(within(document.querySelector('.fretboard-rail') as HTMLElement).getByText('E (6)')).toBeInTheDocument();fireEvent.click(screen.getByRole('button',{name:'Lật hướng'}));expect(diagram.querySelector('[data-fret="3"][data-string="5"]')).toBeInTheDocument();
});
it('Admin flip/save/reload retains exact physical arrays through the existing API contract (mock HTTP)',async()=>{
 const id='11111111-1111-4111-8111-111111111111',vid='22222222-2222-4222-8222-222222222222';
 let voice={id:vid,frets:initial.positions,fingers:initial.fingers,barres:[],base_fret:1,difficulty:'basic',is_default:true,position:0,notes:''};const writes:any[]=[];
 const json=(data:unknown)=>new Response(JSON.stringify({data}),{headers:{'Content-Type':'application/json'}});
 vi.stubGlobal('fetch',vi.fn<typeof fetch>(async(input,init)=>{
  const path=new URL(String(input)).pathname;
  if(path.endsWith('/auth/me'))return json({id,role:'admin',roleSource:'trusted_server',accountStatus:'active',adminEnabled:true});
  if(path.endsWith('/dashboard'))return json({lessons:{draft:0,published:0,archived:0},writes_enabled:true});
  if(init?.method==='PATCH'){const body=JSON.parse(String(init.body));writes.push({path,body});voice={...voice,...body};return json(voice);}
  if(path.endsWith('/chords'))return json([{id,...initial,level:'basic',voicing_count:1}]);
  return json({id,...initial,level:'basic',extensions_available:true,voicings:[voice]});
 }));
 const port:AuthPort={async getSession(){return{user_id:id,access_token:'mock-only'};},subscribe(){return()=>{};},async signIn(){},async signOut(){}};
 const view=()=>render(<AuthProvider port={port} base="https://api.example.invalid"><AdminApp/></AuthProvider>);
 window.location.hash='#/chords';let mounted=view();await screen.findByRole('button',{name:/^C · basic/});fireEvent.click(screen.getByRole('button',{name:/^C · basic/}));await screen.findByLabelText('Ghi chú thế bấm');
 fireEvent.click(within(screen.getByRole('region',{name:'Horizontal fretboard editor'})).getByRole('button',{name:'Lật hướng'}));
 fireEvent.click(screen.getByRole('button',{name:'Lưu hợp âm / thế bấm'}));await waitFor(()=>expect(writes).toHaveLength(1));expect(writes[0].path).toBe(`/api/v1/admin/chords/${id}/voicings/${vid}`);expect(writes[0].body.frets).toEqual(initial.positions);expect(writes[0].body.fingers).toEqual(initial.fingers);expect(writes[0].body).not.toHaveProperty('flipped');
 await screen.findByText('Đã lưu hợp âm/thế bấm.');mounted.unmount();mounted=view();await screen.findByRole('button',{name:/^C · basic/});fireEvent.click(screen.getByRole('button',{name:/^C · basic/}));await screen.findByLabelText('Ghi chú thế bấm');expect(screen.getByLabelText('Phím dây 5')).toHaveValue(3);expect(screen.getByLabelText('Ngón dây 5')).toHaveValue(3);expect(voice.frets).toEqual(initial.positions);mounted.unmount();
});
