import fs from 'node:fs/promises';
import { createRequire } from 'node:module';
import { fileURLToPath } from 'node:url';
import { guitarCurriculum, curriculumChords } from '../backend/src/content/guitar_curriculum.ts';
const require = createRequire(new URL('../backend/package.json', import.meta.url));
const sharp = require('sharp');
const out = new URL('../backend/assets/curriculum/', import.meta.url);
await fs.mkdir(out, { recursive: true });
const text = (x,y,t,size=24,color='#101828') => `<text x="${x}" y="${y}" font-family="Arial,sans-serif" font-size="${size}" fill="${color}">${t}</text>`;
const line = (x1,y1,x2,y2,color='#9ca3af',width=2) => `<line x1="${x1}" y1="${y1}" x2="${x2}" y2="${y2}" stroke="${color}" stroke-width="${width}"/>`;
const frame = (title,content) => `<svg xmlns="http://www.w3.org/2000/svg" width="1200" height="700"><rect width="1200" height="700" rx="24" fill="#eef2ff"/><rect x="24" y="24" width="1152" height="652" rx="18" fill="white"/>${text(60,88,title,36,'#4f39f6')}${content}${text(60,650,'GUITAR LEARNING · GIÁO TRÌNH THỰC HÀNH',17,'#6b7280')}</svg>`;
let guitar = '<rect x="460" y="145" width="65" height="100" rx="15" fill="#a16207"/><rect x="475" y="240" width="35" height="180" fill="#854d0e"/><path d="M475 380C370 340 345 440 405 475C325 560 405 605 490 600C590 605 650 555 575 475C630 425 590 350 510 380Z" fill="#fbbf24" stroke="#a16207" stroke-width="5"/><circle cx="492" cy="470" r="42" fill="#292524"/><rect x="445" y="550" width="95" height="16" fill="#713f12"/>';
for (let i=0;i<6;i++) guitar += line(480+i*5,175,480+i*5,557,'#d6d3d1');
const anatomy = frame('Cấu tạo đàn guitar', guitar + text(660,190,'Đầu đàn / khóa lên dây') + line(530,185,640,185) + text(660,290,'Cần và các phím') + line(515,290,640,290) + text(660,465,'Lỗ thoát âm') + line(536,470,640,465) + text(660,560,'Ngựa đàn') + line(545,558,640,555) + text(90,500,'Thùng đàn') + line(250,495,375,495));
let strings = '';
['1 · E4 · Mi cao','2 · B3 · Si','3 · G3 · Sol','4 · D3 · Re','5 · A2 · La','6 · E2 · Mi trầm'].forEach((name,i) => { strings += text(80,180+i*66,name) + line(390,175+i*66,1090,175+i*66,'#4f39f6',i+1); });
let chords = '';
curriculumChords.forEach((c,i) => {
  const x = 75+i*182;
  chords += text(x+42,170,c.name,32,'#4f39f6');
  for (let f=0;f<5;f++) chords += line(x,230+f*52,x+110,230+f*52);
  for (let s=0;s<6;s++) {
    chords += line(x+s*22,230,x+s*22,438);
    const fret = c.positions[s];
    chords += fret > 0 ? `<circle cx="${x+s*22}" cy="${230+(fret-.5)*52}" r="9" fill="#ff6900"/>` : text(x+s*22-6,212,fret<0?'×':'○',18);
  }
});
let fretboard = '';
for (let s=1;s<=6;s++) fretboard += text(65,190+s*50,`Dây ${s}`) + line(165,185+s*50,1110,185+s*50);
for (let f=0;f<7;f++) fretboard += line(180+f*130,235,180+f*130,485) + text(230+f*130,210,String(f),20);
const raw = guitarCurriculum.find(e => e.slug==='major-scale').lesson.content_markdown;
const pattern = JSON.parse(raw.match(/```fretboard\n([\s\S]*?)\n```/)[1]);
for (const n of pattern.positions) {
  const x = 180+(n.fret+.5)*130, y = 185+n.string*50;
  fretboard += `<circle cx="${x}" cy="${y}" r="20" fill="#4f39f6"/>` + text(x-8,y+7,n.label,20,'white');
}
const posture = frame('Tư thế: giữ đàn vững, vai thư giãn', '<circle cx="425" cy="215" r="45" fill="#c7d2fe"/><path d="M425 265L420 440L600 440L620 580M420 440L310 490L285 580M425 300L315 390M425 305L560 360" fill="none" stroke="#4f39f6" stroke-width="20" stroke-linecap="round"/><rect x="350" y="458" width="220" height="18" fill="#9ca3af"/><path d="M560 370C510 315 425 340 450 405C405 470 510 510 560 445Z" fill="#fbbf24" stroke="#a16207" stroke-width="4"/><path d="M540 380L780 270" stroke="#854d0e" stroke-width="27"/><circle cx="515" cy="410" r="25" fill="#292524"/>' + text(740,390,'Vai thả lỏng') + text(740,438,'Đàn có điểm tựa') + text(740,486,'Hai chân vững'));
const covers = { anatomy, posture, strings: frame('Sáu dây: chuẩn E–A–D–G–B–E',strings), chords: frame('Sơ đồ hợp âm mở và barre',chords + text(80,550,'Trái → phải: dây 6 → 1 · × không gảy · ○ dây buông')), fretboard: frame('Scale Đô trưởng – theo dõi từng vị trí',fretboard + text(60,565,'Đi từ C đến C theo các nốt sáng trong bài học.')) };
for (const [name,svg] of Object.entries(covers)) {
  await fs.writeFile(new URL(`${name}.svg`,out),svg);
  await sharp(Buffer.from(svg)).png().toFile(fileURLToPath(new URL(`${name}.png`,out)));
}
for (const entry of guitarCurriculum) {
  const raw = entry.lesson.content_markdown.match(/```fretboard\n([\s\S]*?)\n```/);
  if (!raw) continue;
  const pattern = JSON.parse(raw[1]);
  const start = Math.max(0,Math.min(...pattern.positions.map(p=>p.fret))-1);
  const count = Math.max(5,Math.max(...pattern.positions.map(p=>p.fret))-start+1);
  const gap = 930/count;
  let body='';
  for(let s=1;s<=6;s++) body+=text(65,190+s*50,`Dây ${s}`)+line(165,185+s*50,1110,185+s*50);
  for(let f=0;f<=count;f++) body+=line(180+f*gap,235,180+f*gap,485)+(f<count?text(180+(f+.5)*gap-8,210,String(start+f),20):'');
  for(const n of pattern.positions) { const x=180+(n.fret-start+.5)*gap,y=185+n.string*50;body+=`<circle cx="${x}" cy="${y}" r="18" fill="#4f39f6"/>`+text(x-7,y+7,n.label,18,'white'); }
  const svg=frame(pattern.title,body+text(60,565,'Đi theo thứ tự nốt trong bài học, từ tốc độ chậm.'));
  await fs.writeFile(new URL(`${entry.slug}.svg`,out),svg);
  await sharp(Buffer.from(svg)).png().toFile(fileURLToPath(new URL(`${entry.slug}.png`,out)));
}
console.log('Generated original UTF-8 teaching covers locally; no upload or database writes.');
